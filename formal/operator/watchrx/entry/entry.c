// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended after the operator and watchrx fixtures. Like hrc7000RxChainTest,
// the modeled registers supply deframe and late-entry interrupts to the C driver.
#include "modem/hrc7000/hrc7000_dmr.h"

static hrc7000_t chip;
static hrc7000_dmr_t engine7;
static uint32_t reg7[0x600 / 4], us7;
static uint8_t ram7[0xa00];
static unsigned events7, attached7, skipped7, accepted7, exact7;
static int first7 = -1;
#define REG7(off) reg7[(off) / 4]
static uint32_t time7(void *ctx) { return us7; }
static void clear7(void) { REG7(C7_SYS_INTERP_LIST) = 0; }
static void notify7(void *ctx) { clear7(); }
static const hrc7000_dmr_ops_t ops7 = { .now_us = time7, .notify = notify7 };

static void drain7(void)
{
	dmr_event_t ev;
	dmr_burst_t b;
	while (hrc7000_dmr_pop(&engine7, &ev, &b)) {
		if (ev.kind == DMR_EV_BURST_RX) {
			events7++;
			if (ev.burst->kind == DMR_BURST_VOICE && ev.burst->lc_valid)
				attached7++;
			// The radio fixture owns the slot clock. Preserve the driver's burst.
			sim_rx_at(ev.burst, sim.slot);
		}
	}
}

static void slot7(unsigned side)
{
	us7 += 30000;
	REG7(C7_LAYER2_STATUS) = side << 30;
	hrc7000_dmr_isr_timeslot(&engine7, false);
	drain7();
}

static void deliver7(unsigned kind, unsigned index, const uint8_t *payload, const uint8_t *embedded)
{
	slot7(1);
	slot7(0);
	if (hw.rx_hz != chans[4].rx_hz) {
		skipped7++;
		return;
	}
	const bool voice = kind == DMR_BURST_VOICE;
	if (voice)
		memcpy(ram7 + C7_VOICE_RAM, payload, 27);
	else
		memcpy(ram7 + C7_RX_RAM, payload, 12);
	if (embedded)
		memcpy(ram7 + C7_RX_RAM, embedded, 9);
	// Direct mode, CC 2. The driver supplies the slot association, LC and CRC flags.
	REG7(C7_RX_TYPE_INFO) = (2u << 4) | (voice ? ((index + 1u) << 12) | (index == 0) : (kind << 8) | 2u);
	REG7(C7_SYS_INTERP_LIST) = (1u << 3) | (embedded ? 1u << 2 : 0u) | C7_SYS_FM_RX;
	unsigned before = events7;
	hrc7000_dmr_isr_sys(&engine7);
	clear7();
	drain7();
	CHECK(events7 == before + 1);
}

static void record7(const uint8_t *bits)
{
	unsigned index = 0;
	for (unsigned j = 0; j < 6; j++)
		index |= bits[j] << j;
	if (first7 < 0)
		first7 = (int)index;
	bool exact = index == (unsigned)first7 + accepted7 && index < 36;
	for (unsigned j = 0; j < VOCODER_BITS; j++)
		exact = exact && bits[j] == ((index >> (j % 6)) & 1u);
	exact7 += exact;
	accepted7++;
}

enum { SPLIT, SAME, A_OTHER, B_OTHER, A_EXCLUDES };
enum { NORMAL, NO_PI, START_E, START_F, ALL_VOICE, NO_KEY, ALT_ID, START_A2, START_A, EXCLUDE };

static void configure7(int mode, int topology, int pattern, int phase, int window)
{
	lcd.width = 240;
	lcd.height = 320;
	receiver(SINGLE, pattern == EXCLUDE ? EXCLUDED : LISTED, 0, pattern == NO_KEY ? MISSING_KEY : FULL_PI);
	if (topology != SPLIT) {
		chans[1].rx_hz = chans[1].tx_hz = chans[4].rx_hz;
		chans[1].listen_list = topology == A_EXCLUDES ? 0 : 1;
		chans[1].rx_only = true;
		for (int n = 1; n <= 4; n += 3) {
			uint16_t check = codeplug_name_check(chans[n].name);
			bool other = n == 1 ? topology == A_OTHER : topology == B_OTHER;
			uint8_t tag[] = { CODEPLUG_KIND_DMR_AES, 2, (uint8_t)check, (uint8_t)(check >> 8),
					  CODEPLUG_TAG_TX, DMR_AES_ALG_AES256, other ? ALT : KEY_B };
			kv_t3_set(CODEPLUG_KEY_CH_TAG + n - 1, tag, sizeof tag);
		}
		reload_channel();
	}
	radio_settings_t rs = sm.set;
	rs.reply_s = window;
	radio_sm_set_settings(&sm, &rs, now);
	run(100);
	CHECK(settings_flush());
	run(100);
	CHECK(sm.view.channel_number == 4 && sm.view.dmr.target_id == 201);
	CHECK(sm.view.ch.aes_ref == (topology == B_OTHER ? ALT : KEY_B) + 1);
	if (mode != SINGLE) {
		CHECK(ui_svc_dual(two, mode == SELECTED_B));
		await_side(0);
		await_side(1);
	}
	run(phase);
	CHECK(!sm.view.dmr.hear_all && !sm.view.dmr.reply_active && sim.started);
	hrc7000_attach(&chip, reg7, ram7);
	hrc7000_dmr_init(&engine7, &chip, &ops7);
	engine7.fm_rx = clear7;
	hrc7000_dmr_run(&engine7);
	hrc7000_dmr_configure(&engine7, &sim.cfg);
	hrc7000_dmr_set_cc_filter(&engine7, 2);
	v_decode_hook = record7;
	aud.feed = true;
}

// Keep the carrier present for the scan probe only on the call frequency.
// The driver model supplies deframes. The host's radio task still owns tuning.
static void signal7(unsigned ms)
{
	for (unsigned t = 0; t < ms; t += 5) {
		unsigned channel = sm.view.channel_number;
		hw.st.rssi_dbm = hw.rx_hz == chans[4].rx_hz ? -75 : -125;
		run(5);
		if (channel != sm.view.channel_number) {
			hrc7000_dmr_rx_restart(&engine7);
			hrc7000_dmr_configure(&engine7, &sim.cfg);
		}
	}
}

static void incoming7(int pattern, unsigned lag)
{
	dmr_lc_t l = { .flco = DMR_FLCO_GROUP_VOICE, .dst = 9, .src = 9991234, .fid = 0x10, .svc = DMR_SVC_PRIVACY };
	uint8_t lc[9], block[12];
	dmr_lc_pack(&l, lc);
	dmr_lc_encode_full(lc, DMR_RS_MASK_VOICE_HEADER, block);
	unsigned heard = 0;
	bool headers = pattern == NORMAL || pattern == NO_PI || pattern == NO_KEY ||
		       pattern == ALT_ID || pattern == EXCLUDE;
	for (int i = 0; i < 3; i++) {
		if (headers) {
			heard += hw.rx_hz == chans[4].rx_hz;
			deliver7(DMR_BURST_VOICE_LC_HEADER, 0, block, NULL);
		}
		signal7(60);
	}
	uint8_t id = pattern == ALT_ID ? ALT : KEY_B;
	uint8_t pi[12] = { 0x25, 0x10, id, 1, 2, 3, 4, 0, 0, 9 };
	uint16_t crc = dmr_crc_ccitt(pi, 10) ^ DMR_CRC_MASK_PI;
	pi[10] = (uint8_t)(crc >> 8);
	pi[11] = (uint8_t)crc;
	if (pattern != NO_PI)
		deliver7(DMR_BURST_PI_HEADER, 0, pi, NULL);
	signal7(60);
	uint8_t key[DMR_AES_KEY_BYTES];
	example_bytes(id, key);
	aes256_ctx_t aes;
	aes256Init(&aes, key);
	unsigned start = pattern == START_E ? 4 : pattern == START_F ? 5 : pattern == START_A2 ? 6 : 0;
	// Without any opening LC, model a chip first reporting voice at F with the embedded LC.
	if (headers && !heard)
		start = 5;
	for (unsigned i = 0; i < 12; i++) {
		uint8_t v[27], iv[16], ks[DMR_AES_BURST_KS_BYTES];
		for (unsigned f = 0; f < 3; f++) {
			uint8_t bits[VOCODER_BITS];
			for (unsigned j = 0; j < VOCODER_BITS; j++)
				bits[j] = (uint8_t)(((3*i + f) >> (j % 6)) & 1u);
			ambeFecEncode(bits, v + 9 * f);
		}
		dmrAesIv(0x01020304, i / 6, iv);
		dmrAesBurstKeystream(&aes, iv, i % 6, ks);
		dmrAesApplyBurst(ks, v, false);
		if (i == 5)
			signal7(lag);
		bool embedded = i == (pattern == ALL_VOICE ? 5 : start) || i == 11;
		if (i >= start)
			deliver7(DMR_BURST_VOICE, i % 6, v, ((!heard && embedded) || i % 6 == 5) ? lc : NULL);
		else {
			slot7(1);
			slot7(0);
		}
		signal7(60);
		tick();
	}
	draw();
	show("CALL");
	dmr_call_stats_t cs;
	dmr_call_get_stats(&cs);
	const radio_dmr_view_t *d = &sm.view.dmr;
	ambe_voice_stats_t voice;
	ambeVoiceGetStats(&voice);
	printf("SINK headers=%u played=%u bursts=%u frames=%u lost=%u\n", heard, cs.rx_calls_played,
	       cs.rx_voice_bursts, voice.rx_in, voice.rx_lost);
	printf("DURING ch=%d id=%d rx=%d other=%d piSeen=%u attached=%u pi=%d drops=%u late=%u decoded=%u exact=%u first=%d away=%u warning=%d\n",
	       sm.view.channel_number, (int)sm.view.ch.aes_ref - 1, d->state == RDMR_RX, d->state == RDMR_RX_OTHER,
	       cs.rx_pi_headers, attached7, d->call.pi_header, cs.rx_enc_dropped, cs.rx_late_entries,
	       accepted7, exact7, first7, skipped7, strstr(rendered, "Encrypted: not played") != NULL);
	dmr_lc_encode_full(lc, DMR_RS_MASK_TERMINATOR, block);
	deliver7(DMR_BURST_TERMINATOR_LC, 0, block, NULL);
	hw.st.rssi_dbm = -125;
	wait_ms(300);
	show("AFTER");
	printf("END target=%u reply=%d last=%u total=%u recovered=%u\n", d->target_id, d->reply_active, d->last.dst,
	       accepted7, exact7);
}

// The host modem records the next PTT locally. Check both destination headers.
static void next7(int action)
{
	if (action == 2) {
		req(RREQ_REPLY_CANCEL, 0);
		wait_ms(100);
	}
	if (action == 3)
		wait_ms(10500);
	unsigned at = sim.air_count;
	uint32_t target = sm.view.dmr.target_id;
	req(RREQ_PTT, 1);
	run(500);
	int deny = sm.view.tx_deny;
	req(RREQ_PTT, 0);
	run(900);
	dmr_lc_t begin = {0}, tail = {0};
	if (sim.air_count > at) {
		CHECK(sim.air[at].kind == DMR_BURST_VOICE_LC_HEADER);
		air_lc(at, &begin);
		CHECK(sim.air[sim.air_count - 1].kind == DMR_BURST_TERMINATOR_LC);
		air_lc(sim.air_count - 1, &tail);
		CHECK(begin.flco == DMR_FLCO_GROUP_VOICE && begin.dst == tail.dst);
	} else
		CHECK(deny == TXDENY_AES_KEY);
	printf("PTT indicated=%u header=%u tail=%u deny=%d\n", target, begin.dst, tail.dst, deny);
}

int main(int argc, char **argv)
{
	if (argc != 8)
		return 2;
	int mode = atoi(argv[1]), topology = atoi(argv[2]), pattern = atoi(argv[3]), phase = atoi(argv[4]);
	int window = atoi(argv[5]), lag = atoi(argv[6]);
	configure7(mode, topology, pattern, phase, window);
	printf("INPUT mode=%d pair=%d pattern=%d phase=%d window=%d lag=%d start=%d\n",
	       mode, topology, pattern, phase, window, lag, sm.view.channel_number);
	incoming7(pattern, lag);
	CHECK(!sim.air_count);
	if (atoi(argv[7]))
		next7(atoi(argv[7]));
	return failures != 0;
}
