// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended to the host fixture. Requests cross the same radio state machine as the UI.
int main(int argc, char **argv)
{
	if (argc != 6)
		return 2;
	int mode = atoi(argv[1]), quick = atoi(argv[2]), focus = atoi(argv[3]);
	int cc = atoi(argv[4]), offset = atoi(argv[5]);
	prepare(false, true);
	radio_settings_t settings = sm.set;
	settings.reply_s = 3;
	radio_sm_set_settings(&sm, &settings, now);
	run(100);
	if (mode != 3) {
		added_contact = (contact_t){ "Contact", 3200, mode == 0 ? CONTACT_GROUP : CONTACT_PRIVATE, 2 };
		req(RREQ_DMR_TARGET, 3200 | (mode == 1 ? 1 << 24 : 0));
	}
	if (quick)
		req(RREQ_DMR_TS, mode < 2 ? 1 : 2);
	if (cc != 2)
		req(RREQ_DMR_CC, cc);
	run(100);
	hear_call(false, 9996543, 9995555, cc, 1, true);
	CHECK(sm.view.dmr.reply_active);
	uint32_t until = dmr_call_view()->last_heard_ms + 3000u;
	if (focus)
		req(RREQ_DMR_FOCUS, 888);
	uint32_t delay = until + offset - now;
	if (delay > 3100 || delay % 5 != 0)
		return 2;
	run(delay);
	CHECK(now == until + offset);
	unsigned first = sim.air_count;
	req(RREQ_PTT, 1);
	run(450);
	if (sm.view.state != RS_TX || sim.air_count <= first)
		return 3;
	unsigned ch = sm.view.channel_number, hz = hw.tx_hz;
	int tx_cc = sim.cfg.cc;
	int ts = sim.air[first].ts;
	dmr_lc_t h;
	air_lc(first, &h);
	CHECK(sim.air[first].kind == DMR_BURST_VOICE_LC_HEADER);
	CHECK(h.flco == DMR_FLCO_UNIT_VOICE || h.flco == DMR_FLCO_GROUP_VOICE);
	// The running call must not adopt a changed contact, CC or slot.
	req(RREQ_DMR_TARGET, 777);
	req(RREQ_DMR_TS, ts == 1 ? 2 : 1);
	req(RREQ_DMR_CC, 7);
	run(150);
	CHECK(sm.view.state == RS_TX && sim.cfg.cc == tx_cc && hw.tx_hz == hz && sm.view.channel_number == ch);
	req(RREQ_PTT, 0);
	run(1000);
	unsigned voice = 0;
	for (unsigned i = first; i < sim.air_count; i++) {
		CHECK(sim.air[i].ts == ts);
		if (sim.air[i].kind == DMR_BURST_VOICE) {
			voice++;
		} else {
			dmr_lc_t lc;
			air_lc(i, &lc);
			CHECK(lc.dst == h.dst && lc.flco == h.flco);
		}
	}
	CHECK(voice && sim.air[sim.air_count - 1].kind == DMR_BURST_TERMINATOR_LC);
	CHECK(cp_writes == 0);
	printf("offset=%d voice=%u checks=%d failures=%d\n", offset, voice, checks, failures);
	printf("RESULT %u %u %d %d %u %u\n", h.dst, (unsigned)(h.flco == DMR_FLCO_UNIT_VOICE), ts, tx_cc, ch, hz);
	return failures != 0;
}
