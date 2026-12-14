// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Included after the operator fixture. No modem is connected.
static void report_tune(const char *phase)
{
	tick();
	draw();
	show(phase);
	printf("STATE %s t=%u hz=%u channel=%u sel=%u rx=%u uiRx=%u src=%u target=%u private=%u reply=%u uiTarget=%u\n",
		phase, now, hw.rx_hz, sm.view.channel_number, sm.dual_sel,
		sm.view.state == RS_RX, ui_st.dual.rx, sm.view.dmr.call.src,
		sm.view.dmr.target_id, sm.view.dmr.target_private, sm.view.dmr.reply_active,
		ui_view()->dmr.target_id);
}

static void check_header(const char *phase)
{
	unsigned at = sim.air_count;
	req(RREQ_PTT, 1);
	logical(ACT_PTT, GESTURE_DOWN);
	wait_ms(500);
	CHECK(sm.view.state == RS_TX && sim.air_count > at);
	dmr_lc_t header = {0};
	if (sim.air_count > at)
		air_lc(at, &header);
	printf("AIR %s ch=%u hz=%u dst=%u private=%u\n", phase, sm.view.channel_number,
		hw.tx_hz, header.dst, header.flco == DMR_FLCO_UNIT_VOICE);
	CHECK(header.dst == sm.view.dmr.call.dst);
	req(RREQ_PTT, 0);
	logical(ACT_PTT, GESTURE_UP);
	wait_ms(700);
}

int main(int argc, char **argv)
{
	if (argc != 3)
		return 2;
	int mode = atoi(argv[1]);
	bool group = atoi(argv[2]);
	bool dual = mode < 4, key = mode >= 7;
	bool late = mode == 3 || mode == 6 || (key && mode % 2 == 0);
	pair_init();
	chans[4].color_code = mode == 1 || mode == 5 || mode == 9 || mode == 10 ? 3 : 2;
	if (key) {
		// Make the two DMR memories adjacent in this synthetic zone.
		zones[0].count = 2;
		zones[0].channels[1] = 4;
		if (mode >= 11)
			chans[4].contact = 3;
		req(RREQ_ZONE, 1);
		req(RREQ_ZONE, 0);
		CHECK(sm.view.channel_number == 1);
		setting(UI_SET_UPDOWN_HOME, 0);
	}
	radio_settings_t s = sm.set;
	s.reply_s = mode == 2 ? 0 : 10;
	radio_sm_set_settings(&sm, &s, now);
	wait_ms(100);
	if (dual) {
		setting(UI_SET_UPDOWN_HOME, 2);
		setting(UI_SET_DUAL_TALK_BACK, 0);
		CHECK(ui_svc_dual(two, 1));
		wait_ms(200);
		await_side(1);
		tick();
		await_side(0);
		tick();
		CHECK(sm.dual_sel == 1 && ui_st.dual.sel == 1);
	}
	printf("CONFIG mode=%d group=%u dual=%u late=%u ccB=%u reply=%u\n", mode, group,
		dual, late, chans[4].color_code, s.reply_s);
	uint8_t lc[9];
	mk_lc(lc, group, group ? 201 : 9996543, 9995555);
	unsigned delivered = 0, filtered = 0;
	// A emits three headers and two superframes, then a terminator. A burst
	// scheduled while tuned elsewhere never reaches the simulated modem.
	for (int t = -540; t <= 360; t += INPUT_SCAN_MS) {
		if (t == 0) {
			report_tune("listening");
			CHECK(sm.view.state == RS_RX && hw.rx_hz == chans[1].rx_hz);
			CHECK(sm.view.dmr.call.src == 9995555);
			if (!dual && !key && !late)
				req(RREQ_ZONE_POS, 3);
		}
		if (t % 60 == 0) {
			if (hw.rx_hz != chans[1].rx_hz) {
				++filtered;
			} else {
				++delivered;
				if (t < -360 || t == 360)
					burst_lc(lc, 2, t == 360);
				else {
					unsigned i = (t + 360) % 360 / 60;
					burst_voice(i, 2, i == 5 ? lc : NULL);
				}
			}
		}
		run(INPUT_SCAN_MS);
		if ((dual || key) && !late && t >= 0 && t < 180)
			input_engine_step(&engine, t < 80 ? 1u << K_UP : 0, 0, now, received, NULL);
		if (now % 50 == 0)
			tick();
		if (t + INPUT_SCAN_MS == 180)
			report_tune("midstream");
	}
	printf("STREAM delivered=%u filtered=%u\n", delivered, filtered);
	CHECK(delivered + filtered == 16);
	CHECK(late ? filtered == 0 : filtered > 0);
	if (late) {
		wait_ms(200);
		report_tune("terminated");
		if (dual || key)
			button(K_UP, 80);
		else
			req(RREQ_ZONE_POS, 3);
	}
	wait_ms(1800);
	report_tune("settled");
	if (key)
		CHECK(sm.view.channel_number == 4);
	check_header("first");
	wait_ms(11000);
	report_tune("expired");
	check_header("second");
	printf("RESULT checks=%d failures=%d\n", checks, failures);
	return failures != 0;
}
