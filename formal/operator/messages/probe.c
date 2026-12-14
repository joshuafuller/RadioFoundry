// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
static void msg_arrival(uint32_t src, const char *text)
{
	static dmrBurst_t bursts[DMR_DATA_MAX_BURSTS];
	int n = dmrDataBuildIPText(false, 9996543, src, text, DMR_TYPE_RATE_1_2, 0, bursts,
	                           DMR_DATA_MAX_BURSTS);
	CHECK(n > 0);
	for (int i = 0; i < n; i++) {
		now += 60;
		dmrDataServiceRxBurst(&bursts[i], now);
	}
	wait_ms(150);
	ui_msg_t msg;
	CHECK(ui_svc_msg_get(0, &msg) != 0 && msg.src == src);
}

static void ptt_probe(void)
{
	unsigned before = sim.air_count;
	req(RREQ_PTT, 1);
	logical(ACT_PTT, GESTURE_DOWN);
	wait_ms(500);
	dmr_lc_t voice = {0};
	if (sim.air_count > before) {
		CHECK(sm.view.state == RS_TX);
		air_lc(before, &voice);
	}
	printf("VOICE id=%u group=%u frames=%u\n", voice.dst, voice.flco == DMR_FLCO_GROUP_VOICE,
	       sim.air_count - before);
	req(RREQ_PTT, 0);
	logical(ACT_PTT, GESTURE_UP);
	wait_ms(750);
}

static void check_data(unsigned before)
{
	wait_ms(3500);
	unsigned n = 0;
	for (unsigned i = before; i < sim.air_count; ++i) {
		if (sim.air[i].kind != DMR_BURST_DATA_HEADER)
			continue;
		const uint8_t *h = sim.air[i].payload;
		unsigned dst = ((unsigned)h[2] << 16) | ((unsigned)h[3] << 8) | h[4];
		unsigned src = ((unsigned)h[5] << 16) | ((unsigned)h[6] << 8) | h[7];
		printf("HEADER id=%u group=%u src=%u\n", dst, h[0] >> 7, src);
		++n;
	}
	printf("SENT count=%u frames=%u\n", n, sim.air_count - before);
}

static void contact_case(int record, int op)
{
	button(K_GREEN, 80);
	button(K_0 + 1, 80);
	for (int i = 0; i < record + 3 + CONFIG_CONTACT_EDIT; ++i)
		button(K_DOWN, 80);
	show("contact");
	printf("FOCUS id=%u unit=%u\n", sm.view.dmr.focus_id, sm.view.dmr.focus_private);
	if (!op) {
		ptt_probe();
		return;
	}
	button(K_HASH, 80);
	show("actions");
	button(K_0 + 3, 80);
	show("compose");
	unsigned before = sim.air_count;
	if (op == 2 || op == 4) {
		button(K_UP, 80);
		button(K_GREEN, 80);
		button(K_0 + 2, 80);
		button(K_0 + 3, 80);
		show("draft");
		button(K_RED, 80);
		show("backspace");
	}
	if (op == 3) {
		msg_arrival(9994444, "next");
		show("interrupted");
		before = sim.air_count;
	}
	if (op == 2)
		button(K_RED, 800);
	else
		button(K_GREEN, 80);
	show("action");
	check_data(before);
}

static void inbox_case(int count, int op)
{
	if (op != 8)
		msg_arrival(9991234, "first");
	button(K_GREEN, 80);
	button(K_0 + 2, 80);
	show("list");
	if (op == 8) {
		CHECK(sms_inbox_count() == 0);
		return;
	}
	button(K_GREEN, 80);
	show("opened");
	uint16_t id = ui_svc_msg_get(0, NULL);
	for (int i = 0; i < count; ++i)
		msg_arrival(9996000 + i, "next");
	tick();
	draw();
	show("refreshed");
	printf("INBOX size=%d index=%d stored=%u focus=%u unit=%u\n", sms_inbox_count(),
	       ui_svc_msg_find(id, NULL, false), id, sm.view.dmr.focus_id, sm.view.dmr.focus_private);
	if (op == 9) {
		button(K_DOWN, 80);
		button(K_UP, 80);
		show("revisited");
		printf("MOVED focus=%u unit=%u\n", sm.view.dmr.focus_id, sm.view.dmr.focus_private);
	}
	if (op == 5 || op == 9) {
		ptt_probe();
		return;
	}
	unsigned before = sim.air_count;
	if (op == 7)
		button(K_UP, 80);
	show("selected");
	button(K_GREEN, 80);
	show("action");
	check_data(before);
	printf("AFTER size=%d index=%d\n", sms_inbox_count(), ui_svc_msg_find(id, NULL, false));
}

int main(int argc, char **argv)
{
	if (argc != 4)
		return 2;
	int mono = atoi(argv[1]), row = atoi(argv[2]), op = atoi(argv[3]);
	board.caps |= CAP_KEYPAD;
	prepare(mono, true);
	printf("CONFIG layout=%d row=%d op=%d dmr=%d sms=%d data=%d edit=%d aprs=%d inbox=%d\n",
	       mono, row, op, CONFIG_DMR, CONFIG_DMR_SMS, CONFIG_DMR_DATA_CORE, CONFIG_CONTACT_EDIT,
	       CONFIG_APRS, DMR_DATA_INBOX_SIZE);
	if (op <= 4)
		contact_case(row, op);
	else
		inbox_case(row, op);
	CHECK(cp_writes == 0);
	printf("RESULT checks=%d failures=%d\n", checks, failures);
	return failures != 0;
}
