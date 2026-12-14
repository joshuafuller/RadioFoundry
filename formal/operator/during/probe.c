// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Keep a focused picker row while the far station is still speaking.
int main(int argc, char **argv)
{
	if (argc != 6)
		return 2;
	int layout = atoi(argv[1]), group = atoi(argv[2]), row = atoi(argv[3]);
	int window = atoi(argv[4]), ended = atoi(argv[5]);
	prepare(layout, true);
	radio_settings_t rs = sm.set;
	rs.reply_s = window ? 3 : 0;
	radio_sm_set_settings(&sm, &rs, now);
	wait_ms(100);
	button(K_HASH, 820);
	if (row) {
		button(K_DOWN, 80);
		button(K_DOWN, 80);
	}
	show("selected");
	const radio_dmr_view_t *d = &sm.view.dmr;
	CHECK(d->focus_id == (row ? 9991234u : 201u) && d->focus_private == row);
	hear_call(group, group ? 9 : 9996543, 9995555, 2, 1, ended);
	tick();
	draw();
	show("before");
	CHECK(!strcmp(screen.screen, "picker"));
	printf("selected=%u shown=%u focus=%u private=%d rx=%d reply=%d ", row ? 9991234u : 201u,
	       screen.focus, d->focus_id, d->focus_private, d->state == RDMR_RX, d->reply_active);
	CHECK((d->state == RDMR_RX) == !ended);
	unsigned first = sim.air_count;
	req(RREQ_PTT, 1);
	if (!ended) {
		CHECK(sm.view.state == RS_TX_DENIED && sm.view.tx_deny == TXDENY_BUSY);
		run(100);
		CHECK(sim.air_count == first);
		req(RREQ_PTT, 0);
		run(100);
		button(K_RED, 80);
		wait_ms(4500);
		printf("busy=1 sent=%u later=%u laterPrivate=%d failures=%d\n",
		       sim.air_count - first, d->target_id, d->target_private, failures);
		return failures != 0;
	}
	run(550);
	CHECK(sm.view.state == RS_TX && sim.air_count > first);
	if (sim.air_count <= first)
		return 1;
	dmr_lc_t header, tail;
	air_lc(first, &header);
	req(RREQ_PTT, 0);
	run(1000);
	CHECK(sim.air[sim.air_count - 1].kind == DMR_BURST_TERMINATOR_LC);
	air_lc(sim.air_count - 1, &tail);
	printf("dst=%u unit=%d tail=%u tailUnit=%d failures=%d\n", header.dst,
	       header.flco == DMR_FLCO_UNIT_VOICE, tail.dst, tail.flco == DMR_FLCO_UNIT_VOICE, failures);
	return failures != 0;
}
