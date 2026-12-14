// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
static void observe_level(const char *phase, unsigned input)
{
	tick();
	draw();
	char label[12];
	snprintf(label, sizeof label, "[SQ%u]", sm.view.squelch);
	CHECK(strstr(rendered, label) && sm.view.squelch == ui_view()->squelch);
	CHECK(sm.view.channel_number == 1 && sm.view.ch.rx_hz == 433450000);
	rx_signal(60, true);
	run(RADIO_POLL_MS);
	printf("%s raw=%u ui=%u level=%u threshold=%u audio=%u rx=%u display=%s\n",
	       phase, input, ui_view()->squelch, sm.view.squelch,
	       radio_squelch_open_below(sm.view.squelch), hw.audio, sm.view.state == RS_RX, rendered);
	rx_signal(120, true);
	wait_ms(200);
}

int main(void)
{
	prepare(false, false);
	setting(UI_SET_SQUELCH, 5);
	rx_signal(120, true);
	wait_ms(100);
	for (unsigned byte = 0; byte < 256; ++byte) {
		channel_t decoded;
		if (fread(&decoded, sizeof(decoded), 1, stdin) != 1)
			return 1;
		req(RREQ_ZONE_POS, 1);
		wait_ms(100);
		chans[1] = decoded;
		req(RREQ_ZONE_POS, 0);
		wait_ms(150);
		observe_level("LOAD", byte);
		if (byte == 1 || byte == 2) {
			logical(ACT_QUICK, GESTURE_PRESS);
			logical(ACT_DIGIT_2, GESTURE_PRESS);
			for (int i = 0; i < 4; i++)
				logical(ACT_NAV_DOWN, GESTURE_PRESS);
			logical(ACT_BACK, GESTURE_PRESS);
			observe_level("QUICK", byte);
			req(RREQ_ZONE_POS, 1);
			wait_ms(100);
			req(RREQ_ZONE_POS, 0);
			wait_ms(150);
			observe_level("RETURN", byte);
		}
	}
	CHECK(getchar() == EOF);
	printf("RESULT checks=%d failures=%d\n", checks, failures);
	return failures != 0;
}
