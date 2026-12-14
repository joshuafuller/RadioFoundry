// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended to a private copy of the host fixture. Calls and frames exist only in memory.
int main(int argc, char **argv)
{
	if (argc != 5 && argc != 6)
		return 2;
	int manual = atoi(argv[1]), heard = atoi(argv[2]), phase = atoi(argv[3]), focus = atoi(argv[4]);
	prepare(argc == 6 && atoi(argv[5]), true);
	radio_settings_t rs = sm.set;
	rs.reply_s = phase == 3 ? 0 : 3;
	radio_sm_set_settings(&sm, &rs, now);
	if (manual)
		req(RREQ_DMR_TARGET, 888);
	run(100);
	if (heard)
		hear_call(heard == 1, heard == 1 ? 9 : 9996543, 9995555, 2, 1, true);
	if (phase == 1)
		run(3200);
	if (phase == 2)
		req(RREQ_REPLY_CANCEL, 0);
	run(100);
	uint32_t base = manual ? 888 : 201;
	uint32_t row[] = { 0, 9991234u | (1u << 24), base, base | (1u << 24) };
	if (argc == 6) {
		tick();
		button(K_HASH, 820);
		if (screen.focus == 1)
			button(K_UP, 80);
		CHECK(screen.focus == 0 && !strcmp(ui_app_focus_label(), "TG 201 Main Ops"));
		show("picker");
		CHECK(!strcmp(screen.screen, "picker"));
	} else {
		req(RREQ_DMR_FOCUS, (int32_t)row[focus]);
	}
	run(30);
	const radio_dmr_view_t *d = &sm.view.dmr;
	printf("manual=%d heard=%d phase=%d focus=%d view=%u active=%d row=%u rowPrivate=%d ",
	       manual, heard, phase, focus, d->target_id, d->reply_active, d->focus_id, d->focus_private);
	CHECK(d->focus_id == (row[focus] & 0xffffffu) && d->focus_private == (row[focus] >> 24));
	unsigned first = sim.air_count;
	req(RREQ_PTT, 1);
	run(500);
	CHECK(sm.view.state == RS_TX && sim.air_count > first);
	dmr_lc_t lc;
	air_lc(first, &lc);
	printf("dst=%u private=%d ", lc.dst, lc.flco == DMR_FLCO_UNIT_VOICE);
	CHECK(lc.flco == DMR_FLCO_UNIT_VOICE || lc.flco == DMR_FLCO_GROUP_VOICE);
	CHECK(d->call.dst == lc.dst && d->call.group == (lc.flco == DMR_FLCO_GROUP_VOICE));
	req(RREQ_DMR_FOCUS, 0);
	req(RREQ_DMR_TARGET, 7001);
	run(200);
	printf("mid=%u ", d->call.dst);
	req(RREQ_PTT, 0);
	run(1000);
	dmr_lc_t tail;
	CHECK(sim.air[sim.air_count - 1].kind == DMR_BURST_TERMINATOR_LC);
	air_lc(sim.air_count - 1, &tail);
	printf("tail=%u tailPrivate=%d ", tail.dst, tail.flco == DMR_FLCO_UNIT_VOICE);
	run(3600);
	first = sim.air_count;
	tx_once();
	CHECK(sim.air_count > first);
	air_lc(first, &lc);
	printf("later=%u laterPrivate=%d failures=%d\n", lc.dst, lc.flco == DMR_FLCO_UNIT_VOICE, failures);
	return failures != 0;
}
