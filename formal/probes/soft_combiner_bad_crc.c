// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build from the repository root:
// cc -std=c11 -O2 -Icore -Ihal -Iinclude -I. -o build/formal/soft_combiner_bad_crc formal/probes/soft_combiner_bad_crc.c core/dmr/fec/dmrSoftComb.c core/dmr/fec/dmrFec.c core/dmr/call/dmr_lc.c && build/formal/soft_combiner_bad_crc
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "dmr/call/dmr_lc.h"
#include "dmr/fec/dmrFec.h"
#include "dmr/fec/dmrSoftComb.h"

static bool crc_ok(const uint8_t p[12])
{
	uint16_t crc = (uint16_t)(dmr_crc_ccitt(p, 10) ^ 0xA5A5u);
	return p[10] == (uint8_t)(crc >> 8) && p[11] == (uint8_t)crc;
}

static void soft(const uint8_t p[12], int8_t v[DMR_SOFT_BITS])
{
	uint8_t burst[DMR_FEC_BURST_BYTES] = {0};
	dmrFecBptcEncode(p, burst);
	for (int i = 0; i < DMR_SOFT_BITS; i++) {
		int b = i < 98 ? i : i + 68;
		v[i] = ((burst[b / 8] >> (7 - b % 8)) & 1u) ? 48 : -48;
	}
}

int main(void)
{
	dmrSoftComb_t c;
	uint8_t bad[12] = {0x83, 0x06, 0x12, 0x34, 0x56, 0x78, 0x9a, 0xbc, 0xde, 0xf0, 0, 0};
	uint8_t out[12], tag;
	uint16_t crc = (uint16_t)(dmr_crc_ccitt(bad, 10) ^ 0xA5A5u);
	bad[10] = (uint8_t)(crc >> 8);
	bad[11] = (uint8_t)crc ^ 1u;
	dmrSoftCombInit(&c);
	soft(bad, dmrSoftCombStage(&c, &tag));
	memcpy(out, bad, sizeof out);
	out[0] ^= 0x80u;
	(void)dmrSoftCombTake(&c, tag, 0, out);
	soft(bad, dmrSoftCombStage(&c, &tag));
	memcpy(out, bad, sizeof out);
	out[0] ^= 0x80u;
	bool changed = dmrSoftCombTake(&c, tag, 0, out);
	printf("changed=%u crc_ok=%u payload=", changed, crc_ok(out));
	for (size_t i = 0; i < sizeof out; i++) printf("%02x", out[i]);
	putchar('\n');
	return changed && !crc_ok(out) ? 1 : 0;
}
