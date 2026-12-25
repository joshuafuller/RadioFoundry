// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// RT10 hardware spec 4.1 and 7.4. Mark the calibration rows with distinct
// bytes. A reference correction must not mix rows within one FM key-up.
#include <assert.h>
#include <stdio.h>
#include "radio/ref_trim.h"
#include "boards/rt10/calibration_rt10.c"
#include "boards/rt10/rfchip_rt10.h"

static uint16_t dev_word, mic_word, level_word, freq_lo, freq_hi;
static void record(rfbus_t *b, uint8_t r, uint16_t v)
{
	(void)b;
	switch (r) {
	case 0x40: dev_word = v; break;
	case 0x7D: mic_word = v; break;
	case 0x51: level_word = v; break;
	case 0x38: freq_lo = v; break;
	case 0x39: freq_hi = v; break;
	}
}

static uint16_t read_bus(rfbus_t *b, uint8_t r)
{
	(void)b;
	return r == 0x51 ? level_word : 0;
}
static rfbus_t bus = {record, read_bus, NULL, 0};
static bool fd_ok, asleep, transmitting, tx_wide, amp_out, af_out;
static uint16_t DAC_DATA_B;
static int16_t trim_ppb;
static radio_mode_t mode = RADIO_MODE_FM;
static rt10_tx_plan_t plan;
static bool dmr_tx(uint32_t hz, uint8_t power) { assert(0); return false; }
static bool tx_stop(void) { return false; } // Each case starts unkeyed.
#define hal_delay_us(n) ((void)(n))
#define hrc_pin_write(p, v) ((void)(v))
#define hrc_dac_b_power(p) ((void)(p))
#define apc_ramp(d, v) ((void)(d))
#include "selection.h"
const board_t board = {.bands = bands, .band_count = 1};

#ifdef FORMAL
extern unsigned short nondet_id(void);
extern int nondet_step(void);
extern _Bool nondet_choice(void);

int main(void)
{
	uint16_t id = nondet_id();
	rt10_rf_chip_t kind = rt10_rf_attach(&bus, id);
	assert(kind == (id == 0x4829 ? RT10_RF_BK48XX : id == 0x6818 ? RT10_RF_FD6818 : RT10_RF_NONE));
	// Initialize the same loaded calibration cache as the host fixture.
	base = 90;
	valid = true;
	for (unsigned s = 0; s < 3; s++) {
		tables[T_DAC_HIGH][s] = 0x60 + s;
		tables[T_DAC_LOW][s] = 0x40 + s;
		tables[T_PA_LOW][s] = tables[T_PA_HIGH][s] = 3;
		tables[T_BK_DEV_25K][s] = 0x20 + s;
		tables[T_BK_DEV_12K5][s] = 0x10 + s;
		tables[T_BK_MIC_25K][s] = tables[T_BK_MIC_12K5][s] = 8 + s;
		bk_ctcss[s] = 0x30 + s;
	}
	uint32_t hz = nondet_choice() ? 910000000u : (nondet_choice() ? 920000000u : 915000000u);
	int step = nondet_step();
	__CPROVER_assume(step >= -100 && step <= 100);
	bool high = nondet_choice(), wide = nondet_choice();
	fd_ok = rt10_rf_attach(&bus, 0x4829) == RT10_RF_BK48XX;
	const subtone_t tone = {TONE_CTCSS, 1000};
	ref_trim(step * 100);
	bool sent = tx(hz, wide ? RADIO_BW_25K : RADIO_BW_12K5, high, &tone);
	assert(sent);
	unsigned nominal = hz == 920000000u ? 2 : 1;
	unsigned actual = plan.dac / 16 - (high ? 0x60 : 0x40);
	unsigned deviation = dev_word - (wide ? 0x1520 : 0x1510);
	unsigned mic = mic_word - 0xE928;
	unsigned ctcss = (level_word & 0x7Fu) - 0x30;
	assert(actual == nominal);
	assert(mic == deviation && ctcss == deviation);
	assert(((uint32_t)freq_hi << 16 | freq_lo) == (ref_trim_tune_hz(hz, step * 100) + 5u) / 10u);
	// Characterize the full disagreement set independently of the same-row contract.
	assert((actual != deviation) == (step < 0 && hz != 915000000u));
	__CPROVER_assert(actual == deviation, "one FM key-up uses one factory row");
}
#else
static uint8_t sector[4096];
static bool load_sector(uint32_t addr, void *buf, uint32_t len)
{
	if (addr < CAL_SECTOR || addr - CAL_SECTOR + len > sizeof sector)
		return false;
	memcpy(buf, sector + (addr - CAL_SECTOR), len);
	return true;
}
int main(void)
{
	for (unsigned i = 0; i <= 65535; i++) {
		rt10_rf_chip_t kind = rt10_rf_attach(&bus, i);
		assert(kind == (i == 0x4829 ? RT10_RF_BK48XX : i == 0x6818 ? RT10_RF_FD6818 : RT10_RF_NONE));
	}
	sector[0x470] = 90;
	for (unsigned s = 0; s < 3; s++) {
		sector[0x51D + s] = 0x60 + s;
		sector[0x52C + s] = 0x40 + s;
		sector[0x5B5 + s] = sector[0x5C4 + s] = 3;
		sector[0x577 + s] = 0x20 + s;
		sector[0x586 + s] = 0x10 + s;
		sector[0x595 + s] = sector[0x5A4 + s] = 8 + s;
		sector[0x478 + 10*s] = 0x30 + s;
	}
	assert(rt10_cal_load(load_sector));
	const subtone_t tone = {TONE_CTCSS, 1000};
	unsigned checked = 0, mixed = 0;
	const uint32_t channels[] = {910000000u, 915000000u, 920000000u};
	for (unsigned i = 0; i < 3; i++)
	for (int step = -100; step <= 100; step++)
	for (int high = 0; high < 2; high++)
	for (int wide = 0; wide < 2; wide++) {
		uint32_t hz = channels[i];
		transmitting = false;
		fd_ok = rt10_rf_attach(&bus, 0x4829) == RT10_RF_BK48XX;
		rt10_rf_init();
		rt10_rf_rx(hz, wide, &tone, false);
		ref_trim(step * 100);
		assert(tx(hz, wide ? RADIO_BW_25K : RADIO_BW_12K5, high, &tone));
		unsigned nominal = plan.dac / 16 - (high ? 0x60 : 0x40);
		unsigned dev = dev_word - (wide ? 0x1520 : 0x1510);
		assert(nominal == (i == 2 ? 2u : 1u));
		assert(mic_word == 0xE928 + dev && (level_word & 0x7Fu) == 0x30 + dev);
		assert(((uint32_t)freq_hi << 16 | freq_lo) == (synth_hz(hz) + 5u) / 10u);
		assert((nominal != dev) == (step < 0 && i != 1));
		if (step >= -1 && step <= 0 && !high && !wide)
			printf("FM %u Hz, %+d ppb, synth=%u Hz, PA row=%u, deviation/mic/CTCSS row=%u (40=%04x 7D=%04x 51=%04x)\n",
				hz, step * 100, synth_hz(hz), nominal, dev, dev_word, mic_word, level_word);
		checked++;
		mixed += nominal != dev;
	}
	printf("All 65536 RT10 IDs matched. %u mixed rows in %u FM key-ups.\n", mixed, checked);
	assert(checked == 2412 && mixed == 800);
}
#endif
