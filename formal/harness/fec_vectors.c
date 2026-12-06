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

int main(void)
{
	char code[32], in[128], exp[128];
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
		else
			printf("unsupported\n");
	}
	return 0;
}
