// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended to the operator fixture in a temporary host tree.
#include "dmr/ambe/ambeFec.h"
#include "dmr/dmrAes.h"
#if !CONFIG_DMR_AES
#error This replay requires CONFIG_DMR_AES
#endif

enum { SINGLE, SELECTED_B, VISITING_B };
enum { LISTED, CONTACT, EXCLUDED };
enum { CLEAR, FULL_PI, SHORT_PI, LOST_PI, MISSING_KEY, OTHER_ID };
enum { FRAMES = 18, KEY_B = 7, ALT = 8 };
static uint8_t original[FRAMES][VOCODER_BITS];
static unsigned decoded, identical;

static void compare_frame(const uint8_t *bits)
{
	if (decoded < FRAMES && !memcmp(bits, original[decoded], VOCODER_BITS))
		identical++;
	decoded++;
}

// Generate deterministic test data in memory. Only the receiver's channel B is AES.
static void example_bytes(uint8_t id, uint8_t *out)
{
	for (unsigned i = 0; i < DMR_AES_KEY_BYTES; i++)
		out[i] = (uint8_t)(id + 13 * i);
}

static void receiver(int mode, int group, int monitor, int kind)
{
	pair_init();
	chans[1].listen_list = 0;
	chans[4].listen_list = group == EXCLUDED ? 0 : 1;
	chans[4].rx_only = true;
	uint16_t check = codeplug_name_check(chans[4].name);
	uint8_t tag[] = { CODEPLUG_KIND_DMR_AES, 2, (uint8_t)check, (uint8_t)(check >> 8),
			  CODEPLUG_TAG_TX, DMR_AES_ALG_AES256, KEY_B };
	uint8_t sys[CODEPLUG_SYS_HDR + 1] = { CODEPLUG_SYSTYPE_DMR_AES, CODEPLUG_SYS_TX };
	kv_t3_set(CODEPLUG_KEY_SYSTEM + 2, sys, sizeof sys);
	kv_t3_set(CODEPLUG_KEY_CH_TAG + 3, tag, sizeof tag);
	for (uint8_t id = KEY_B; id <= ALT; id++) {
		if (kind == MISSING_KEY && id == KEY_B)
			continue;
		uint8_t rec[CODEPLUG_TRAFFIC_HDR + DMR_AES_KEY_BYTES] = { 2, DMR_AES_ALG_AES256, id };
		example_bytes(id, rec + CODEPLUG_TRAFFIC_HDR);
		kv_t3_set(CODEPLUG_KEY_TRAFFIC + id, rec, sizeof rec);
	}
	req(RREQ_ZONE_POS, 3);
	run(100);
	if (monitor)
		req(RREQ_DMR_HEAR_ALL, 1);
	if (mode != SINGLE) {
		CHECK(ui_svc_dual(two, mode == SELECTED_B));
		await_side(0);
		await_side(1);
		CHECK(sm.dual_sel == (mode == SELECTED_B));
	} else {
		CHECK(sm.view.scan == SCAN_OFF);
	}
	CHECK(sm.view.channel_number == 4 && sm.view.dmr.target_id == 201);
	CHECK(sm.view.ch.kind == CODEPLUG_KIND_DMR_AES && sm.view.ch.aes_ref == KEY_B + 1);
	CHECK(applied.listen.hear_all == monitor && !sm.view.dmr.reply_active);
	CHECK((applied.crypt != NULL) == (kind != MISSING_KEY));
	if (kind != MISSING_KEY)
		CHECK(applied.tx_crypt_key_id == KEY_B);
	CHECK(sim.started && sm.view.dmr.codec && sm.view.dmr.cc == 2 && sm.view.dmr.ts == 1);
}

static void receive_fixture(int kind, uint32_t dst, int accepted)
{
	dmr_lc_t info = { .flco = DMR_FLCO_GROUP_VOICE, .dst = dst, .src = 9991234 };
	if (kind != CLEAR) {
		info.fid = 0x10;
		info.svc = DMR_SVC_PRIVACY;
	}
	uint8_t lc[9];
	dmr_lc_pack(&info, lc);
	// A rejected group ends the scan probe. Check admission before the dwell
	// expires, then deliver B's subsequent bursts only while tuned to B.
	const radio_dmr_view_t *d = &sm.view.dmr;
	unsigned away = 0;
	for (int i = 0; i < 3; i++) {
		if (sm.view.channel_number == 4)
			burst_lc(lc, 2, false);
		else
			away++;
		run(60);
		if (i == 0) {
			CHECK(sm.view.channel_number == 4);
			CHECK(d->state == (accepted ? RDMR_RX : RDMR_RX_OTHER));
			CHECK(d->call.dst == dst && d->call.src == info.src && d->call.group);
			printf(" rx=%d other=%d", d->state == RDMR_RX, d->state == RDMR_RX_OTHER);
		}
	}
	uint8_t id = kind == OTHER_ID ? ALT : KEY_B;
	uint8_t material[DMR_AES_KEY_BYTES], iv[16];
	aes256_ctx_t aes;
	example_bytes(id, material);
	aes256Init(&aes, material);
	dmrAesIv(0x01020304, 0, iv);
	if (kind != CLEAR) {
		dmr_burst_t pi = { .kind = DMR_BURST_PI_HEADER, .sync = DMR_SYNC_MS, .cc = 2,
			.crc_ok = true, .in_step = true, .len = 12,
			.payload = { kind == SHORT_PI ? 0x05 : 0x25, 0x10, id, 1, 2, 3, 4, 0, 0, (uint8_t)dst } };
		uint16_t crc = dmr_crc_ccitt(pi.payload, 10) ^ DMR_CRC_MASK_PI;
		pi.payload[10] = (uint8_t)(crc >> 8);
		pi.payload[11] = (uint8_t)crc;
		if (sm.view.channel_number != 4)
			away++;
		else if (kind != LOST_PI)
			sim_rx(&pi);
		run(60);
	}
	for (unsigned i = 0; i < 6; i++) {
		dmr_burst_t b = { .kind = DMR_BURST_VOICE, .voice_index = i,
			.sync = i == 0 ? DMR_SYNC_MS : DMR_SYNC_NONE, .cc = 2,
			.crc_ok = true, .in_step = true, .len = 27 };
		for (unsigned f = 0; f < 3; f++) {
			unsigned n = 3 * i + f;
			for (unsigned j = 0; j < VOCODER_BITS; j++)
				original[n][j] = (uint8_t)(((n + 1) >> (j % 5)) & 1u);
			ambeFecEncode(original[n], b.payload + 9 * f);
		}
		if (kind != CLEAR) {
			uint8_t ks[DMR_AES_BURST_KS_BYTES];
			dmrAesBurstKeystream(&aes, iv, i, ks);
			dmrAesApplyBurst(ks, b.payload, false);
		}
		if (sm.view.channel_number == 4)
			sim_rx(&b);
		else
			away++;
		run(60);
	}
	if (accepted) {
		CHECK(!away && sm.view.channel_number == 4 && d->state == RDMR_RX);
		CHECK(d->call.dst == dst && d->call.src == info.src && d->call.group);
		CHECK(d->call.encrypted == (kind != CLEAR));
		CHECK(d->call.pi_header == (kind != CLEAR && kind != LOST_PI));
	}
	printf(" away=%u pi=%d pcm=%d", away, d->call.pi_header, aud.pcm);
	if (sm.view.channel_number == 4)
		burst_lc(lc, 2, true);
	run(300);
}

int main(int argc, char **argv)
{
	if (argc != 7)
		return 2;
	int mode = atoi(argv[1]), group = atoi(argv[2]), monitor = atoi(argv[3]);
	int kind = atoi(argv[4]), accepted = atoi(argv[5]), expect = atoi(argv[6]);
	printf("mode=%d group=%d monitor=%d kind=%d expect=%d", mode, group, monitor, kind, expect);
	receiver(mode, group, monitor, kind);
	v_decode_hook = compare_frame;
	aud.feed = true;
	ambe_voice_stats_t before, after;
	dmr_call_stats_t c0, c1;
	ambeVoiceGetStats(&before);
	dmr_call_get_stats(&c0);
	receive_fixture(kind, group == CONTACT ? 201 : 9, accepted);
	dmr_call_get_stats(&c1);
	ambeVoiceGetStats(&after);
	unsigned count = after.rx_in - before.rx_in;
	printf(" in=%u decoded=%u identical=%u encDrops=%u\n", count, decoded, identical,
	       c1.rx_enc_dropped - c0.rx_enc_dropped);
	CHECK(count == (expect ? FRAMES : 0));
	CHECK(c1.rx_enc_dropped - c0.rx_enc_dropped == (accepted && !expect ? 6u : 0u));
	CHECK(decoded == count && identical == count && after.rx_bad == before.rx_bad);
	CHECK(sim.air_count == 0);
	return failures != 0;
}
