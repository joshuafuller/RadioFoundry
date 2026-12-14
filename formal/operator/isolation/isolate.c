// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// This file is appended to the operator test translation unit only for the isolation experiment.
static bool allow_clear;
static int clear_count;
void __real_radio_req_dmr_target_clear(void);
void __wrap_radio_req_dmr_target_clear(void)
{
	clear_count++;
	if (allow_clear)
		__real_radio_req_dmr_target_clear();
}

int main(int argc, char **argv)
{
	if (argc != 4)
		return 2;
	bool cross = atoi(argv[1]), notify = atoi(argv[3]);
	allow_clear = atoi(argv[2]);
	pair_init();
	if (cross) {
		CHECK(ui_svc_dual(two, 1));
		await_side(1);
	} else {
		req(RREQ_ZONE_POS, 3);
		run(150);
	}
	CHECK(sm.view.channel_number == 4);
	CHECK(ui_svc_talk_to(9, false, UI_TALK_PERMANENT));
	if (cross) {
		CHECK(ui_svc_dual(two, 0));
		await_side(0);
	}
	CHECK(ui_svc_talk_to(9991234, true, UI_TALK_TEMPORARY));
	CHECK(sm.view.dmr.target_private && sm.view.dmr.target_id == 9991234);
	CHECK(sm.view.channel_number == (cross ? 1 : 4));
	uint32_t prev = cp_serial;
	storage_job_poll();
	CHECK(clear_count == 1 && cp_serial == prev + 1);
	CHECK(cp_writes == 1 && written == 4 && chans[1].contact == 1 && chans[4].contact == 3);
	printf("cross=%d clear=%d notify=%d pendingManual=%d beforeTick=%u ", cross, allow_clear, notify,
	       sm.manual, sm.view.dmr.target_id);
	// Only the fake codeplug's change notification is masked. The new record is always written.
	if (!notify)
		cp_serial = prev;
	run(200);
	req(RREQ_PTT, 1);
	run(500);
	CHECK(sm.view.state == RS_TX && sm.view.channel_number == (cross ? 1 : 4));
	printf("ch=%d dst=%u group=%d checks=%d failures=%d\n", sm.view.channel_number,
	       sm.view.dmr.call.dst, sm.view.dmr.call.group, checks, failures);
	req(RREQ_PTT, 0);
	run(700);
	return failures != 0;
}
