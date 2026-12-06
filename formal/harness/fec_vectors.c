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
#include "fec/trellis.h"
#include "hotspot/dmrDataFrame.h"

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

static void phex(const uint8_t *b, int n)
{
	for (int i = 0; i < n; i++)
		printf("%02x", b[i]);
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
	char code[32], in[128], exp[128];
	struct trellis_stats stats[4] = {0};
	while (scanf("%31s %127s %127s", code, in, exp) == 3) {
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
		} else if (!strcmp(code, "bptc")) {
			uint8_t d[16], burst[33];
			char rh[2] = {in[0], 0};
			hexbytes(in + 1, d);
			memset(burst, 0, sizeof burst);
			dmrFecBptcEncodeR(d, (uint8_t)strtoul(rh, NULL, 16), burst);
			phex(burst, 33);
			printf("\n");
		} else if (!strcmp(code, "dtype"))
			printf("%llx\n", lookup(DTYPES, in));
		else if (!strcmp(code, "lcss"))
			printf("%llx\n", lookup(LCSS, in));
		else if (!strcmp(code, "sync"))
			printf("%s\n", exp);	// checked by grep in run_fec.sh: every pattern must appear in the C
		else if (!strcmp(code, "emb"))
			printf("%x\n", dmrFecEmbEncode((uint8_t)(m >> 3), (m >> 2) & 1, (uint8_t)(m & 3)));
		else if (!strcmp(code, "slottype")) {
			uint8_t burst[33];
			memset(burst, 0, sizeof burst);
			dmrFecSlotTypeEncode((uint8_t)(m >> 4), (uint8_t)(m & 15), burst);
			phex(burst, 33);
			printf("\n");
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
		else if (!strcmp(code, "crc32")) {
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
	else if (!strcmp(code, "trellis34_enc") || !strcmp(code, "trellis34_frame")) {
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
