// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include <stdint.h>
#include <stdlib.h>
#include <setjmp.h>
#include <stdio.h>
#include "app/power_off.h"
#include "radio/power_switch.h"
#include "board.h"
#include "crash/crash.h"

#ifdef __CPROVER__
extern unsigned nondet_unsigned(void);
extern _Bool nondet_bool(void);
#define REQUIRE(c, m) __CPROVER_assert((c), (m))
#define ASSUME(c) __CPROVER_assume(c)
#else
static uint32_t seed = 0x126352u;
static unsigned nondet_unsigned(void) { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return seed; }
static bool nondet_bool(void) { return (nondet_unsigned() & 1) != 0; }
#define REQUIRE(c, m) assert((c) && (m))
#define ASSUME(c) do { if (!(c)) return; } while (0)
#endif

/* This is an induction step over every reachable switch state, not a
 * finite enumeration of long traces. The reference run length is separate. */
void proof_switch(void)
{
	bool button = nondet_bool(), released = nondet_bool(), active = nondet_bool();
	unsigned run = nondet_unsigned();
	unsigned need = button ? 20 : 3;
	ASSUME(run <= need);
	ASSUME(!button || released || run == 0);
	pwrsw_t s = { .polls = (uint8_t)run, .released = released };
	unsigned expected = !active ? 0 : button && !released ? 0 : run < need ? run + 1 : need;
	bool answer = pwrsw_off(&s, button, active);
	REQUIRE(s.polls == expected, "exact consecutive active count and saturation");
	REQUIRE(answer == (expected == need), "off exactly at the required count");
	REQUIRE(s.released == (released || (button && !active)), "release memory is monotonic");
	unsigned mv = nondet_unsigned();
	REQUIRE(pwrsw_battery_off(mv) == (mv < 5500), "flat 6000 mV pack cannot be mistaken for off");
}

static bool locked, writing, dropped, flushed, dark, knob_reason, last_off;
static unsigned now, reads, streak, start_streak;
static unsigned scenario;
static bool switch_at_start;
#ifndef __CPROVER__
static jmp_buf stop;
#endif

static void finish(void)
{
#ifdef __CPROVER__
	exit(0);
#else
	longjmp(stop, 1);
#endif
}

static bool sample(void)
{
	if (++reads > 40) finish();
#ifdef __CPROVER__
	bool off = nondet_bool();
#else
	bool off = scenario == 0 ? false : scenario == 1 ? true : scenario == 2 ? (reads % 2 == 0) :
		scenario == 3 ? (reads % 3 == 0) : nondet_bool();
#endif
	last_off = off;
	if (dropped) streak = off ? 0 : streak + 1;
	else start_streak = off ? start_streak + 1 : 0;
	return off;
}
static void latch(bool on)
{
	REQUIRE(!on, "shutdown never reasserts the latch");
	REQUIRE(locked && !writing, "latch drop is between writes under storage lock");
	if (scenario == 10) {
		REQUIRE(flushed && dark, "startup saves and darkens before dropping latch");
		REQUIRE(start_streak >= 3, "startup off requires three consecutive readings");
	}
	dropped = true;
}
static void backlight(uint8_t pct) { REQUIRE(pct == 0, "shutdown darkens screen"); dark = true; }
static const hal_display_t display = { .set_backlight = backlight };
static hal_power_t power = { .latch = latch, .switch_off = sample };
const board_t board = { .power = &power, .display = &display };
void storage_lock(void)
{
	REQUIRE(!locked, "storage lock acquired only once");
	writing = false; /* An in-progress write completes before mutex acquisition. */
	locked = true;
}
void storage_unlock(void)
{
	REQUIRE(locked && dropped && now == 500, "storage remains locked for the supply fall interval");
	locked = false;
}
bool settings_flush(void) { flushed = true; return true; }
void hal_delay_ms(uint32_t ms)
{
	if (dropped && now == 0) REQUIRE(locked && ms == 500, "500 ms protected supply fall");
	if (dropped && now >= 500) REQUIRE(!locked, "storage lock released when supply survives");
	if (dropped) now += ms;
	REQUIRE(now <= 6500, "bounded execution time does not overflow");
}
bool crash_reboot(const hal_system_t *sys, uint8_t mode, uint8_t why)
{
	(void)sys;
	REQUIRE(dropped && !locked && now >= 2500, "restart only after supply wait with lock released");
	REQUIRE(mode == HAL_REBOOT_NORMAL && why == CRASH_WHY_POWER_OFF, "restart mode and diagnostic reason");
	REQUIRE(last_off ? RFOUNDRY_CHARGE && switch_at_start : knob_reason && streak >= 3,
		"restart needs charging entry or three consecutive on readings after knob shutdown");
	finish();
	return false;
}
static void reset(void)
{
	locked = dropped = flushed = dark = last_off = false;
	writing = nondet_bool();
	now = reads = streak = start_streak = 0;
	knob_reason = nondet_bool();
	switch_at_start = nondet_bool();
	power.switch_at_start = switch_at_start;
}
void proof_shutdown(void)
{
	reset();
	scenario = 0;
	power_latch_off(knob_reason);
}
void proof_startup(void)
{
	reset();
	scenario = 10;
	knob_reason = true;
	power_start_check();
	REQUIRE(!dropped && !locked && !flushed && !dark, "startup cancellation leaves latch and storage untouched");
#if RFOUNDRY_POWER_BUTTON
	REQUIRE(reads == 0, "button startup is left to housekeeping");
#endif
}
#ifndef __CPROVER__
int main(void)
{
	for (unsigned i = 0; i < 50000; i++) proof_switch();
	for (unsigned i = 0; i < 20000; i++) {
		reset();
		scenario = i < 4 ? i : 4;
		if (setjmp(stop) == 0) power_latch_off(knob_reason);
	}
	/* Startup's internal static switch is initially zero. */
	if (setjmp(stop) == 0) proof_startup();
	puts("native replay: 50000 switch steps, 20000 shutdown traces, startup control passed");
	return 0;
}
#endif
