// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Reads the Lean model's vector lines ("<code> <input hex> <expected hex>") on stdin and prints the same line with the
// C code's result in place of the expected value, so a diff of the two files shows every disagreement.
#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
#include "dmr/fec/dmrFec.h"
#include "dmr/fec/dmrCach.h"
#include "dmr/call/dmr_lc.h"
#include "dmr/dmrData.h"
#include "dmr/dmrDataService.h"
#include "dmr/dmr_data_api.h"
#include "dmr/dmrAes.h"
#include "dmr/dmrPrivacy.h"
#include "dmr/ambe/ambeFec.h"
#include "dmr/trunk/t3_pdu.h"
#include "dmr/trunk/t3_plan.h"
#include "dmr/trunk/t3_sys.h"
#include "fec/trellis.h"
#include "hotspot/dmrDataFrame.h"
#include "dmr/bsOutbound.h"
#include "dmr/sfr.h"

void formalPdataTerminator(uint32_t dst, uint32_t src, bool firstTry, uint8_t ns, dmrBurst_t *out);
bool formalPdataForUs(uint32_t ownId, uint32_t talkGroup, uint32_t src, uint32_t dst, bool group, bool member);
int formalPdataServiceShort(bool group, uint32_t dst, uint32_t src, const uint8_t *data, int length, dmrBurst_t *out);
int formalPdataServiceBursts(const dmrBurst_t *in, int count, dmrBurst_t *out);
int formalPdataReply(uint32_t ownId, uint32_t talkGroup, uint32_t src, uint32_t dst, bool group,
					 bool responseRequested, dmrDataRxResult_t result, uint8_t *response, uint32_t *replyDst);
int formalPdataQueueReply(void);
int formalPdataServiceUdp(bool group, uint32_t dst, uint32_t src, uint16_t srcPort, uint16_t dstPort,
					  const uint8_t *payload, int length, dmrDataPacket_t *packet, dmrDataUDP_t *udp);
void formalPdataUdpStates(uint8_t out[5]);
int formalPdataServiceIpChain(uint8_t out[8]);
int formalPdataServiceIpChainPolicy(bool enabled, const uint8_t delivery[3]);
int formalPdataEmergencyTx(uint32_t ownId, uint32_t dst, bool group, uint8_t fid, uint8_t tries);
int formalPdataEmergencyRx(uint32_t ownId, uint32_t talkGroup, uint32_t target, uint32_t source, bool group,
					  bool member, uint8_t fid, uint32_t *eventSource);
void formalPdataSetIpId(uint16_t id);
int formalAmbeVoiceTxOrder(const uint8_t *ids, int count, uint8_t *out);
int formalAmbeVoiceRxOrder(const uint8_t *ids, int count, uint8_t *out);

// Keep the production PI builder private: including its translation unit lets this harness call that static function
// without adding a firmware API solely for a proof.
#include "dmr/call/dmr_call.c"
// Both private translation units use rx_burst; keep each static function distinct inside this harness.
#define rx_burst sfr_runner_rx_burst
#include "dmr/sfrRunner.c"
#undef rx_burst

// The C's constants by the spec's names (DMR_TYPE_*, DMR_LCSS_*, and the sync patterns the code builds bursts with)
struct named { const char *name; unsigned long long v; };
static const struct named DTYPES[] = {
	{"pi_header", DMR_TYPE_PI_HEADER}, {"voice_lc_header", DMR_TYPE_VOICE_LC_HEADER}, {"terminator_lc", DMR_TYPE_TERMINATOR_LC},
	{"csbk", DMR_TYPE_CSBK}, {"mbc_header", DMR_TYPE_MBC_HEADER}, {"mbc_cont", DMR_TYPE_MBC_CONT},
	{"data_header", DMR_TYPE_DATA_HEADER}, {"rate_1_2", DMR_TYPE_RATE_1_2}, {"rate_3_4", DMR_TYPE_RATE_3_4},
	{"idle", DMR_TYPE_IDLE}, {"rate_1", DMR_TYPE_RATE_1}, {0, 0}};	// 11, Unified Single Block Data: no constant in the C
static const struct named LCSS[] = {
	{"single", DMR_LCSS_SINGLE}, {"first", DMR_LCSS_FIRST}, {"last", DMR_LCSS_LAST},
	{"continuation", DMR_LCSS_CONTINUATION}, {0, 0}};
static unsigned long long lookup(const struct named *t, const char *n)
{
	for (; t->name; t++)
		if (!strcmp(t->name, n)) return t->v;
	return ~0ULL;
}

static int hexbytes(const char *s, uint8_t *out)
{
	int n = 0;
	for (; s[0] && s[1]; s += 2) {
		char b[3] = {s[0], s[1], 0};
		out[n++] = (uint8_t)strtoul(b, NULL, 16);
	}
	return n;
}

static int hexwords(const char *s, uint32_t *out, int max)
{
	int n = 0;
	while (strlen(s) >= 8 && n < max) {
		char word[9] = {0};
		memcpy(word, s, 8);
		out[n++] = (uint32_t)strtoul(word, NULL, 16);
		s += 8;
	}
	return n;
}

static void phex(const uint8_t *b, int n)
{
	for (int i = 0; i < n; i++)
		printf("%02x", b[i]);
}

static void pbursts(const dmrBurst_t *bursts, int count)
{
	for (int i = 0; i < count; i++)
	{
		printf("%02x%02x", bursts[i].dataType, bursts[i].length);
		phex(bursts[i].payload, bursts[i].length);
	}
}

static bool data_crypt(const void *ctx, uint8_t alg, uint32_t mi, uint8_t *data, int length)
{
	(void)ctx; (void)alg; (void)mi; (void)data; (void)length;
	return true;
}

static void data_header_observation(dmrDataRxResult_t result)
{
	const dmrDataPacket_t *p = &dmrDataRxPacket;
	uint8_t fields[] = {result, p->dpf, p->sap, p->group, p->responseRequested, p->blocksToFollow,
		p->padOctets, p->sendSeq, p->ddFormat, p->padBits, p->response, p->firstTry,
		(uint8_t)(p->dst >> 16), (uint8_t)(p->dst >> 8), (uint8_t)p->dst,
		(uint8_t)(p->src >> 16), (uint8_t)(p->src >> 8), (uint8_t)p->src};
	phex(fields, sizeof fields);
	putchar('\n');
}

static int bit_at(const uint8_t *b, int n)
{
	return (b[n / 8] >> (7 - n % 8)) & 1;
}

static void bit_put(uint8_t *b, int n, int v)
{
	uint8_t mask = (uint8_t)(0x80u >> (n % 8));
	if (v) b[n / 8] |= mask;
	else b[n / 8] &= (uint8_t)~mask;
}

static void full_voice(const uint8_t voice[27], const uint8_t center[6], uint8_t burst[33])
{
	memset(burst, 0, 33);
	for (int i = 0; i < 216; i++) bit_put(burst, i < 108 ? i : i + 48, bit_at(voice, i));
	for (int i = 0; i < 48; i++) bit_put(burst, 108 + i, bit_at(center, i));
}

static void unpack_dibits(const uint8_t packed[25], uint8_t dibits[98])
{
	for (int i = 0; i < 98; i++)
		dibits[i] = (packed[i / 4] >> (6 - 2 * (i % 4))) & 3;
}

static void dibit_frame(const uint8_t dibits[98], uint8_t frame[33])
{
	// Figure 6.5 places 98 info bits on either side of the 68 center bits.
	for (int i = 0; i < 98; i++) {
		int b = (i < 49 ? 2 * i : 2 * i + 68);
		frame[b / 8] |= dibits[i] << (6 - b % 8);
	}
}

static void info_frame(const uint8_t packed[25], uint8_t frame[33])
{
	for (int i = 0; i < 196; i++) {
		int p = i < 98 ? i : i + 68;
		bit_put(frame, p, bit_at(packed, i));
	}
}

static void frame_info(const uint8_t frame[33], uint8_t packed[25])
{
	for (int i = 0; i < 196; i++) {
		int p = i < 98 ? i : i + 68;
		bit_put(packed, i, bit_at(frame, p));
	}
}

static bool decode_both(const uint8_t dibits[98], uint8_t decoded[18], int *metric)
{
	uint8_t tribits[48], frame[33] = {0}, recoded[98];
	dmrBurst_t burst = {0};
	*metric = fec_trellis_decode(FEC_TRELLIS_3_4, dibits, tribits);
	for (int b = 0; b < 144; b++)
		decoded[b / 8] |= ((tribits[b / 3] >> (2 - b % 3)) & 1) << (7 - b % 8);
	dibit_frame(dibits, frame);
	if (!dmrDataFrameToBurst(DMR_TYPE_RATE_3_4, frame, &burst) || burst.length != 18 ||
	    memcmp(burst.payload, decoded, 18)) {
		printf("copy-disagreement-");
		phex(decoded, 18);
		putchar('-');
		phex(burst.payload, 18);
		return false;
	}
	// A returned metric must describe the actual traceback, not just the final state score.
	fec_trellis_encode(FEC_TRELLIS_3_4, tribits, recoded);
	int distance = 0;
	for (int i = 0; i < 98; i++) {
		unsigned diff = recoded[i] ^ dibits[i];
		distance += (diff >> 1) + (diff & 1);
	}
	return distance == *metric;
}

struct trellis_stats { unsigned total, wrong, detectable_wrong; };

static void record_decode(struct trellis_stats *stats, const uint8_t dibits[98],
			  const uint8_t original[18], const uint8_t decoded[18], int metric)
{
	++stats->total;
	if (!memcmp(original, decoded, 18))
		return;
	if (!stats->wrong) {
		fprintf(stderr, "wrong decode (metric %d): received ", metric);
		for (int i = 0; i < 98; i += 2)
			fprintf(stderr, "%x", 4 * dibits[i] + dibits[i + 1]);
		fprintf(stderr, "0 sent ");
		for (int i = 0; i < 18; i++)
			fprintf(stderr, "%02x", original[i]);
		fprintf(stderr, " decoded ");
		for (int i = 0; i < 18; i++)
			fprintf(stderr, "%02x", decoded[i]);
		fputc('\n', stderr);
	}
	++stats->wrong;
	stats->detectable_wrong += metric > 0;
}

int main(void)
{
	char code[32], in[1024], exp[1024];
	struct trellis_stats stats[4] = {0};
	while (scanf("%31s %1023s %1023s", code, in, exp) == 3) {
		unsigned long m = strtoul(in, NULL, 16);
		printf("%s %s ", code, in);
		if (!strcmp(code, "golay2008"))
			printf("%lx\n", (unsigned long)dmrFecGolay2087Encode((uint8_t)m));
		else if (!strcmp(code, "qr1607"))
			printf("%lx\n", (unsigned long)dmrFecQr1676Encode((uint8_t)m));
		else if (!strcmp(code, "hamming1712"))
			printf("%lx\n", (unsigned long)dmrCachHamming1712Encode((uint32_t)m));
		else if (!strcmp(code, "hamming1309"))
			printf("%lx\n", (unsigned long)dmrFecHamming1393Encode((uint16_t)m));
		else if (!strcmp(code, "hamming1511"))
			printf("%lx\n", (unsigned long)dmrFecHamming15113Encode((uint16_t)m));
		else if (!strcmp(code, "hamming0704"))
			printf("%lx\n", (unsigned long)dmrCachTactEncode((m >> 3) & 1, (m >> 2) & 1, m & 3));
		else if (!strcmp(code, "rs129")) {
			uint8_t d[16], p[3];
			hexbytes(in, d);
			dmr_rs129_parity(d, p);
			phex(p, 3);
			printf("\n");
		} else if (!strcmp(code, "crc8slc"))
			printf("%x\n", dmrShortLcCrc8((uint32_t)m));
		else if (!strcmp(code, "crcccitt")) {
			uint8_t d[64];
			int n = hexbytes(in, d);
			printf("%x\n", dmr_crc_ccitt(d, (uint8_t)n));
		} else if (!strcmp(code, "cs5")) {
			uint8_t d[16];
			hexbytes(in, d);
			printf("%x\n", dmr_emb_lc_checksum(d));
		} else if (!strcmp(code, "emblc")) {
			uint8_t d[16], bits[16];
			hexbytes(in, d);
			dmr_emb_lc_encode_bits(d, bits);
			int i = 0;
			while (i < 15 && bits[i] == 0) i++;	// %x style: no leading zeros
			printf("%x", bits[i]);
			for (i++; i < 16; i++) printf("%02x", bits[i]);
			printf("\n");
		} else if (!strcmp(code, "shortlc")) {
			uint32_t rows[4];
			dmrShortLcEncode((uint32_t)m, rows);
			printf("%x-%x-%x-%x\n", rows[0], rows[1], rows[2], rows[3]);
		} else if (!strcmp(code, "shortlc_dec") || !strcmp(code, "shortlc_bad")) {
			uint8_t packed[DMR_CACH_SLC_BYTES];
			uint32_t rows[4], slc;
			hexbytes(in, packed);
			dmrShortLcUnpack(packed, rows);
			if (dmrShortLcDecode(rows, &slc)) printf("%x\n", slc);
			else printf("reject\n");
		} else if (!strcmp(code, "bptc")) {
			uint8_t d[16], burst[33];
			char rh[2] = {in[0], 0};
			hexbytes(in + 1, d);
			memset(burst, 0, sizeof burst);
			dmrFecBptcEncodeR(d, (uint8_t)strtoul(rh, NULL, 16), burst);
			phex(burst, 33);
			printf("\n");
		} else if (!strcmp(code, "bptc_dec_r")) {
			uint8_t burst[DMR_FEC_BURST_BYTES], payload[DMR_FEC_BPTC_PAYLOAD_BYTES], r;
			hexbytes(in, burst);
			if (dmrFecBptcDecodeR(burst, payload, &r) < 0) printf("reject\n");
			else { printf("%x", r); phex(payload, sizeof payload); putchar('\n'); }
		} else if (!strcmp(code, "dtype"))
			printf("%llx\n", lookup(DTYPES, in));
		else if (!strcmp(code, "lcss"))
			printf("%llx\n", lookup(LCSS, in));
		else if (!strcmp(code, "lcss_seq"))
			printf("%x\n", dmr_emb_lcss((uint8_t)m));
		else if (!strcmp(code, "sync"))
			printf("%s\n", exp);	// checked by grep in run_fec.sh: every pattern must appear in the C
		else if (!strcmp(code, "emb"))
			printf("%x\n", dmrFecEmbEncode((uint8_t)(m >> 3), (m >> 2) & 1, (uint8_t)(m & 3)));
		else if (!strcmp(code, "emb_dec")) {
			uint8_t cc, lcss;
			bool pi;
			int errors = dmrFecEmbDecode((uint16_t)m, &cc, &pi, &lcss);
			if (errors < 0) printf("reject\n");
			else printf("%x\n", errors * 128 + cc * 8 + (pi ? 4 : 0) + lcss);
		} else if (!strcmp(code, "cach_tact_dec")) {
			uint8_t at, tc, lcss;
			int fixed = dmrCachTactDecode((uint8_t)m, &at, &tc, &lcss);
			printf("%x\n", fixed * 16 + at * 8 + tc * 4 + lcss);
		} else if (!strcmp(code, "cach_deil")) {
			uint8_t tact;
			uint32_t payload;
			dmrCachDeinterleave((uint32_t)m, &tact, &payload);
			printf("%x\n", ((uint32_t)tact << 17) | payload);
		} else if (!strcmp(code, "slc_hash"))
			printf("%x\n", dmrShortLcHash((uint32_t)m));
		else if (!strcmp(code, "slottype")) {
			uint8_t burst[33];
			memset(burst, 0, sizeof burst);
			dmrFecSlotTypeEncode((uint8_t)(m >> 4), (uint8_t)(m & 15), burst);
			phex(burst, 33);
			printf("\n");
		} else if (!strcmp(code, "slot_dec")) {
			uint8_t burst[DMR_FEC_BURST_BYTES], cc, dt;
			hexbytes(in, burst);
			if (dmrFecSlotTypeDecode(burst, &cc, &dt)) printf("%x\n", cc * 16 + dt);
			else printf("reject\n");
		} else if (!strcmp(code, "privacy_field")) {
			uint8_t a[2];
			hexbytes(in, a);
			printf("%x\n", dmrFecPrivacyField(a[0], a[1]));
		} else if (!strcmp(code, "rc_field")) {
			uint8_t a[2], field[6];
			hexbytes(in, a);
			dmrFecRcField(a[0], a[1], field);
			phex(field, sizeof field);
			putchar('\n');
		} else if (!strcmp(code, "rc_field_dec")) {
			uint8_t a[7], command;
			hexbytes(in, a);
			if (dmrFecRcFromField(a + 1, a[0], &command) < 0) printf("reject\n");
			else printf("%x\n", command);
		} else if (!strcmp(code, "aes256")) {
			uint8_t a[48], out[16];
			aes256_ctx_t ctx;
			hexbytes(in, a);
			aes256Init(&ctx, a);
			aes256Encrypt(&ctx, a + 32, out);
			phex(out, 16);
			putchar('\n');
		} else if (!strcmp(code, "pi_header")) {
			uint8_t a[9], out[12];
			hexbytes(in, a);
			s.cfg.tx_crypt_alg = a[0];
			s.cfg.tx_crypt_key_id = a[1];
			s.tx_mi = ((uint32_t)a[2] << 24) | ((uint32_t)a[3] << 16) | ((uint32_t)a[4] << 8) | a[5];
			s.tx_target_used.id = ((uint32_t)a[6] << 16) | ((uint32_t)a[7] << 8) | a[8];
			tx_pi_header(out);
			phex(out, 12);
			putchar('\n');
		} else if (!strcmp(code, "pi_burst")) {
			uint8_t a[10], pi[12], burst[33];
			hexbytes(in, a);
			s.cfg.tx_crypt_alg = a[1];
			s.cfg.tx_crypt_key_id = a[2];
			s.tx_mi = ((uint32_t)a[3] << 24) | ((uint32_t)a[4] << 16) | ((uint32_t)a[5] << 8) | a[6];
			s.tx_target_used.id = ((uint32_t)a[7] << 16) | ((uint32_t)a[8] << 8) | a[9];
			tx_pi_header(pi);
			memset(burst, 0, sizeof(burst));
			dmrFecBptcEncode(pi, burst);
			dmrFecSlotTypeEncode(a[0], DMR_TYPE_PI_HEADER, burst);
			uint64_t sync = 0xdff57d75df5dULL;
			for (int i = 0; i < 48; i++) bit_put(burst, 108 + i, (int)((sync >> (47 - i)) & 1u));
			phex(burst, 33);
			putchar('\n');
		} else if (!strcmp(code, "aes_iv")) {
			uint8_t a[8], out[16];
			hexbytes(in, a);
			uint32_t mi = ((uint32_t)a[0] << 24) | ((uint32_t)a[1] << 16) | ((uint32_t)a[2] << 8) | a[3];
			uint32_t sf = ((uint32_t)a[4] << 24) | ((uint32_t)a[5] << 16) | ((uint32_t)a[6] << 8) | a[7];
			dmrAesIv(mi, sf, out);
			phex(out, 16);
			putchar('\n');
		} else if (!strcmp(code, "aes_ks")) {
			uint8_t a[49], out[DMR_AES_BURST_KS_BYTES];
			aes256_ctx_t ctx;
			hexbytes(in, a);
			aes256Init(&ctx, a);
			dmrAesBurstKeystream(&ctx, a + 32, a[48], out);
			phex(out, sizeof(out));
			putchar('\n');
		} else if (!strcmp(code, "aes_voice")) {
			uint8_t a[82], ks[DMR_AES_BURST_KS_BYTES], burst[33];
			aes256_ctx_t ctx;
			hexbytes(in, a);
			aes256Init(&ctx, a);
			dmrAesBurstKeystream(&ctx, a + 32, a[48], ks);
			dmrAesApplyBurst(ks, a + 55, false);
			full_voice(a + 55, a + 49, burst);
			phex(burst, 33);
			putchar('\n');
		} else if (!strcmp(code, "ambe_burst_join")) {
			uint8_t a[27], frames[3][AMBE_FRAME_BYTES], burst[AMBE_BURST_BYTES];
			hexbytes(in, a); memcpy(frames, a, sizeof(frames)); ambeBurstJoin(frames, burst);
			phex(burst, sizeof(burst)); putchar('\n');
		} else if (!strcmp(code, "ambe_burst_split")) {
			uint8_t burst[27], frames[3][AMBE_FRAME_BYTES] = {{0}};
			hexbytes(in, burst); ambeBurstSplit(burst, frames);
			phex(&frames[0][0], sizeof(frames)); putchar('\n');
		} else if (!strcmp(code, "ambe_full_join")) {
			uint8_t a[33], frames[3][AMBE_FRAME_BYTES], burst[AMBE_FULL_BURST_BYTES] = {0};
			hexbytes(in, a); memcpy(frames, a + 6, sizeof(frames));
			for (int i = 0; i < 48; i++) bit_put(burst, 108 + i, bit_at(a, i));
			ambeFullBurstJoin(frames, burst); phex(burst, sizeof(burst)); putchar('\n');
		} else if (!strcmp(code, "ambe_full_split")) {
			uint8_t burst[AMBE_FULL_BURST_BYTES], frames[3][AMBE_FRAME_BYTES] = {{0}};
			hexbytes(in, burst); ambeFullBurstSplit(burst, frames);
			phex(&frames[0][0], sizeof(frames)); putchar('\n');
		} else if (!strcmp(code, "ambe_voice_tx_order") || !strcmp(code, "ambe_voice_rx_order")) {
			uint8_t a[8], out[8] = {0}; int n = hexbytes(in, a);
			int count = !strcmp(code, "ambe_voice_tx_order") ? formalAmbeVoiceTxOrder(a, n, out) :
				formalAmbeVoiceRxOrder(a, n, out);
			phex(out, count); putchar('\n');
		} else if (!strcmp(code, "privacy_anytone")) {
			uint8_t a[30];
			hexbytes(in, a);
			dmrPrivacyApplyBurst(DMR_PRIVACY_ANYTONE_BP, (uint16_t)(a[0] << 8 | a[1]), a + 3, a[2], false);
			phex(a + 3, 27);
			putchar('\n');
		} else if (!strcmp(code, "privacy_moto")) {
			uint8_t a[30];
			hexbytes(in, a);
			dmrPrivacyApplyBurst(DMR_PRIVACY_MOTOROLA_BP, (uint16_t)(a[0] << 8 | a[1]), a + 3, a[2], false);
			phex(a + 3, 27);
			putchar('\n');
		} else if (!strcmp(code, "udpc_encode") || !strcmp(code, "udpc_round")) {
			uint8_t a[16], h[DMR_UDPC_HEADER_MAX];
			hexbytes(in, a);
			uint16_t sourcePort = (uint16_t)(a[3] << 8 | a[4]);
			uint16_t destinationPort = (uint16_t)(a[5] << 8 | a[6]);
			int n = dmrDataCompressUDPHeader((uint16_t)(a[0] << 8 | a[1]), a[2],
									 sourcePort, destinationPort, h);
			if (!strcmp(code, "udpc_round")) {
				dmrDataPacket_t packet = {.sap = DMR_SAP_UDPIP_COMPRESSION, .src = 0x010203,
					.dst = 0x040506, .length = (uint16_t)(n + 1)};
				dmrDataUDP_t udp;
				memcpy(packet.data, h, n);
				packet.data[n] = 0xaa;
				dmrDataResetIpTxStats();
				dmrDataCountIpTx(packet.sap, packet.data, packet.length, DMR_TYPE_RATE_1_2, false);
				dmrDataIpTxStats_t stats;
				dmrDataGetIpTxStats(&stats);
				if (!dmrDataGetUDP(&packet, &udp) || udp.srcPort != sourcePort ||
				    udp.dstPort != destinationPort || udp.length != 1 || udp.payload[0] != 0xaa ||
				    stats.sap3 != 1 || stats.octetsSaved != (uint32_t)(28 - n)) {
					puts("bad-round");
					continue;
				}
			}
			phex(h, n);
			putchar('\n');
		} else if (!strcmp(code, "udpc_path")) {
			uint8_t a[16], l4[9] = {0};
			hexbytes(in, a);
			bool group = a[0] != 0;
			uint32_t src = 0x010203, dst = 0x040506;
			uint32_t srcIp = a[1] ? dmrDataPeripheralAddress(src) : dmrDataIdAddress(false, src);
			uint32_t dstIp = group ? dmrDataIdAddress(true, dst) :
				(a[2] ? dmrDataPeripheralAddress(dst) : dmrDataIdAddress(false, dst));
			memcpy(l4, a + 5, 4);
			l4[5] = sizeof l4;
			l4[8] = 0xaa;
			const uint8_t *pdu;
			uint8_t sap;
			int n = dmrDataEncodeIP(group, dst, src, dstIp, srcIp, DMR_IP_TTL_DEFAULT,
				DMR_IP_PROTO_UDP, l4, sizeof l4, true, (uint16_t)(a[3] << 8 | a[4]), &pdu, &sap);
			if (sap != DMR_SAP_UDPIP_COMPRESSION) {
				puts("not-compressed");
				continue;
			}
			phex(pdu, n);
			putchar('\n');
		} else if (!strcmp(code, "udpc_decode_observe")) {
			uint8_t a[32];
			int n = hexbytes(in, a);
			dmrDataPacket_t packet = {.sap = DMR_SAP_UDPIP_COMPRESSION, .group = a[0] != 0,
				.src = 0x010203, .dst = 0x040506, .length = (uint16_t)(n - 1)};
			dmrDataUDP_t udp;
			memcpy(packet.data, a + 1, n - 1);
			if (!dmrDataGetUDP(&packet, &udp)) {
				puts("00");
				continue;
			}
			printf("01%04x%04x%08x%08x%02x", udp.srcPort, udp.dstPort,
				(unsigned)udp.srcIp, (unsigned)udp.dstIp, (unsigned)udp.length);
			phex(udp.payload, udp.length);
			putchar('\n');
		} else if (!strcmp(code, "lc_pack")) {
			uint8_t d[10], pdu[9];
			hexbytes(in, d);
			dmr_lc_t lc = { .pf = d[0], .flco = d[1] ? DMR_FLCO_UNIT_VOICE : DMR_FLCO_GROUP_VOICE,
				.fid = d[2], .svc = d[3],
				.dst = (uint32_t)d[4] << 16 | (uint32_t)d[5] << 8 | d[6],
				.src = (uint32_t)d[7] << 16 | (uint32_t)d[8] << 8 | d[9] };
			dmr_lc_pack(&lc, pdu);
			phex(pdu, sizeof pdu);
			printf("\n");
		} else if (!strcmp(code, "lc_unpack")) {
			uint8_t pdu[9];
			hexbytes(in, pdu);
			dmr_lc_t lc = {0};
			dmr_lc_unpack(pdu, &lc);
			printf("%02x%02x%02x%02x%06x%06x\n",
				lc.pf, lc.flco, lc.fid, lc.svc, (unsigned)lc.dst, (unsigned)lc.src);
		} else if (!strcmp(code, "lc_is_voice")) {
			uint8_t pdu[DMR_LC_BYTES];
			hexbytes(in, pdu);
			printf("%x\n", dmr_lc_is_voice(pdu));
		} else if (!strcmp(code, "ta_encode")) {
			uint8_t d[DMR_TA_TEXT_MAX + 2], pdus[DMR_TA_LC_MAX][DMR_LC_BYTES] = {{0}};
			int n = hexbytes(in, d);
			d[n] = 0;
			int count = dmr_ta_encode((const char *)(d + 1), d[0], pdus);
			printf("%02x", (unsigned)count);
			for (int i = 0; i < count && i < DMR_TA_LC_MAX; i++)
				phex(pdus[i], DMR_LC_BYTES);
			printf("\n");
		} else if (!strcmp(code, "ta_push") || (!strcmp(code, "ta_push_finding") && getenv("LC_FINDINGS"))) {
			uint8_t d[DMR_TA_LC_MAX * DMR_LC_BYTES];
			int n = hexbytes(in, d);
			dmr_ta_t ta;
			dmr_ta_reset(&ta);
			for (int i = 0; i < n; i += DMR_LC_BYTES) {
				dmr_ta_push(&ta, d + i);
				printf("%02x", ta.complete);
				if (ta.complete) {
					size_t len = strlen(ta.text);
					printf("%02x", (unsigned)len);
					phex((const uint8_t *)ta.text, (int)len);
				}
			}
			printf("\n");
		} else if (!strcmp(code, "gps_encode")) {
			unsigned err, lat, lon;
			if (sscanf(in, "%2x%8x%8x", &err, &lat, &lon) != 3)
				return 2;
			dmr_gps_t g = { .err = (uint8_t)err, .lat = (int32_t)lat, .lon = (int32_t)lon };
			uint8_t pdu[9];
			dmr_gps_encode(&g, pdu);
			phex(pdu, sizeof pdu);
			printf("\n");
		} else if (!strcmp(code, "gps_decode") || (!strcmp(code, "gps_decode_finding") && getenv("LC_FINDINGS"))) {
			uint8_t pdu[9];
			hexbytes(in, pdu);
			dmr_gps_t g;
			if (dmr_gps_decode(pdu, &g))
				printf("01%02x%08x%08x\n", g.err, (unsigned)g.lat, (unsigned)g.lon);
			else
				printf("00\n");
		} else if (!strcmp(code, "cachil"))
			printf("%x\n", dmrCachInterleave((uint8_t)(m >> 17), (uint32_t)(m & 0x1FFFF)));
		else if (!strcmp(code, "bs_idle")) {
			phex(BS_IDLE_INFO, 12);
			putchar('\n');
		} else if (!strcmp(code, "bs_cach")) {
			uint8_t d = (uint8_t)(m >> 17);
			printf("%x\n", dmrCachBuild((d >> 3) & 1u, (d >> 2) & 1u, d & 3u, (uint32_t)m & 0x1FFFFu));
		} else if (!strncmp(code, "bs_raw_", 7)) {
			uint8_t d[64] = {0}, raw[BS_RAW_SLOT_BYTES];
			int n = hexbytes(in, d);
			dmr_tx_burst_t b = {0};
			dmr_cach_t c = { .at = 1, .tc = 1, .lcss = DMR_LCSS_FIRST, .payload = 0x1ABCDu };
			c.bits = dmrCachBuild(c.at, c.tc, c.lcss, c.payload);
			const dmr_cach_t *cp = &c;
			int8_t ts = 1;
			uint8_t cc = 2;
			const uint8_t *emb = NULL;
			if (!strcmp(code, "bs_raw_idle")) {
				b.kind = DMR_BURST_IDLE; cp = NULL; ts = 2; cc = d[0];
			} else if (!strcmp(code, "bs_raw_csbk")) {
				b.kind = DMR_BURST_CSBK; b.host_crc = true; b.len = (uint8_t)n; memcpy(b.payload, d, n);
				cc = 7;
			} else if (!strcmp(code, "bs_raw_term")) {
				b.kind = DMR_BURST_TERMINATOR_LC; b.len = (uint8_t)n; memcpy(b.payload, d, n);
			} else if (!strcmp(code, "bs_raw_voice")) {
				b.kind = DMR_BURST_VOICE; b.voice_index = d[0]; b.len = DMR_VOICE_BYTES;
				memcpy(b.payload, d + 1, DMR_VOICE_BYTES); emb = d + 1 + DMR_VOICE_BYTES; cc = 5;
			} else {
				b.kind = DMR_BURST_RATE_34_DATA; b.host_crc = true; b.len = 3; cp = NULL; ts = 2; cc = 1;
			}
			(void)bsOutboundRawSlot(&b, cp, ts, cc, emb, raw);
			phex(raw, sizeof(raw)); putchar('\n');
		} else if (!strcmp(code, "sfr_framing")) {
			uint8_t d[3]; hexbytes(in, d);
			uint8_t framing = sfrResolveFraming(d[0], d[1]);
			sfrConfig_t cfg = { .framing = framing, .inboundSlot = d[2] };
			uint8_t accepted = 0;
			for (uint8_t s = 0; s < 4; s++) if (sfrInboundSyncAccepted(&cfg, s)) accepted |= (uint8_t)(1u << s);
			sfrChannelSettings_t settings = { .role = d[0], .framing = d[1], .inboundSlot = d[2],
				.hangIndex = d[0] % 4, .outboundCCSet = true, .outboundCC = 7 };
			sfrConfigBuild(&settings, 5, 2, &cfg);
			uint8_t result[] = {framing, sfrOutboundSync(&cfg), accepted, cfg.inboundSlot, cfg.inboundCC, cfg.outboundCC,
				(uint8_t)(cfg.hangMs >> 8), (uint8_t)cfg.hangMs, (uint8_t)(cfg.totMs >> 24),
				(uint8_t)(cfg.totMs >> 16), (uint8_t)(cfg.totMs >> 8), (uint8_t)cfg.totMs};
			phex(result, sizeof(result)); putchar('\n');
		} else if (!strcmp(code, "sfr_sync")) {
			uint8_t s = to_sfr_sync((uint8_t)m);
			phex((uint8_t[]){s, to_family(s)}, 2); putchar('\n');
		} else if (!strncmp(code, "sfr_raw_", 8)) {
			uint8_t frame[SFR_RAW_LENGTH], info[12] = {0}, ambe[SFR_VOICE_LENGTH], dt = 0xFF, sync = 0xFF;
			hexbytes(in, frame);
			uint8_t cc = (!strcmp(code, "sfr_raw_data") || !strcmp(code, "sfr_raw_none")) ? 1 : 5;
			uint8_t kind = sfrRawClassify(frame, cc, &dt, info, &sync);
			printf("%02x%02x%02x", kind, dt, sync);
			if (kind == SFR_RAW_DATA) phex(info, sizeof(info));
			else if (kind != SFR_RAW_NONE) { sfrRawAmbe(frame, ambe); phex(ambe, sizeof(ambe)); }
			putchar('\n');
		} else if (!strcmp(code, "sfr_crc") || !strcmp(code, "sfr_crc_bad")) {
			uint8_t d[13]; hexbytes(in, d); printf("%d\n", sfrDataBurstCrcOk(d[0], d + 1));
		} else if (!strcmp(code, "sfr_lc_guess")) {
			uint8_t d[23]; hexbytes(in, d);
			printf("%x\n", sfrLcBurstGuess(d[0], d + 2, d + 14, d[1] != 0));
		} else if (!strcmp(code, "crc32")) {
			uint8_t d[64];
			int n = hexbytes(in, d);
			printf("%lx\n", (unsigned long)dmrDataCRC32(d, n));
		} else if (!strncmp(code, "crc32_", 6)) {
			const uint8_t rates[] = {DMR_TYPE_RATE_1_2, DMR_TYPE_RATE_3_4, DMR_TYPE_RATE_1};
			uint8_t d[64];
			int n = hexbytes(in, d), count;
			dmrBurst_t bursts[5];
			uint8_t rate = DMR_TYPE_RATE_1_2;
			if (!strcmp(code, "crc32_response")) {
				count = dmrDataBuildResponse(DMR_SAP_IP, 1, 2, DMR_RESPONSE_SACK(0), d, bursts);
			} else if (!strcmp(code, "crc32_text")) {
				d[n] = 0;
				count = dmrDataBuildEtsiText(false, 1, 2, (const char *)d, false, 0, bursts, 5);
			} else {
				rate = rates[d[0]];
				if (!strcmp(code, "crc32_confirmed"))
					count = dmrDataBuildConfirmed(DMR_SAP_IP, 1, 2, d + 1, n - 1, rate, 0, true, 0, 0, bursts, 5);
				else
					count = dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, DMR_SAP_IP, false, 1, 2,
								   d + 1, n - 1, rate, 0, bursts, 5);
			}
			if (count < 2 || count > 5 || bursts[count - 1].dataType != rate ||
			    bursts[count - 1].length > sizeof bursts[0].payload) {
				puts("bad-packet");
			} else {
				phex(bursts[count - 1].payload, bursts[count - 1].length);
				putchar('\n');
			}
		} else if (!strcmp(code, "crc9") || !strcmp(code, "crc9_masked")) {
			uint8_t d[64];
			int n = hexbytes(in, d) - 1;
			uint16_t crc = dmrDataCRC9(d + 1, n, d[0]);
			if (!strcmp(code, "crc9_masked"))
				crc ^= (n == 10) ? DMR_CRC9_MASK_RATE_12 :
					(n == 16) ? DMR_CRC9_MASK_RATE_34 : DMR_CRC9_MASK_RATE_1;
			printf("%x\n", crc);
		} else if (!strcmp(code, "rc_info"))
			printf("%x\n", dmrFecRcInfo((uint8_t)m));
		else if (!strcmp(code, "rc_info_decode"))
			printf("%d\n", dmrFecRcInfoDecode((uint16_t)m));
		else if (!strcmp(code, "rc_bptc_enc"))
			printf("%x\n", dmrFecRcEncode((uint8_t)m));
		else if (!strcmp(code, "rc_bptc_dec")) {
			uint8_t command;
			int errors = dmrFecRcDecode((uint32_t)m, &command);
			if (errors < 0)
				puts("rejected");
			else
				printf("%x\n", 16 * errors + command);
		}
	else if (!strcmp(code, "data12_frame") || !strcmp(code, "data1_frame")) {
		dmrBurst_t burst = {0};
		uint8_t frame[33] = {0}, packed[25] = {0};
		burst.dataType = !strcmp(code, "data12_frame") ? DMR_TYPE_RATE_1_2 : DMR_TYPE_RATE_1;
		burst.length = !strcmp(code, "data12_frame") ? 12 : 24;
		hexbytes(in, burst.payload);
		if (!dmrDataBurstToFrame(&burst, 0, frame)) {
			puts("rejected");
			continue;
		}
		frame_info(frame, packed);
		phex(packed, sizeof packed);
		putchar('\n');
	} else if (!strcmp(code, "data12_decode") || !strcmp(code, "data1_decode")) {
		dmrBurst_t burst = {0};
		uint8_t packed[25] = {0}, frame[33] = {0};
		hexbytes(in, packed);
		info_frame(packed, frame);
		uint8_t data_type = !strcmp(code, "data12_decode") ? DMR_TYPE_RATE_1_2 : DMR_TYPE_RATE_1;
		if (!dmrDataFrameToBurst(data_type, frame, &burst)) {
			puts("rejected");
			continue;
		}
		phex(burst.payload, burst.length);
		putchar('\n');
	} else if (!strcmp(code, "trellis34_enc") || !strcmp(code, "trellis34_frame")) {
		dmrBurst_t burst = {.dataType = DMR_TYPE_RATE_3_4, .length = 18};
		uint8_t packed[25] = {0};
		hexbytes(in, burst.payload);
		if (!strcmp(code, "trellis34_enc")) {
			uint8_t tribits[48] = {0}, dibits[98];
			for (int b = 0; b < 144; b++)
				tribits[b / 3] |= ((burst.payload[b / 8] >> (7 - b % 8)) & 1) << (2 - b % 3);
			fec_trellis_encode(FEC_TRELLIS_3_4, tribits, dibits);
			for (int i = 0; i < 98; i++) packed[i / 4] |= dibits[i] << (6 - 2 * (i % 4));
		} else {
			uint8_t frame[33] = {0};
			if (!dmrDataBurstToFrame(&burst, 0, frame)) {
				puts("rejected");
				continue;
			}
			// Figure 6.5 places 98 info bits on either side of the 68 center bits.
			for (int b = 0; b < 196; b++) {
				int p = b < 98 ? b : b + 68;
				packed[b / 8] |= ((frame[p / 8] >> (7 - p % 8)) & 1) << (7 - b % 8);
			}
		}
		phex(packed, sizeof packed);
		putchar('\n');
	} else if (!strcmp(code, "trellis34_packet_rx")) {
		uint8_t packed[25], dibits[98], frame[33] = {0}, data[14] = {0};
		dmrBurst_t bursts[2];
		hexbytes(in, packed);
		unpack_dibits(packed, dibits);
		dibit_frame(dibits, frame);
		dmrDataRxReset();
		if (dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, DMR_SAP_IP, false, 1, 2, data, sizeof data,
				       DMR_TYPE_RATE_3_4, 0, bursts, 2) != 2 ||
		    dmrDataRxBurst(bursts) != DMR_DATA_RX_NONE ||
		    !dmrDataFrameToBurst(DMR_TYPE_RATE_3_4, frame, &bursts[1])) {
			puts("bad-packet");
			continue;
		}
		dmrDataRxResult_t result = dmrDataRxBurst(&bursts[1]);
		puts(result == DMR_DATA_RX_PACKET ? "1" : result == DMR_DATA_RX_ERROR ? "0" : "unexpected-result");
	} else if (!strcmp(code, "trellis34_dec") || !strcmp(code, "trellis34_single") ||
		   !strcmp(code, "trellis34_err2") || !strcmp(code, "trellis34_err3")) {
		bool clean = !strcmp(code, "trellis34_dec");
		bool single = !strcmp(code, "trellis34_single");
		uint8_t packed[43], original[18], dibits[98];
		hexbytes(in, packed);
		unpack_dibits(packed, dibits);
		if (clean || single)
			hexbytes(exp, original);
		else
			memcpy(original, packed + 25, sizeof original);
		for (int i = 0; i < (single ? 294 : 1); i++) {
			int pos = i / 3, mask = single ? 1 + i % 3 : 0, metric;
			uint8_t decoded[18] = {0};
			dibits[pos] ^= mask;
			if (!decode_both(dibits, decoded, &metric) ||
			    (clean && (metric || memcmp(decoded, original, sizeof original))) ||
			    (single && (metric < 1 || metric > (mask == 3 ? 2 : 1) ||
				       (mask != 3 && memcmp(decoded, original, sizeof original))))) {
				printf("-dibit-%d-xor-%d-metric-%d-", pos, mask, metric);
				break;
			}
			if (!clean) {
				int kind = single ? (mask == 3) : (!strcmp(code, "trellis34_err2") ? 2 : 3);
				record_decode(&stats[kind], dibits, original, decoded, metric);
			}
			dibits[pos] ^= mask;
			if (!(clean || single))
				printf("%x", metric);
		}
		puts((clean || single) ? exp : "");
	} else if (!strcmp(code, "pdata_counts")) {
		uint8_t a[4], data[596] = {0};
		hexbytes(in, a);
		int length = (a[0] << 8) | a[1];
		dmrBurst_t bursts[DMR_DATA_MAX_BURSTS] = {0};
		dmrDataPrivacy_t p = {.mode = DMR_DATA_PRIVACY_ENCRYPT, .alg = 1, .crypt = data_crypt};
		dmrDataSetPrivacy(a[3] ? &p : NULL);
		int count = dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, DMR_SAP_IP, false, 0x010203, 0x040506,
			data, length, a[2], 2, bursts, DMR_DATA_MAX_BURSTS);
		const uint8_t *h = bursts[2].payload;
		uint8_t fields[] = {(uint8_t)dmrDataBlockLength(a[2]), (uint8_t)dmrDataPacketBursts(length, a[2]),
			(uint8_t)dmrDataConfirmedBlockData(a[2]), (uint8_t)dmrDataConfirmedBlocks(length, a[2]),
			(uint8_t)count, bursts[0].payload[3], bursts[1].payload[3], (uint8_t)(h[8] & 0x7f),
			(uint8_t)(((h[0] & 0x10) ? 0x10 : 0) | (h[1] & 0x0f))};
		dmrDataSetPrivacy(NULL);
		phex(fields, sizeof fields); putchar('\n');
	} else if (!strcmp(code, "pdata_full_udp")) {
		uint8_t a[3], payload[] = {0xaa, 0xbb, 0xcc};
		hexbytes(in, a);
		bool group = a[0] != 0;
		formalPdataSetIpId((uint16_t)(a[1] << 8 | a[2]));
		dmrBurst_t bursts[DMR_DATA_MAX_BURSTS] = {0};
		dmrDataSetPrivacy(NULL);
		dmrDataSetUdpCompression(DMR_UDPC_OFF);
		int count = dmrDataBuildUDP(group, 0x010203, 0x040506, 50000, 161, payload, sizeof payload,
			DMR_TYPE_RATE_1_2, 0, bursts, DMR_DATA_MAX_BURSTS);
		dmrDataRxReset();
		dmrDataRxResult_t result = DMR_DATA_RX_NONE;
		for (int i = 0; i < count; i++) result = dmrDataRxBurst(&bursts[i]);
		dmrDataIP_t ip = {0}; dmrDataUDP_t udp = {0};
		bool ipOk = result == DMR_DATA_RX_PACKET && dmrDataGetIP(&dmrDataRxPacket, &ip);
		bool udpOk = result == DMR_DATA_RX_PACKET && dmrDataGetUDP(&dmrDataRxPacket, &udp);
		phex(dmrDataRxPacket.data, dmrDataRxPacket.length);
		printf("%02x%02x%02x%02x%02x%02x%02x%04x%04x%08x%08x", ipOk, udpOk,
			dmrDataIpIsId(udp.dstIp, group, 0x010203), ip.protocol, ip.ttl, ip.length, udp.length,
			udp.srcPort, udp.dstPort, udp.srcIp, udp.dstIp);
		phex(udp.payload, udp.length); putchar('\n');
	} else if (!strcmp(code, "pdata_full_ip")) {
		uint8_t a[2];
		hexbytes(in, a);
		formalPdataSetIpId((uint16_t)(a[0] << 8 | a[1]));
		uint8_t payload[] = {8, 0, 0, 0};
		dmrBurst_t bursts[DMR_DATA_MAX_BURSTS] = {0};
		dmrDataSetPrivacy(NULL);
		int count = dmrDataBuildIP(false, 0x010203, 0x040506, 1, payload, sizeof payload,
			DMR_TYPE_RATE_1_2, 0, bursts, DMR_DATA_MAX_BURSTS);
		dmrDataRxReset();
		dmrDataRxResult_t result = DMR_DATA_RX_NONE;
		for (int i = 0; i < count; i++) result = dmrDataRxBurst(&bursts[i]);
		dmrDataIP_t ip = {0}; dmrDataUDP_t udp = {0};
		bool ipOk = result == DMR_DATA_RX_PACKET && dmrDataGetIP(&dmrDataRxPacket, &ip);
		bool udpOk = result == DMR_DATA_RX_PACKET && dmrDataGetUDP(&dmrDataRxPacket, &udp);
		phex(dmrDataRxPacket.data, dmrDataRxPacket.length);
		printf("%02x%02x%02x%02x%02x%08x%08x", ipOk, udpOk, ip.protocol, ip.ttl, ip.length, ip.srcIp, ip.dstIp);
		phex(ip.payload, ip.length); putchar('\n');
	} else if (!strcmp(code, "pdata_compress_policy")) {
		dmrDataSetUdpCompression(DMR_UDPC_AUTO);
		printf("%02x%02x", dmrDataUdpCompress(4001, 5000), dmrDataUdpCompress(5000, 5001));
		dmrDataSetUdpCompression(DMR_UDPC_ALL);
		printf("%02x", dmrDataUdpCompress(4001, 5000));
		dmrDataSetUdpCompression(DMR_UDPC_OFF);
		printf("%02x\n", dmrDataUdpCompress(5000, 5001));
	} else if (!strcmp(code, "pdata_service_for_us")) {
		uint8_t a[14];
		hexbytes(in, a);
		uint32_t own = (uint32_t)a[0] << 16 | (uint32_t)a[1] << 8 | a[2];
		uint32_t tg = (uint32_t)a[3] << 16 | (uint32_t)a[4] << 8 | a[5];
		uint32_t src = (uint32_t)a[6] << 16 | (uint32_t)a[7] << 8 | a[8];
		uint32_t dst = (uint32_t)a[9] << 16 | (uint32_t)a[10] << 8 | a[11];
		printf("%02x\n", formalPdataForUs(own, tg, src, dst, a[12] != 0, a[13] != 0));
	} else if (!strcmp(code, "pdata_service_short")) {
		uint8_t a[DMR_DATA_MAX_PACKET]; dmrBurst_t bursts[DMR_DATA_MAX_BURSTS] = {0};
		int n = hexbytes(in, a);
		uint32_t dst = (uint32_t)a[1] << 16 | (uint32_t)a[2] << 8 | a[3];
		uint32_t src = (uint32_t)a[4] << 16 | (uint32_t)a[5] << 8 | a[6];
		int result = formalPdataServiceShort(a[0] != 0, dst, src, a + 7, n - 7, bursts);
		printf("%02x%02x", (result >> 8) & 0xFF, result & 0xFF);
		pbursts(bursts, result & 0xFF); putchar('\n');
	} else if (!strcmp(code, "pdata_service_bursts")) {
		dmrBurst_t inBursts[2] = {{.dataType = DMR_TYPE_DATA_HEADER, .length = 2, .payload = {0x12, 0x34}},
			{.dataType = DMR_TYPE_RATE_1_2, .length = 3, .payload = {0x56, 0x78, 0x9a}}};
		dmrBurst_t outBursts[2] = {0};
		int result = formalPdataServiceBursts(inBursts, 2, outBursts);
		printf("%02x%02x", (result >> 8) & 0xFF, result & 0xFF);
		pbursts(outBursts, result & 0xFF); putchar('\n');
	} else if (!strcmp(code, "pdata_service_reply")) {
		uint8_t a[15], response = 0; uint32_t replyDst = 0;
		hexbytes(in, a);
		uint32_t own = (uint32_t)a[0] << 16 | (uint32_t)a[1] << 8 | a[2];
		uint32_t tg = (uint32_t)a[3] << 16 | (uint32_t)a[4] << 8 | a[5];
		uint32_t src = (uint32_t)a[6] << 16 | (uint32_t)a[7] << 8 | a[8];
		uint32_t dst = (uint32_t)a[9] << 16 | (uint32_t)a[10] << 8 | a[11];
		int queued = formalPdataReply(own, tg, src, dst, a[12] != 0, a[13] != 0,
			(dmrDataRxResult_t)a[14], &response, &replyDst);
		printf("%02x%02x%06x\n", queued, response, (unsigned)replyDst);
	} else if (!strcmp(code, "pdata_service_queue_reply")) {
		printf("%02x\n", formalPdataQueueReply());
	} else if (!strcmp(code, "pdata_service_udp")) {
		uint8_t a[DMR_DATA_UDP_MAX + 15]; dmrDataPacket_t packet = {0}; dmrDataUDP_t udp = {0};
		int n = hexbytes(in, a);
		if (a[1] != DMR_DATA_SMS_PREAMBLES)
		{
			fprintf(stderr, "pdata_service_udp preambles: vector %u, C %u\n", a[1], DMR_DATA_SMS_PREAMBLES);
			return 2;
		}
		// dmrData.c keeps this counter across calls; reset it from the vector so line order cannot change later rows.
		formalPdataSetIpId((uint16_t)(a[2] << 8 | a[3]));
		uint32_t dst = (uint32_t)a[4] << 16 | (uint32_t)a[5] << 8 | a[6];
		uint32_t src = (uint32_t)a[7] << 16 | (uint32_t)a[8] << 8 | a[9];
		uint16_t srcPort = (uint16_t)(a[10] << 8 | a[11]);
		uint16_t dstPort = (uint16_t)(a[12] << 8 | a[13]);
		int count = formalPdataServiceUdp(a[0] != 0, dst, src, srcPort, dstPort, a + 14, n - 14, &packet, &udp);
		printf("%02x%02x%02x%02x%06x%06x%02x%04x%04x%02x", count, packet.dpf, packet.sap, packet.group,
			(unsigned)packet.dst, (unsigned)packet.src, packet.dataType, udp.srcPort, udp.dstPort, udp.length);
		phex(udp.payload, udp.length); putchar('\n');
	} else if (!strcmp(code, "pdata_service_udp_states")) {
		uint8_t states[5]; formalPdataUdpStates(states); phex(states, 5); putchar('\n');
	} else if (!strcmp(code, "pdata_service_ip_chain")) {
		uint8_t observed[8] = {0}; formalPdataServiceIpChain(observed); phex(observed, sizeof(observed)); putchar('\n');
	} else if (!strcmp(code, "pdata_service_ip_chain_policy")) {
		uint8_t a[4]; hexbytes(in, a);
		printf("%02x\n", formalPdataServiceIpChainPolicy(a[0] != 0, a + 1));
	} else if (!strcmp(code, "pdata_service_emergency_tx")) {
		uint8_t a[9]; hexbytes(in, a);
		uint32_t own = (uint32_t)a[0] << 16 | (uint32_t)a[1] << 8 | a[2];
		uint32_t dst = (uint32_t)a[3] << 16 | (uint32_t)a[4] << 8 | a[5];
		printf("%04x\n", formalPdataEmergencyTx(own, dst, a[6] != 0, a[7], a[8]));
	} else if (!strcmp(code, "pdata_service_emergency_rx")) {
		uint8_t a[17]; uint32_t eventSource = 0; hexbytes(in, a);
		uint32_t own = (uint32_t)a[0] << 16 | (uint32_t)a[1] << 8 | a[2];
		uint32_t tg = (uint32_t)a[3] << 16 | (uint32_t)a[4] << 8 | a[5];
		uint32_t target = (uint32_t)a[6] << 16 | (uint32_t)a[7] << 8 | a[8];
		uint32_t src = (uint32_t)a[9] << 16 | (uint32_t)a[10] << 8 | a[11];
		int result = formalPdataEmergencyRx(own, tg, target, src, a[12] != 0, a[13] != 0, a[14], &eventSource);
		printf("%02x%06x\n", result, (unsigned)eventSource);
	} else if (!strcmp(code, "pdata_terminator")) {
		uint8_t a[2]; dmrBurst_t burst = {0};
		hexbytes(in, a);
		formalPdataTerminator(0x010203, 0x040506, a[0] != 0, a[1], &burst);
		phex(burst.payload, burst.length); putchar('\n');
	} else if (!strcmp(code, "pdata_privacy_round")) {
		uint8_t a[1], payload = 0xaa;
		hexbytes(in, a);
		dmrBurst_t bursts[4] = {0};
		dmrDataPrivacy_t p = {.mode = DMR_DATA_PRIVACY_ENCRYPT, .alg = a[0], .crypt = data_crypt};
		dmrDataSetPrivacy(&p);
		int count = dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, DMR_SAP_IP, false, 0x010203, 0x040506,
			&payload, 1, DMR_TYPE_RATE_1_2, 0, bursts, 4);
		bool encrypted = dmrDataPrivacyEncrypted(bursts, count);
		bool allowed = dmrDataPrivacyAllows(bursts, count);
		dmrDataRxReset();
		dmrDataRxResult_t result = DMR_DATA_RX_NONE;
		for (int i = 0; i < count; i++) result = dmrDataRxBurst(&bursts[i]);
		uint8_t fields[] = {(uint8_t)count, (uint8_t)dmrDataPrivacyBursts(), encrypted, allowed, result,
			(uint8_t)dmrDataRxPacket.length, dmrDataRxPacket.sap, dmrDataRxPacket.privacy.present,
			dmrDataRxPacket.privacy.encrypted, dmrDataRxPacket.privacy.alg, dmrDataRxPacket.privacy.keyId,
			(uint8_t)(dmrDataRxPacket.privacy.mi >> 24), (uint8_t)(dmrDataRxPacket.privacy.mi >> 16),
			(uint8_t)(dmrDataRxPacket.privacy.mi >> 8), (uint8_t)dmrDataRxPacket.privacy.mi,
			dmrDataRxPacket.decrypted, dmrDataRxPacket.data[0]};
		dmrDataSetPrivacy(NULL);
		phex(fields, sizeof fields); putchar('\n');
	} else if (!strcmp(code, "pdata_privacy_block")) {
		uint8_t payload = 0xaa; dmrBurst_t bursts[3] = {0};
		dmrDataPrivacy_t p = {.mode = DMR_DATA_PRIVACY_BLOCK};
		dmrDataSetPrivacy(&p);
		int count = dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, DMR_SAP_IP, false, 1, 2, &payload, 1,
			DMR_TYPE_RATE_1_2, 0, bursts, 3);
		printf("%02x\n", dmrDataPrivacyAllows(bursts, count));
		dmrDataSetPrivacy(NULL);
	} else if (!strcmp(code, "pdata_mixed_observe")) {
		uint8_t source[32] = {0}; dmrBurst_t bursts[3] = {0};
		dmrDataSetPrivacy(NULL);
		dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, DMR_SAP_IP, false, 1, 2, source, sizeof source,
			DMR_TYPE_RATE_3_4, 0, bursts, 3);
		uint8_t data[26];
		for (int i = 0; i < 26; i++) data[i] = (uint8_t)(i + 1);
		bursts[1].dataType = DMR_TYPE_RATE_1_2; bursts[1].length = 12;
		memcpy(bursts[1].payload, data, 12);
		memcpy(bursts[2].payload, data + 12, 14);
		uint32_t crc = dmrDataCRC32(data, sizeof data);
		bursts[2].payload[14] = (uint8_t)crc; bursts[2].payload[15] = (uint8_t)(crc >> 8);
		bursts[2].payload[16] = (uint8_t)(crc >> 16); bursts[2].payload[17] = (uint8_t)(crc >> 24);
		dmrDataRxReset();
		dmrDataRxBurst(&bursts[0]); dmrDataRxBurst(&bursts[1]);
		dmrDataRxResult_t result = dmrDataRxBurst(&bursts[2]);
		printf("%02x%02x%02x\n", result, dmrDataRxPacket.length, dmrDataRxPacket.dataType);
	} else if (!strncmp(code, "datah_", 6)) {
		uint8_t a[64] = {0}, payload = 0xaa;
		int n = hexbytes(in, a);
		dmrBurst_t bursts[4] = {0};
		if (!strcmp(code, "datah_u_build")) {
			dmrDataSetPrivacy(NULL);
			dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, a[0], a[1] != 0, 0x010203, 0x040506,
				&payload, 1, a[2], 0, bursts, 4);
			phex(bursts[0].payload, 12); putchar('\n');
		} else if (!strcmp(code, "datah_c_build")) {
			dmrDataSetPrivacy(NULL);
			dmrDataBuildConfirmed(a[0], 0x010203, 0x040506, &payload, 1, a[1], a[2], a[3] != 0,
				~0ULL, 0, bursts, 4);
			phex(bursts[0].payload, 12); putchar('\n');
		} else if (!strcmp(code, "datah_r_build")) {
			uint8_t flags[8];
			memset(flags, 0xff, sizeof flags);
			dmrDataBuildResponse(a[0], 0x010203, 0x040506,
				(uint8_t)(64 * a[1] + 8 * a[2] + a[3]), a[4] ? flags : NULL, bursts);
			phex(bursts[0].payload, 12); putchar('\n');
		} else if (!strcmp(code, "datah_p_build")) {
			dmrDataPrivacy_t privacy = {.mode = DMR_DATA_PRIVACY_ENCRYPT, .alg = a[1], .crypt = data_crypt};
			dmrDataSetPrivacy(&privacy);
			dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, a[0], false, 0x010203, 0x040506,
				&payload, 1, DMR_TYPE_RATE_1_2, 0, bursts, 4);
			dmrDataSetPrivacy(NULL);
			phex(bursts[1].payload, 12); putchar('\n');
		} else if (!strcmp(code, "datah_dd_build")) {
			dmrDataBuildEtsiText(a[0] != 0, 0x010203, 0x040506, "A", a[1] != 0, 0, bursts, 4);
			phex(bursts[0].payload, 12); putchar('\n');
		} else if (!strcmp(code, "datah_udt_build")) {
			dmrDataLocation_t location = {0};
			dmrDataBuildUDTLocation(m != 0, 0x010203, 0x040506, &location, 0, bursts, 4);
			phex(bursts[0].payload, 12); putchar('\n');
		} else if (!strcmp(code, "datah_u_assemble") || !strcmp(code, "datah_c_assemble")) {
			dmrDataSetPrivacy(NULL);
			int count = !strcmp(code, "datah_u_assemble") ?
				dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, DMR_SAP_IP, false, 0x010203, 0x040506,
					&payload, 1, (uint8_t)m, 0, bursts, 4) :
				dmrDataBuildConfirmed(DMR_SAP_IP, 0x010203, 0x040506, &payload, 1, (uint8_t)m,
					0, true, ~0ULL, 0, bursts, 4);
			dmrDataRxReset();
			dmrDataRxResult_t r = DMR_DATA_RX_NONE;
			for (int i = 0; i < count; i++) r = dmrDataRxBurst(&bursts[i]);
			printf("%02x%02x%02x%02x\n", r, dmrDataRxPacket.length,
			       dmrDataRxPacket.dataType, dmrDataRxPacket.data[0]);
		} else if (!strcmp(code, "datah_parse")) {
			dmrDataRxReset();
			if ((a[0] & 15) == DMR_DPF_PROPRIETARY) {
				uint8_t first[12] = {DMR_DPF_UNCONFIRMED, DMR_SAP_PROPRIETARY << 4,
					0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x81, 0};
				dmrBurst_t h = {.dataType = DMR_TYPE_DATA_HEADER, .length = 12};
				uint16_t crc = dmr_crc_ccitt(first, 10) ^ 0xcccc;
				first[10] = (uint8_t)(crc >> 8); first[11] = (uint8_t)crc;
				memcpy(h.payload, first, 12); dmrDataRxBurst(&h);
				memcpy(h.payload, a, 12);
				dmrDataRxResult_t r = dmrDataRxBurst(&h);
				uint8_t fields[] = {r, dmrDataRxPacket.privacy.present, dmrDataRxPacket.privacy.encrypted,
					a[0] >> 4, dmrDataRxPacket.privacy.alg, dmrDataRxPacket.privacy.keyId,
					(uint8_t)(dmrDataRxPacket.privacy.mi >> 24), (uint8_t)(dmrDataRxPacket.privacy.mi >> 16),
					(uint8_t)(dmrDataRxPacket.privacy.mi >> 8), (uint8_t)dmrDataRxPacket.privacy.mi};
				phex(fields, sizeof fields); putchar('\n');
			} else {
				dmrBurst_t h = {.dataType = DMR_TYPE_DATA_HEADER, .length = 12};
				memcpy(h.payload, a, 12);
				data_header_observation(dmrDataRxBurst(&h));
			}
		} else if (!strcmp(code, "datah_bad_dpf")) {
			dmrDataRxReset();
			dmrBurst_t h = {.dataType = DMR_TYPE_DATA_HEADER, .length = 12};
			memcpy(h.payload, a, 12);
			printf("%02x\n", dmrDataRxBurst(&h));
		} else if (!strcmp(code, "datah_bad_bf") || !strcmp(code, "datah_bad_pad")) {
			dmrDataRxReset();
			dmrBurst_t h = {.dataType = DMR_TYPE_DATA_HEADER, .length = 12};
			dmrBurst_t block = {.dataType = DMR_TYPE_RATE_1_2, .length = 12};
			memcpy(h.payload, a, 12);
			dmrDataRxResult_t rh = dmrDataRxBurst(&h), rb = dmrDataRxBurst(&block);
			printf("%02x%02x\n", rh, rb);
		} else if (!strcmp(code, "datah_bad_response_rate34")) {
			dmrDataRxReset();
			dmrBurst_t h = {.dataType = DMR_TYPE_DATA_HEADER, .length = 12};
			dmrBurst_t block = {.dataType = DMR_TYPE_RATE_3_4, .length = 18};
			memcpy(h.payload, a, 12); memcpy(block.payload, a + 12, 18);
			dmrDataRxResult_t rh = dmrDataRxBurst(&h), rb = dmrDataRxBurst(&block);
			printf("%02x%02x%02x\n", rh, rb, dmrDataRxPacket.length);
		} else {
			puts("unsupported");
		}
	} else if (!strncmp(code, "csbk_", 5)) {
		uint32_t a[4] = {0};
		uint8_t pdu[10] = {0};
		dmrBurst_t burst = {0};
		hexwords(in, a, 4);
		if (!strcmp(code, "csbk_radio") || !strcmp(code, "csbk_radio_answer")) {
			dmrDataBuildRadioCheck(a[1], a[2], a[0] != 0, pdu);
			if (!strcmp(code, "csbk_radio"))
				dmrDataBuildCSBK(pdu, &burst);
			else if (!dmrDataBuildCSBKAnswer(pdu, a[1], &burst))
				puts("rejected");
		} else if (!strcmp(code, "csbk_call_alert")) {
			pdu[0] = 0x80 | DMR_CSBKO_CALL_ALERT;
			pdu[1] = DMR_FID_ETSI;
			pdu[4] = (uint8_t)(a[0] >> 16); pdu[5] = (uint8_t)(a[0] >> 8); pdu[6] = (uint8_t)a[0];
			pdu[7] = (uint8_t)(a[1] >> 16); pdu[8] = (uint8_t)(a[1] >> 8); pdu[9] = (uint8_t)a[1];
			if (!dmrDataBuildCSBKAnswer(pdu, a[0], &burst))
				puts("rejected");
		} else if (!strcmp(code, "csbk_emergency")) {
			dmrDataBuildEmergencyAlarm(a[2], a[3], a[0] != 0, (uint8_t)a[1], pdu);
			dmrDataBuildCSBK(pdu, &burst);
		} else if (!strcmp(code, "csbk_bs_activation")) {
			dmr_csbk_bs_activation(a[0], burst.payload);
			burst.length = 12;
		} else {
			puts("unsupported");
			continue;
		}
		if (burst.length) {
			phex(burst.payload, burst.length);
			putchar('\n');
		}
	} else if (!strncmp(code, "t3_", 3)) {
		if (strstr(code, "_finding") && !getenv("T3_FINDINGS")) {
			puts("unsupported");
			continue;
		}
		uint32_t a[13] = {0};
		uint8_t pdu[12] = {0};
		if (strstr(code, "_build") || strstr(code, "_round") || !strcmp(code, "t3_cdef_hz")) {
			for (size_t i = 0; i < strlen(in) / 8 && i < sizeof a / sizeof *a; i++) {
				char word[9] = {0};
				memcpy(word, in + 8 * i, 8);
				a[i] = (uint32_t)strtoul(word, NULL, 16);
			}
		}
#define T3_WORDS(...) do { \
		const uint32_t words[] = {__VA_ARGS__}; \
		for (size_t i = 0; i < sizeof words / sizeof *words; i++) \
			printf("%08x", (unsigned)words[i]); \
		putchar('\n'); \
	} while (0)
		if (!strcmp(code, "t3_rest_sep_build")) {
			printf("%x\n", (unsigned)t3_sep_hz((uint8_t)a[0]));
		} else if (!strcmp(code, "t3_rest_fixed_build")) {
			t3_fixed_plan_t f = {.base_hz = a[0], .first = (uint16_t)a[1], .sep = (uint8_t)a[2],
				.tx_low = a[3] != 0, .split_hz = a[4]};
			t3_chan_t c = {0};
			bool ok = t3_fixed_lookup(&f, (uint16_t)a[5], &c);
			T3_WORDS(ok, c.lcn, c.cc, c.rx_hz, c.tx_hz);
		} else if (!strcmp(code, "t3_rest_syscode_build")) {
			t3_syscode_t s;
			t3_syscode_split((uint16_t)a[0], &s);
			T3_WORDS(s.model, s.net, s.site, s.par, t3_syscode_join(&s),
				t3_sys_area((uint16_t)a[0], (uint8_t)a[1]), t3_response_check((uint16_t)a[0]));
		} else if (!strcmp(code, "t3_rest_access_build")) {
			T3_WORDS(t3_mask_match((uint8_t)a[0], a[1], a[2]),
				t3_nwait_frames((uint8_t)a[0]), t3_backoff_frames((uint8_t)a[0]));
		} else if (!strcmp(code, "t3_rest_authorize_build")) {
			uint16_t sites[2] = {(uint16_t)a[4], (uint16_t)a[5]};
			t3_auth_t auth = {.model = (uint8_t)a[1], .net = (uint16_t)a[2], .category = (uint8_t)a[3],
				.sites = sites, .nsites = (uint8_t)a[6]};
			printf("%x\n", t3_authorize(&auth, (uint16_t)a[0]));
		} else if (!strcmp(code, "t3_rest_auth_build")) {
			uint8_t bytes[22];
			hexbytes(in, bytes);
			uint32_t challenge = (uint32_t)bytes[16] << 16 | (uint32_t)bytes[17] << 8 | bytes[18];
			uint32_t psn = (uint32_t)bytes[19] << 16 | (uint32_t)bytes[20] << 8 | bytes[21];
			printf("%x\n", (unsigned)t3_auth_response(bytes, challenge, psn));
		} else if (!strncmp(code, "t3_csbk_", 8)) {
			t3_csbk_t x = {.op = a[0] >> 24, .lb = (a[0] >> 16) & 255, .pf = (a[0] >> 8) & 255, .fid = a[0]};
			uint32_t *v = a + 1;
			if (!strcmp(code, "t3_csbk_parse")) {
				hexbytes(in, pdu);
			} else {
				if (x.op == T3_OP_C_ALOHA)
					x.u.aloha = (t3_aloha_t){v[0], v[1], v[2], v[3], v[4], v[5], v[6],
						v[7], v[8], v[9], v[10], v[11]};
				else if (x.op == T3_OP_C_AHOY)
					x.u.ahoy = (t3_ahoy_t){v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7]};
				else if (x.op == T3_OP_C_RAND)
					x.u.rand = (t3_rand_t){v[0], v[1], v[2], v[3], v[4], v[5]};
				else if (x.op == T3_OP_C_BCAST)
					x.u.bcast = (t3_bcast_t){v[0], v[1], v[2], v[3], v[4], v[5]};
				else if (x.op >= T3_OP_C_ACKD && x.op <= T3_OP_P_ACKU)
					x.u.ack = (t3_ack_t){v[0], v[1], v[2], v[3]};
				else {
					bool late = x.op == T3_OP_TV_GRANT || x.op == T3_OP_BTV_GRANT;
					bool rate = x.op == T3_OP_PD_GRANT || x.op == T3_OP_TD_GRANT ||
						x.op == T3_OP_PD_GRANT_MI || x.op == T3_OP_TD_GRANT_MI;
					bool dx = x.op == T3_OP_PV_GRANT_DX || x.op == T3_OP_PD_GRANT_DX;
					unsigned i = 2 + (late || rate);
					x.u.grant = (t3_grant_t){.lpcn = v[0], .slot = v[1] + 1,
						.late_entry = late && v[2], .hi_rate = rate && v[2], .emergency = v[i],
						.offset = dx || v[i + 1], .dx_calling = dx && v[i + 1],
						.dst = v[i + 2], .src = v[i + 3]};
				}
				if (!t3_csbk_build(&x, x.lb ? T3_CRC_MASK_CSBK : T3_CRC_MASK_MBC_HDR, pdu)) {
					puts("rejected");
					continue;
				}
				if (!strcmp(code, "t3_csbk_build")) {
					phex(pdu, sizeof pdu);
					putchar('\n');
					continue;
				}
			}
			if (!t3_csbk_parse(pdu, &x)) {
				puts("rejected");
				continue;
			}
			uint32_t h = (uint32_t)x.op << 24 | (uint32_t)x.lb << 16 | (uint32_t)x.pf << 8 | x.fid;
			if (x.op == T3_OP_C_ALOHA) {
				t3_aloha_t q = x.u.aloha;
				T3_WORDS(h, q.tsccas, q.site_ts_sync, q.version, q.offset, q.active_conn, q.mask, q.service_fn,
					q.nrand_wait, q.reg, q.backoff, q.syscode, q.ms);
			} else if (x.op == T3_OP_C_AHOY) {
				t3_ahoy_t q = x.u.ahoy;
				T3_WORDS(h, q.options, q.kind_flag, q.als, q.group, q.blocks, q.kind, q.dst, q.src);
			} else if (x.op == T3_OP_C_RAND) {
				t3_rand_t q = x.u.rand;
				T3_WORDS(h, q.options, q.proxy, q.extra, q.kind, q.dst, q.src);
			} else if (x.op == T3_OP_C_BCAST) {
				t3_bcast_t q = x.u.bcast;
				T3_WORDS(h, q.type, q.parms1, q.reg, q.backoff, q.syscode, q.parms2);
			} else if (x.op >= T3_OP_C_ACKD && x.op <= T3_OP_P_ACKU) {
				t3_ack_t q = x.u.ack;
				T3_WORDS(h, q.info, q.reason, q.dst, q.src);
			} else {
				t3_grant_t q = x.u.grant;
				bool late = x.op == T3_OP_TV_GRANT || x.op == T3_OP_BTV_GRANT;
				bool rate = x.op == T3_OP_PD_GRANT || x.op == T3_OP_TD_GRANT ||
					x.op == T3_OP_PD_GRANT_MI || x.op == T3_OP_TD_GRANT_MI;
				bool dx = x.op == T3_OP_PV_GRANT_DX || x.op == T3_OP_PD_GRANT_DX;
				if ((!late && q.late_entry) || (!rate && q.hi_rate) ||
				    (dx && !q.offset) || (!dx && q.dx_calling) || q.slot < 1 || q.slot > 2)
					puts("invalid-grant-fields");
				else if (late || rate)
					T3_WORDS(h, q.lpcn, q.slot - 1, late ? q.late_entry : q.hi_rate,
						q.emergency, q.offset, q.dst, q.src);
				else
					T3_WORDS(h, q.lpcn, q.slot - 1, q.emergency,
						dx ? q.dx_calling : q.offset, q.dst, q.src);
			}
		} else if (!strcmp(code, "t3_cdef_hz")) {
			printf("%x\n", (unsigned)t3_cdef_hz(a[0], a[1]));
		} else if (!strncmp(code, "t3_cdef_", 8)) {
			uint8_t op = a[0];
			t3_cdef_t q = {.cc = a[1], .cdeftype = a[2], .chan = a[3], .tx_hz = a[4], .rx_hz = a[5]};
			if (!strcmp(code, "t3_cdef_parse")) {
				uint8_t wire[13];
				hexbytes(in, wire);
				op = wire[0];
				memcpy(pdu, wire + 1, sizeof pdu);
			} else {
				t3_cdef_build(&q, op, pdu);
			}
			if (!strcmp(code, "t3_cdef_build")) {
				phex(pdu, sizeof pdu);
				putchar('\n');
			} else if (t3_cdef_parse(pdu, op, &q)) {
				T3_WORDS(op, q.cc, q.cdeftype, q.chan, q.tx_hz, q.rx_hz);
			} else {
				puts("rejected");
			}
		} else if (!strncmp(code, "t3_sys_", 7)) {
			t3_sysparms_t q = {a[0], a[1], a[2], a[3], a[4]};
			uint32_t word = !strcmp(code, "t3_sys_parse") ? (uint32_t)m : t3_sysparms_build(&q);
			if (!strcmp(code, "t3_sys_build"))
				printf("%x\n", (unsigned)word);
			else if (t3_sysparms_parse(word, &q))
				T3_WORDS(q.control, q.model, q.netsite, q.flag, q.csc);
			else
				puts("rejected");
		} else if (!strncmp(code, "t3_crc_", 7)) {
			uint8_t wire[14] = {0};
			hexbytes(in, wire);
			uint16_t mask = (uint16_t)(wire[0] << 8 | wire[1]);
			if (!strcmp(code, "t3_crc_append")) {
				t3_crc_append(wire + 2, mask);
				phex(wire + 2, 12);
				putchar('\n');
			} else {
				printf("%d\n", t3_crc_ok(wire + 2, mask));
			}
		} else if (!strncmp(code, "t3_udth_", 8)) {
			t3_udt_t q = {.op = a[0], .group = a[1], .a = a[2], .emergency = a[3], .opt = a[4],
				.format = a[5], .dst = a[6], .src = a[7], .pad = a[8], .blocks = a[9], .sf = a[10]};
			if (!strcmp(code, "t3_udth_parse"))
				hexbytes(in, pdu);
			else
				t3_udt_build(&q, pdu);
			if (!strncmp(code, "t3_udth_build", 13)) {
				phex(pdu, sizeof pdu);
				putchar('\n');
			} else if (t3_udt_parse(pdu, &q)) {
				T3_WORDS(q.op, q.group, q.a, q.emergency, q.opt, q.format, q.dst, q.src, q.pad, q.blocks, q.sf);
			} else {
				puts("rejected");
			}
		} else if (!strcmp(code, "t3_udt_pack")) {
			uint8_t bytes[47], blk[T3_UDT_BLOCKS_MAX][T3_UDT_BLOCK], pad = 0;
			int len = hexbytes(in, bytes) - 1;
			uint8_t n = t3_udt_pack(bytes + 1, len, bytes[0], blk, &pad);
			printf("%02x%02x", n, pad);
			phex((const uint8_t *)&blk, n * T3_UDT_BLOCK);
			putchar('\n');
		} else if (!strcmp(code, "t3_udt_crc")) {
			uint8_t blk[T3_UDT_BLOCKS_MAX][T3_UDT_BLOCK];
			uint8_t bytes[sizeof blk];
			int len = hexbytes(in, bytes);
			memcpy(blk, bytes, len);
			printf("%d\n", t3_udt_crc_ok(blk, len / T3_UDT_BLOCK));
		} else {
			puts("unsupported");
		}
#undef T3_WORDS
	} else
			printf("unsupported\n");
	}
	const char *kinds[] = {"1 bit", "2 bits in 1 dibit", "2 dibits", "3 dibits"};
	for (int i = 0; i < 4; i++)
		fprintf(stderr, "trellis %s: %u correct / %u, %u wrong with nonzero metric, %u wrong at metric zero\n",
			kinds[i], stats[i].total - stats[i].wrong, stats[i].total, stats[i].detectable_wrong,
			stats[i].wrong - stats[i].detectable_wrong);
	return 0;
}
