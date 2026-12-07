// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build from the repository root (this probe intentionally exits 1 on the unmodified driver). First create
// build/formal, then run: cc -std=gnu99 -Wall -Wextra -Wno-unused-parameter -g -Icore -Idrivers -Ihal
// -Itests/host/out/gen '-D__attribute__(x)=' -o build/formal/modem_rc_tap_collision
// formal/probes/modem_rc_tap_collision.c drivers/modem/hrc7000/hrc7000_dmr.c
// drivers/modem/hrc7000/hrc7000_cach.c drivers/modem/hrc7000/hrc7000.c core/dmr/fec/dmrFec.c
// core/dmr/fec/dmrSoftComb.c && build/formal/modem_rc_tap_collision
//
// A host-level HR_C7000 receive-tap probe in the style of tests/host/hrc7000DmrTest.c. Two different valid CC 2 RC
// bursts have the same FNV-1a identity across the 12 bytes the driver checks. Both were heard in separate listen
// slots, so both must produce DMR_EV_RC. The second is dropped as an unchanged tap area.
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "modem/hrc7000/hrc7000_dmr.h"
#include "dmr/fec/dmrFec.h"

static uint32_t regs[0x600 / 4];
static uint8_t buf[0xA00];
static hrc7000_t dev;
static hrc7000_dmr_t eng;
static uint32_t now_us;

#define REG(off) regs[(off) / 4]
#define TAP_AREA_0 (C7_RX_RAM + 0x30u + 3u)

static void rf(void *ctx, bool tx) { (void)ctx; (void)tx; }
static void pa_arm(void *ctx) { (void)ctx; }
static uint32_t now(void *ctx) { (void)ctx; return now_us; }
static void lock(void *ctx) { (void)ctx; }
static void unlock(void *ctx) { (void)ctx; }
static void notify(void *ctx) { (void)ctx; REG(C7_SYS_INTERP_LIST) = 0; }

static const hrc7000_dmr_ops_t ops = {
	.rf = rf, .pa_arm = pa_arm, .now_us = now, .lock = lock, .unlock = unlock, .notify = notify,
};

static uint32_t fnv1a(const uint8_t *p, size_t n)
{
	uint32_t h = 2166136261u;
	for (size_t i = 0; i < n; i++)
		h = (h ^ p[i]) * 16777619u;
	return h;
}

static void tick(void)
{
	now_us += 30000;
	hrc7000_dmr_isr_timeslot(&eng, true);
}

static int drain_rc(void)
{
	dmr_event_t ev;
	dmr_burst_t burst;
	int n = 0;
	while (hrc7000_dmr_pop(&eng, &ev, &burst))
		n += ev.kind == DMR_EV_RC;
	return n;
}

int main(void)
{
	static const uint8_t cease[12] = {
		0x28, 0x70, 0xd0, 0x4f, 0x1f, 0x7e, 0xd2, 0xd3, 0xba, 0xc0, 0xcf, 0x6f,
	};
	static const uint8_t cease_request[12] = {
		0x28, 0x27, 0xb4, 0xe4, 0x87, 0x7e, 0x5b, 0xcb, 0x63, 0x14, 0x9a, 0x20,
	};
	uint8_t command;
	if (fnv1a(cease, sizeof cease) != fnv1a(cease_request, sizeof cease_request) ||
	    dmrFecRcFromField(cease, 2, &command) < 0 || command != DMR_RC_CEASE ||
	    dmrFecRcFromField(cease_request, 2, &command) < 0 || command != DMR_RC_CEASE_REQUEST) {
		puts("probe setup failed");
		return 2;
	}

	hrc7000_attach(&dev, regs, buf);
	hrc7000_dmr_init(&eng, &dev, &ops);
	hrc7000_dmr_run(&eng);
	const dmr_config_t cfg = { .own_id = 1, .cc = 2, .access = DMR_ACCESS_IMPOLITE, .repeater = true };
	hrc7000_dmr_configure(&eng, &cfg);
	hrc7000_dmr_set_cc_filter(&eng, 2);
	now_us += 30000;
	hrc7000_dmr_isr_timeslot(&eng, false);
	(void)drain_rc();

	if (!hrc7000_dmr_tx_begin(&eng, DMR_TIMING_OWN, 1, DMR_ACCESS_IMPOLITE))
		return 2;
	hrc7000_dmr_tx_listen(&eng);
	for (uint8_t i = 0; i < 4; i++) {
		dmr_tx_burst_t voice = { .kind = DMR_BURST_VOICE, .voice_index = i, .len = DMR_VOICE_BYTES };
		if (!hrc7000_dmr_tx_queue(&eng, &voice))
			return 2;
	}

	tick();	// arm our first burst
	tick();	// listen slot
	memcpy(&buf[TAP_AREA_0], cease, sizeof cease);
	tick();	// arm our next burst, then read the listen slot's tap
	int first = drain_rc();
	tick();	// listen slot
	memcpy(&buf[TAP_AREA_0], cease_request, sizeof cease_request);
	tick();	// the colliding new RC is mistaken for an unchanged tap
	int second = drain_rc();

	printf("hash=%08x first_rc=%d second_rc=%d rc_tap=%u changed=%u\n", fnv1a(cease, sizeof cease), first,
	       second, (unsigned)eng.st.rc_tap, (unsigned)eng.st.rc_tap_changed);
	if (first != 1 || second != 1) {
		puts("FAIL modem_rc_tap_collision: a new valid RC was dropped by the FNV de-duplication");
		return 1;
	}
	puts("PASS modem_rc_tap_collision");
	return 0;
}
