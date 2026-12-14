// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// One fresh radio per event order. The only reference to time inside the stack
// is the receive timestamp or one-shot deadline, never a prediction of target.
static void played(bool group)
{
	uint32_t dst = group ? 9 : 9996543;
	hear_call(group, dst, 9995555, 2, 1, false);
	CHECK(sm.view.dmr.state == RDMR_RX);
	tick();
	uint8_t lc[9];
	mk_lc(lc, group, dst, 9995555);
	burst_lc(lc, 2, true);
	run(100);
	tick();
}

static uint32_t packed(bool group)
{
	return group ? 9u : (9995555u | (1u << 24));
}

int main(int argc, char **argv)
{
	if (argc != 5)
		return 2;
	int origin = atoi(argv[1]), offset = atoi(argv[3]), action = atoi(argv[4]);
	bool group = atoi(argv[2]);
	prepare(false, true);
	radio_settings_t rs = sm.set;
	rs.reply_s = 3;
	radio_sm_set_settings(&sm, &rs, now);
	run(100);
	const radio_dmr_view_t *d = &sm.view.dmr;
	if (origin >= 1 && origin <= 4) {
		played(!group);
		req(RREQ_REPLY_CANCEL, 0);
		wait_ms(150);
		switch (origin) {
		case 1: req(RREQ_DMR_TARGET, packed(!group)); break;
		case 2: req(RREQ_DMR_CALL_BACK, 0); break;
		case 3: logical(ACT_CALL_BACK, GESTURE_PRESS); break;
		case 4: button(K_HASH, 80); button(K_0 + 1, 80); break;
		}
	} else if (origin == 5) {
		req(RREQ_DMR_CONTACT, 2);
	} else if (origin == 6) {
		req(RREQ_DMR_TARGET, 888);
	}
	wait_ms(120);
	show("base");
	printf("base=%u baseUnit=%d manual=%d stored=%d\n", d->target_id, d->target_private,
	       d->target_manual, chans[4].contact);
	uint32_t deadline;
	if (origin == 6) {
		req(RREQ_DMR_FOCUS, packed(group));
		tx_once();
		req(RREQ_DMR_FOCUS, 0);
		CHECK(sm.one_shot && sm.one_shot_until != 0);
		deadline = sm.one_shot_until;
	} else {
		played(group);
		deadline = dmr_call_view()->last_heard_ms + 3000u;
	}
	CHECK(d->reply_active);
	if (action == 1)
		req(RREQ_DMR_CALL_BACK, 0);
	if (action == 2)
		req(RREQ_DMR_TARGET, packed(group));
	if (action == 3)
		req(RREQ_REPLY_CANCEL, 0);
	if (action == 4)
		logical(ACT_CALL_BACK, GESTURE_PRESS);
	uint32_t at = deadline + offset;
	CHECK(at > now && at - now < 4000 && (at - now) % 5 == 0);
	if (failures)
		return 1;
	run(at - now);
	tick();
	draw();
	show("before");
	printf("at=%u deadline=%u active=%d shot=%d left=%u view=%u viewUnit=%d ",
	       now, deadline, d->reply_active, d->one_shot, d->reply_s, d->target_id, d->target_private);
	unsigned first = sim.air_count;
	req(RREQ_PTT, 1);
	run(500);
	CHECK(sm.view.state == RS_TX && sim.air_count > first);
	dmr_lc_t h, t;
	air_lc(first, &h);
	req(RREQ_DMR_CALL_BACK, 0);
	req(RREQ_DMR_TARGET, 777);
	req(RREQ_DMR_TARGET_CLEAR, 0);
	run(150);
	printf("dst=%u unit=%d mid=%u ", h.dst, h.flco == DMR_FLCO_UNIT_VOICE, d->call.dst);
	req(RREQ_PTT, 0);
	run(1000);
	CHECK(sim.air[sim.air_count - 1].kind == DMR_BURST_TERMINATOR_LC);
	air_lc(sim.air_count - 1, &t);
	printf("tail=%u tailUnit=%d ", t.dst, t.flco == DMR_FLCO_UNIT_VOICE);
	run(3600);
	first = sim.air_count;
	tx_once();
	CHECK(sim.air_count > first);
	air_lc(first, &h);
	printf("later=%u laterUnit=%d writes=%d failures=%d\n", h.dst,
	       h.flco == DMR_FLCO_UNIT_VOICE, cp_writes, failures);
	return failures != 0;
}
