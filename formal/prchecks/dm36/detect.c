// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// DM-36 uses the DM-32 board detector with B2F8. Model the bus only.
// B-only lock is the setup assumption in hardware-dm36.md, not a measured ID.
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#ifdef CANDIDATE
#include "boards/dm32/rfchip_dm32.h"
#include "rf/bk4829/bk4829_setup.h"
static bk48xx_t fd;
static bk48xx_id_t rf_chip;
#else
#include "rf/fd6818/fd6818.h"
static fd6818_t fd;
#endif

enum reply { NO_LOCK, B_ONLY, BOTH_LOCK, STUCK_HIGH, STUCK_LOW };
static enum reply response;
static uint16_t id;
static bool setup_b, rf_b, rf_unlocked;
static unsigned reads;
static void record(rfbus_t *bus, uint8_t reg, uint16_t val)
{
	(void)bus;
	if (reg == 0x37) setup_b = (val & 0x8000u) != 0;
}

static uint16_t answer(rfbus_t *bus, uint8_t reg)
{
	(void)bus;
	if (reg == 0x0c) reads++;
	if (response == STUCK_HIGH) return 0xffff;
	if (response == STUCK_LOW) return 0;
	if (reg == 0) return id;
	if (reg == 0x0c && (response == BOTH_LOCK || (response == B_ONLY && setup_b))) return 0x0200;
	return 0;
}
static struct { rfbus_t bus; } fd_bus = { {record, answer, NULL, 0} };
#define bands_rf_section(x) ((void)(x))
#define hrc7000_wr(a, b, c) ((void)0)
#include "selection.h"

static unsigned select_chip(uint16_t value, enum reply profile)
{
	response = profile;
	id = value;
	setup_b = false;
	reads = 0;
	rf_detect();
	return rf_unlocked ? 2u : rf_b ? 1u : 0u;
}

#ifdef FORMAL
extern uint16_t nondet_id(void);
extern _Bool nondet_bool(void);
int main(void)
{
	// The B-only profile answers every ID read. Only an idle ID can use
	// fallback on this profile. With a non-answering bus no lock is real.
	uint16_t value = nondet_id();
	bool stuck = nondet_bool();
	unsigned result = select_chip(value, stuck ? STUCK_HIGH : B_ONLY);
	bool fallback = value == 0 || value == 0xffff;
	if (!stuck) {
		assert(result == (value == 0x4829 || fallback ? 1u : 2u));
		assert(result != 1 || setup_b);
	}
	__CPROVER_assert(!stuck || result == 2, "all-high bus must leave TX inhibited");
}
#else
int main(void)
{
	unsigned counts[3] = {0};
	for (unsigned i = 0; i <= 65535; ++i) {
		unsigned r = select_chip(i, B_ONLY);
#ifdef CANDIDATE
		assert(r == (i == 0x4829 || i == 0 || i == 0xffff ? 1u : 2u));
#else
		assert(r == 1);
#endif
		counts[r]++;
		if (i == 0x4829 || i == 0x6818 || i == 0x4819 || i == 0x0008 || i == 0 || i == 0xffff)
			printf("B-only lock, ID=%04x -> %c\n", i, "AB-"[r]);
	}
	printf("B-only totals: A=%u B=%u inhibited=%u\n", counts[0], counts[1], counts[2]);
	assert(select_chip(0x4819, BOTH_LOCK) == 0);
	assert(select_chip(0x4829, NO_LOCK) == 2);
	assert(select_chip(0, STUCK_LOW) == 2);
	unsigned r = select_chip(0xffff, STUCK_HIGH);
	printf("all reads FFFF -> %c, lock reads=%u, rf_unlocked=%d\n", "AB-"[r], reads, rf_unlocked);
	assert(r == 0 && reads == 3);
}
#endif
