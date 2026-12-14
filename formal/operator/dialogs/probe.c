// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "keys.inc"
static const uint8_t *bits;
enum { OK_BTN, BACK_BTN, UP_BTN, DOWN_BTN, QUICK_BTN, HASH_BTN, NUM_BTN };
static void tap(unsigned code) { button(bits[code], 80); }
static void hold_key(unsigned code) { button(bits[code], 820); }

static void start_map(int layout)
{
	const keymap_entry_t *maps[] = {mapping0, mapping1, mapping2};
	const uint8_t *codes[] = {physical0, physical1, physical2};
	const unsigned lengths[] = {LEN(mapping0), LEN(mapping1), LEN(mapping2)};
	bits = codes[layout];
	board.caps |= CAP_KEYPAD;
	board.no_key_lock = layout == 2;
	prepare(false, true);
	board.keymap = maps[layout];
	board.keymap_len = lengths[layout];
	cp_serial++;
	ui_svc_keys_poll();
	display_init();
	setting(UI_SET_UPDOWN_HOME, 2);
	wait_ms(150);
}

static void target_state(const char *where)
{
	tick();
	draw();
	show(where);
	printf("STATE %s tg=%u private=%u manual=%u contact=%u power=%u writes=%d\n",
	       where, sm.view.dmr.target_id, sm.view.dmr.target_private, sm.view.dmr.target_manual,
	       chans[4].contact, chans[4].power, cp_writes);
}

static void call_after(const char *phase)
{
	unsigned n = sim.air_count;
	req(RREQ_PTT, 1);
	logical(ACT_PTT, GESTURE_DOWN);
	wait_ms(500);
	dmr_lc_t voice = {0};
	CHECK(sm.view.state == RS_TX && sim.air_count > n);
	if (sim.air_count > n)
		air_lc(n, &voice);
	printf("AIR %s ch=%u dst=%u unit=%u\n", phase, sm.view.channel_number,
	       voice.dst, voice.flco == DMR_FLCO_UNIT_VOICE);
	req(RREQ_PTT, 0);
	logical(ACT_PTT, GESTURE_UP);
	wait_ms(700);
}


static void test_controls(int layout, int kind)
{
	if (kind == 6) {
		hold_key(HASH_BTN);
		show("hash");
		hold_key(BACK_BTN);
		tap(OK_BTN);
		tap(NUM_BTN + 3);
		show("recent");
		hold_key(BACK_BTN);
		show("returned");
	} else if (kind == 7) {
		tap(OK_BTN);
		tap(NUM_BTN + 1);
		tap(DOWN_BTN);
		tap(DOWN_BTN);
		tap(layout == 2 ? NUM_BTN + 10 : HASH_BTN);
		show("before");
		settings_t old, after;
		settings_read(&old);
		channel_t original = chans[4];
		unsigned n = sim.air_count;
		tap(NUM_BTN + 7);
		show("disabled");
		settings_read(&after);
		CHECK(!memcmp(&old, &after, sizeof(old)));
		CHECK(!memcmp(&original, &chans[4], sizeof(original)) && cp_writes == 0);
		CHECK(!storage_job_busy() && sim.air_count == n);
		printf("UNCHANGED settings=1 channel=1 writes=0 frames=0\n");
	} else {
		hold_key(DOWN_BTN);
		show("held-down");
		printf("GESTURE press=%u holds=%u repeats=%u locked=%d\n", presses, holds, repeats, ui_st.locked);
	}
}

int main(int argc, char **argv)
{
	if (argc != 5)
		return 2;
	int layout = atoi(argv[1]), down = atoi(argv[2]), dialog = atoi(argv[3]), save = atoi(argv[4]);
	start_map(layout);
	printf("CASE layout=%d direction=%d dialog=%d save=%d\n",layout,down,dialog,save);
	if (dialog >= 6) {
		test_controls(layout, dialog);
	} else {
		tap(down ? DOWN_BTN : UP_BTN);
		target_state("stepped");
		if (dialog == 4 || dialog == 5) {
			tap(QUICK_BTN);
			tap(NUM_BTN + 1);
			tap(BACK_BTN);
		}
		int press0 = presses, long0 = holds;
		if (save) {
			hold_key(OK_BTN);
			storage_job_poll();
			wait_ms(150);
		}
		printf("GESTURE press=%d holds=%d\n", presses - press0, holds - long0);
		target_state("held");
		switch (dialog) {
		case 0: case 4: tap(OK_BTN); break;
		case 1: tap(QUICK_BTN); break;
		case 2: hold_key(HASH_BTN); break;
		case 3: tap(QUICK_BTN); tap(NUM_BTN + 1); break;
		case 5: tap(QUICK_BTN); break;
		}
		show("dialog");
		tap(BACK_BTN);
		target_state("closed");
		CHECK(!strcmp(screen.screen, "home"));
		call_after("closed");
		req(RREQ_ZONE_POS, 0);
		wait_ms(150);
		req(RREQ_ZONE_POS, 3);
		wait_ms(150);
		target_state("revisit");
		call_after("revisit");
	}
	printf("RESULT checks=%d failures=%d\n", checks, failures);
	return failures != 0;
}
