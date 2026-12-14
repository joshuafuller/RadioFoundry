// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
static radio_req_t buffer[RADIO_QUEUE_LEN];
static bool asynchronous;

static int xQueueSend(void *q, const radio_req_t *r, TickType_t wait)
{
	CHECK(q == requests && wait == 0);
	if (!asynchronous) {
		radio_sm_request(&sm, r, now);
		return pdTRUE;
	}
	if (depth == RADIO_QUEUE_LEN)
		return 0;
	buffer[depth++] = *r;
	accepted++;
	if (depth > peak)
		peak = depth;
	return pdTRUE;
}

static void consume(void)
{
	for (unsigned i = 0; i < depth; i++)
		radio_sm_request(&sm, &buffer[i], now);
	depth = 0;
}

static void setup_walk(bool mono, bool dual)
{
	prepare(mono, true);
	static const unsigned ids[3] = {1, 7, 8};
	static const char *const names[3] = {"North", "East", "West"};
	zones[0].channels[0] = 4;
	zones[0].count = 4;
	for (int i = 0; i < 3; i++) {
		unsigned n = ids[i];
		zones[0].channels[i + 1] = n;
		chans[n] = chans[4];
		chans[n].rx_hz = chans[n].tx_hz = 439100000 + 100000 * i;
		chans[n].contact = i == 0 ? 1 : i == 1 ? 3 : 2;
		strcpy(chans[n].name, names[i]);
	}
	req(RREQ_ZONE, 1);
	req(RREQ_ZONE, 0);
	wait_ms(200);
	if (dual) {
		const ui_dual_ref_t pair[2] = {{false,0,0},{false,1,0}};
		CHECK(ui_svc_dual(pair, 1));
		wait_ms(900);
		CHECK(sm.dual_sel == 1 && ui_st.dual.pane[1].number == 6);
	} else {
		req(RREQ_ZONE_POS, 1);
		wait_ms(150);
		CHECK(sm.view.channel_number == 1);
	}
}

static void detent(int step)
{
	run(INPUT_SCAN_MS);
	input_engine_step(&engine, 0, step, now, received, NULL);
}

static void observe_side(unsigned side)
{
	for (int i = 0; i < 500 && sm.dual_at != side; ++i)
		run(5);
	CHECK(sm.view.scan == SCAN_DUAL && sm.dual_at == side);
}

int main(int argc, char **argv)
{
	if (argc != 5)
		return 2;
	int mono = atoi(argv[1]), dual = atoi(argv[2]), schedule = atoi(argv[3]), amount = atoi(argv[4]);
	setup_walk(mono, dual);
	printf("CASE mono=%d dual=%d delivery=%d amount=%d capacity=%u\n", mono, dual, schedule, amount,
	       (unsigned)RADIO_QUEUE_LEN);
	show("initial");
	asynchronous = true;
	if (dual) {
		// A already occupies Local's first entry. A zone key should skip it.
		logical(ACT_ZONE_DOWN, GESTURE_PRESS);
		if (schedule != 0)
			consume();
	}
	if (schedule == 2 || schedule == 3) {
		for (int i = 0; i < abs(amount); ++i) {
			detent(amount > 0 ? 1 : -1);
			if (schedule == 2)
				consume();
		}
	} else if (amount)
		detent(amount);
	tick();
	draw();
	show("pending");
	printf("FIFO accepted=%u peak=%u dropped=%u left=%u\n", accepted, peak, req_dropped, depth);
	consume();
	asynchronous = false;
	wait_ms(1200);
	if (dual) {
		observe_side(0);
		tick();
		CHECK(sm.view.channel_number == 4 && hw.rx_hz == 438500000);
		printf("HOP selected=%u tuner=%u ui=%u\n", sm.dual_sel, sm.view.channel_number,
		       ui_st.dual.pane[1].number);
		observe_side(1);
		run(15);
	}
	tick();
	draw();
	show("settled");
	printf("VIEW shown=%u uiHz=%u radio=%u rxHz=%u side=%u tuned=%u\n",
	       dual ? ui_st.dual.pane[1].number : ui_view()->channel_number,
	       dual ? ui_st.dual.pane[1].rx_hz : ui_view()->ch.rx_hz,
	       sm.view.channel_number, hw.rx_hz, sm.dual_sel, sm.dual_at);
	unsigned first = sim.air_count;
	req(RREQ_PTT, 1);
	logical(ACT_PTT, GESTURE_DOWN);
	wait_ms(500);
	CHECK(sm.view.state == RS_TX && sim.air_count > first);
	dmr_lc_t lc = {0};
	if (sim.air_count > first)
		air_lc(first, &lc);
	printf("AIR ch=%u hz=%u dst=%u unit=%u\n", sm.view.channel_number, hw.tx_hz, lc.dst,
	       lc.flco == DMR_FLCO_UNIT_VOICE);
	req(RREQ_PTT, 0);
	logical(ACT_PTT, GESTURE_UP);
	wait_ms(700);
	CHECK(cp_writes == 0);
	printf("RESULT checks=%d failures=%d\n", checks, failures);
	return failures != 0;
}
