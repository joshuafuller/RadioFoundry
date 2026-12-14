// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
static void watch_side(unsigned side)
{
	for (int i = 0; i < 400 && sm.dual_at != side; ++i)
		run(5);
	CHECK(sm.view.scan == SCAN_DUAL && sm.dual_at == side && sm.dual_sel == 1);
	tick();
	draw();
}

static void sample_vfo(const char *label)
{
	show(label);
	printf("FREQ %s selected=%u at=%u vfo=%u pane=%u rx=%u tx=%u transmitting=%d seeded=%u stored=%u\n",
	       label, sm.dual_sel, sm.dual_at, ui_st.dual.pane[1].vfo, ui_st.dual.pane[1].rx_hz,
	       hw.rx_hz, hw.tx_hz, sm.view.state == RS_TX, sm.vfo_seeded, sm.vfo_ch.rx_hz);
}

int main(int argc, char **argv)
{
	if (argc != 5)
		return 2;
	int mono = atoi(argv[1]), seeded = atoi(argv[2]), at = atoi(argv[3]), early = atoi(argv[4]);
	prepare(mono, true);
	if (seeded) {
		req(RREQ_VFO_SET, 146550000);
		wait_ms(200);
		req(RREQ_ZONE_POS, 3);
		wait_ms(200);
	}
	CHECK(sm.vfo_seeded == seeded);
	zones[0].channels[0] = 4;
	zones[0].channels[1] = 1;
	zones[0].count = 2;
	req(RREQ_ZONE, 1);
	req(RREQ_ZONE, 0);
	wait_ms(200);
	const ui_dual_ref_t pair[2] = {{false, 0, 0}, {false, 1, 0}};
	CHECK(ui_svc_dual(pair, 1));
	wait_ms(900);
	// Start near the beginning of a visit. Change only the receiver phase.
	watch_side(!at);
	watch_side(at);
	sample_vfo("before");
	logical(ACT_VFO_TOGGLE, GESTURE_PRESS);
	sample_vfo("first");
	if (!early)
		watch_side(1);
	sample_vfo("keying");
	req(RREQ_PTT, 1);
	logical(ACT_PTT, GESTURE_DOWN);
	wait_ms(400);
	sample_vfo("call");
	CHECK(sm.view.state == RS_TX && sm.view.vfo);
	req(RREQ_PTT, 0);
	logical(ACT_PTT, GESTURE_UP);
	wait_ms(700);
	logical(ACT_VFO_TOGGLE, GESTURE_PRESS);
	wait_ms(900);
	watch_side(1);
	sample_vfo("memory");
	CHECK(!sm.view.vfo && sm.view.channel_number == 6);
	logical(ACT_VFO_TOGGLE, GESTURE_PRESS);
	wait_ms(900);
	watch_side(1);
	sample_vfo("again");
	CHECK(sm.view.vfo);
	printf("RESULT checks=%d failures=%d\n", checks, failures);
	return failures != 0;
}
