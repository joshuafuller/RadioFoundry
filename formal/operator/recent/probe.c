// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
static void incoming(uint32_t src, bool group)
{
	hear_call(group, group ? 9 : 9996543, src, 2, 1, true);
	wait_ms(260);
	CHECK(sm.view.dmr.last.src == src);
}

static void row_state(const char *label)
{
	tick();
	draw();
	show(label);
	const radio_dmr_view_t *d = &sm.view.dmr;
	const ui_recent_t *r = ui_recent_get(screen.focus);
	printf("ROW %s index=%u n=%u src=%u dst=%u group=%u core=%u unit=%u reply=%u\n", label,
	        screen.focus, ui_recent_count(), r ? r->src : 0, r ? r->dst : 0, r && r->group,
	        d->focus_id, d->focus_private, d->reply_active);
	printf("ORDER %s", label);
	for (int i = 0; i < ui_recent_count(); i++)
		printf(" %u", ui_recent_get(i)->src);
	puts("");
}

int main(int argc, char **argv)
{
	if (argc != 4)
		return 2;
	int layout = atoi(argv[1]), mode = atoi(argv[2]), sec = atoi(argv[3]);
	prepare(layout, true);
	radio_settings_t rs = sm.set;
	rs.reply_s = sec;
	radio_sm_set_settings(&sm, &rs, now);
	wait_ms(100);
	printf("CONFIG mono=%d mode=%d window=%d cap=%u dmr=%d sms=%d\n",
	        layout, mode, sec, UI_RECENT_MAX, CONFIG_DMR, CONFIG_DMR_SMS);
	if (mode == 10) {
		for (int i = 0; i < UI_RECENT_MAX; i++)
			incoming(9997000 + i, false);
	} else if (mode < 9) {
		if (mode != 1 && mode != 3)
			incoming(9991234, false);
		if (mode == 1 || mode == 3 || mode == 4 || mode == 5)
			incoming(9992222, true);
	}
	button(K_GREEN, 80);
	button(K_0 + 3, 80);
	if (mode == 4)
		button(K_DOWN, 80);
	if (mode == 10)
		button(K_UP, 80);
	row_state("opened");
	CHECK(!strcmp(screen.screen, "recent"));
	if (mode == 3 || mode == 5 || mode == 9)
		incoming(9991234, false);
	if (mode == 2 || (mode >= 6 && mode <= 8))
		incoming(9992222, true);
	if (mode == 4 || mode == 10)
		incoming(9993333, false);
	if (mode == 6) {
		button(K_DOWN, 80);
		button(K_UP, 80);
	}
	if (mode == 8)
		wait_ms(11000);
	row_state("refreshed");
	CHECK(!strcmp(screen.screen, "recent"));
	if (mode == 7) {
		button(K_GREEN, 80);
		show("accepted");
	}
	if (mode != 11) {
		unsigned before = sim.air_count;
		req(RREQ_PTT, 1);
		logical(ACT_PTT, GESTURE_DOWN);
		wait_ms(500);
		CHECK(sm.view.state == RS_TX && sim.air_count > before);
		dmr_lc_t start = {0}, end = {0};
		if (sim.air_count > before)
			air_lc(before, &start);
		req(RREQ_PTT, 0);
		logical(ACT_PTT, GESTURE_UP);
		wait_ms(900);
		if (sim.air_count > before) {
			CHECK(sim.air[sim.air_count - 1].kind == DMR_BURST_TERMINATOR_LC);
			air_lc(sim.air_count - 1, &end);
		}
		printf("AIR dst=%u unit=%u tail=%u tailUnit=%u\n", start.dst,
		       start.flco == DMR_FLCO_UNIT_VOICE, end.dst, end.flco == DMR_FLCO_UNIT_VOICE);
		CHECK(start.dst == end.dst && start.flco == end.flco);
	} else {
		CHECK(ui_recent_count() == 0 && sm.view.dmr.focus_id == 0);
	}
	CHECK(cp_writes == 0);
	printf("RESULT checks=%d failures=%d\n", checks, failures);
	return failures != 0;
}
