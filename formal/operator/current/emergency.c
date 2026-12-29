// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended to the host fixture. Time is relative to the first automatic key.
int main(int argc, char **argv)
{
	if (argc != 3)
		return 2;
	int mode = atoi(argv[1]);
	unsigned ms = atoi(argv[2]);
	dmr_start(true);
	dmr_emergency_settings_t es;
	dmr_emergency_settings_default(&es);
	es.mode = mode == 3 ? DMR_EMERGENCY_MODE_ALARM_CALL : DMR_EMERGENCY_MODE_CALL;
	es.hot_mic_s = 4;
	es.alarm_tries = 3;
	es.dst = 9;
	dmr_emergency_set_settings(&es);
	run(20);
	unsigned first = sim.air_count;
	CHECK(dmr_emergency_start());
	dmr_lc_t lc;
	if (mode == 0) {
		dmr_emergency_cancel();
	} else if (mode == 3) {
		run(ms);
		CHECK(dmr_emergency_state() == DMR_EMERGENCY_ALARM && !sm.em_keyed);
		dmr_emergency_cancel();
	} else {
		for (int i = 0; !sm.em_keyed && i < 8; ++i)
			run(5);
		CHECK(sm.em_keyed && sm.ptt);
		run(300);
		CHECK(sm.view.state == RS_TX && sim.air_count > first);
		air_lc(first, &lc);
		CHECK(sim.air[first].kind == DMR_BURST_VOICE_LC_HEADER && (lc.svc & DMR_SVC_EMERGENCY) && lc.dst == 9);
		if (mode == 1) {
			dmr_emergency_cancel();
		} else if (mode == 2) {
			run(ms - 300);
			CHECK(!sm.em_keyed && !sm.ptt && dmr_emergency_state() == DMR_EMERGENCY_ACTIVE);
		} else {
			req(RREQ_PTT, 1);
			CHECK(!sm.em_keyed && sm.ptt);
			run(ms - 300);
			CHECK(sm.ptt && sm.view.state == RS_TX);
			CHECK(dmr_emergency_hot_mic() == (ms < 4000));
			req(RREQ_PTT, 0);
			CHECK(!sm.ptt);
		}
	}
	unsigned end = sim.air_count;
	int keys = hw.tx_calls;
	bool automatic = false;
	unsigned first_auto = 0, last_auto = 0;
	for (unsigned t = 5; t <= 1000; t += 5) {
		run(5);
		if (sm.em_keyed) {
			if (!first_auto)
				first_auto = t;
			last_auto = t;
		}
		if (t == 30)
			automatic = sm.em_keyed;
	}
	printf("first_auto_in_1000ms=%u last_auto_in_1000ms=%u\n", first_auto, last_auto);
	bool held = sm.ptt;
	unsigned late = sim.air_count;
	run(300);
	unsigned voice = 0;
	for (unsigned i = late; i < sim.air_count; ++i)
		voice += sim.air[i].kind == DMR_BURST_VOICE;
	printf("ms=%u auto30=%d ptt1000=%d voice1000_1300=%u extra_keys=%d\n", ms, automatic, held, voice, hw.tx_calls - keys);
	printf("RESULT %d %d %d\n", automatic, held, voice != 0);
	run(5000);
	CHECK(!sm.em_keyed && !sm.ptt && sm.view.state == RS_IDLE);
	if (mode == 0 || mode == 1 || mode == 3)
		CHECK(dmr_emergency_state() == DMR_EMERGENCY_IDLE);
	if (mode == 0)
		CHECK(sim.air_count == first);
	if (mode == 3) {
		for (unsigned i = end; i < sim.air_count; ++i)
			CHECK(sim.air[i].kind != DMR_BURST_VOICE);
	}
	dmr_emergency_cancel();
	run(30);
	first = sim.air_count;
	tx_once();
	CHECK(sim.air_count > first);
	air_lc(first, &lc);
	CHECK(!(lc.svc & DMR_SVC_EMERGENCY) && lc.dst == 201);
	printf("checks=%d failures=%d\n", checks, failures);
	return failures != 0;
}
