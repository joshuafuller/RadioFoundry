// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
int main(int argc, char **argv)
{
	if (argc != 4) return 2;
	int nx = atoi(argv[1]), delay = atoi(argv[2]), release = atoi(argv[3]);
	if (nx) setup_codeplug_nxdn(); else setup_codeplug_p25();
	codec_present = nx;
	start();
	if (nx) nxdn_defaults(); else p25_defaults();
	aud.feed = true;
	req(RREQ_ZONE_POS, 2);
	run(100);
	req(RREQ_VFO, 1);
	req(RREQ_VFO_SET, 446100000);
	req(RREQ_MODE, nx ? RADIO_MODE_NXDN : RADIO_MODE_P25);
	run(100);
	CHECK(sm.view.vfo && sm.view.ch.tx_hz == 446100000 && !hw.keyed);
	CHECK(sm.view.ch.mode == (nx ? RADIO_MODE_NXDN : RADIO_MODE_P25));
	int before = hw.tx_calls;
	req(RREQ_PTT, 1);
	run(delay);
	bool at_edit = hw.keyed;
	req(RREQ_VFO_TX, 451000000);
	if (!release) run(500 - delay);
	int keys = hw.tx_calls - before;
	uint32_t selected = sm.view.ch.tx_hz, sent = hw.keyed ? hw.tx_hz : 0;
	CHECK(release || (hw.keyed && keys == 1));
	req(RREQ_PTT, 0);
	run(1600);
	CHECK(hw.tx_calls == before + keys && !hw.keyed && !sm.ptt && sm.view.state == RS_IDLE);
	printf("OBS %d %d %d %d %d %u %u\n", nx, delay, release, at_edit, keys, selected, sent);
	return failures != 0;
}
