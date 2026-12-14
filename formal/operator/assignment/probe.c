// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "input/keyassign.h"

static void initialize_role(void)
{
	board.display = &lcd;
	board.keymap = keymap;
	board.keymap_len = LEN(keymap);
	board.side_keys = side_keys;
	board.side_key_count = LEN(side_keys);
	board.home_keys = home_keys;
	board.home_key_count = LEN(home_keys);
	setup_codeplug();
	codec_present = true;
	sim_flash_create(0x40000u, &reset_map);
	CHECK(storage_init());
	start();
	req(RREQ_ZONE_POS, 3);
	run(100);
	display_init();
	ui_svc_keys_poll();
}

static void actual_press(int held)
{
	input_engine_init(&engine, got_keymap, LEN(got_keymap), now);
	input_engine_set_timing(&engine, 600, 120);
	input_engine_step(&engine, 0, 0, now, received, NULL);
	button(2, held ? 820 : 80);
	show("pressed");
	printf("PRESS held=%d short=%d long=%d monitor=%u filter=%u picker=%u\n", held,
	       ui_svc_setting_get(UI_SET_KEY_FIRST + 2), ui_svc_setting_get(UI_SET_KEY_FIRST + 3),
	       sm.view.dmr.hear_all_latch, applied.listen.hear_all, !strcmp(screen.screen, "picker"));
	hear_call(true, 3100, 9997001, 2, 1, false);
	CHECK(sm.view.dmr.call.dst == 3100);
	printf("GATE accepted=%u\n", sm.view.dmr.state == RDMR_RX);
}

int main(int argc, char **argv)
{
	if (argc != 3 && argc != 5)
		return 2;
	int mode = atoi(argv[1]), hold = atoi(argv[2]);
	if (argc == 5) {
		cp_quick[0] = atoi(argv[3]);
		cp_quick[2] = atoi(argv[4]);
		cp_serial++;
	}
	initialize_role();
	if (argc == 3) {
		uint8_t slot = UI_SET_KEY_FIRST + 2 + hold;
		CHECK(ui_svc_setting_set(slot, KEYFN_MONITOR_TOGGLE));
		CHECK(!ui_svc_setting_set(slot, KEYFN_COUNT));
		CHECK(ui_svc_setting_get(slot) == KEYFN_MONITOR_TOGGLE);
		CHECK(cp_quick[0] == 0 && cp_quick[2] == 0);
		if (mode > 0) {
			ui_svc_keys_poll();
			CHECK(storage_job_busy());
		}
		if (mode >= 2) {
			cp_quick_fail = mode == 2;
			storage_job_poll();
			ui_svc_keys_poll();
			CHECK(!storage_job_busy());
		}
		printf("SLOTS marker=%u value=%u pending=%u\n", cp_quick[0], cp_quick[2], storage_job_busy());
	}
	actual_press(hold);
	printf("RESULT failures=%d\n", failures);
	return failures != 0;
}
