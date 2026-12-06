// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// The EmbRx.tla counterexample on the C: burst B of one superframe, bursts C-E of a later one. Counts how often
// dmr_emb_rx_push hands back an LC, and how often that LC is neither of the two sent. The pairs are the LC changes a
// call carries between superframes (talker alias and GPS rotate with the voice LC, TS 102 361-2 7.1.1).
#include <stdio.h>
#include <string.h>
#include "dmr/call/dmr_lc.h"

static unsigned lcg = 7;
static unsigned char r8(void) { lcg = lcg * 1103515245u + 12345u; return (unsigned char)(lcg >> 16); }

static void lc_of(uint8_t flco, const uint8_t *voice, uint8_t lc[9])
{
	if (flco == 0) { memcpy(lc, voice, 9); return; }
	lc[0] = flco;
	lc[1] = 0;
	for (int i = 2; i < 9; i++) lc[i] = (flco >= 4 && flco <= 7) ? (uint8_t)(0x20 + r8() % 95) : r8();	// alias text
}

int main(void)
{
	static const struct { const char *name; int a, b; } pairs[] = {
		{"any two LCs", -1, -1}, {"same group, new source ID", 0, 0}, {"voice LC -> alias header", 0, 4},
		{"alias block 1 -> block 2", 5, 6}, {"voice LC -> GPS", 0, 8},
	};
	for (unsigned p = 0; p < sizeof pairs / sizeof pairs[0]; p++) {
		long n = 0, got = 0, wrong = 0;
		for (int t = 0; t < 200000; t++, n++) {
			uint8_t voice[9], a[9], b[9], fa[4][4], fb[4][4], out[9];
			voice[0] = 0; voice[1] = 0; voice[2] = 0;
			for (int i = 3; i < 9; i++) voice[i] = r8();
			if (pairs[p].a < 0) {
				for (int i = 0; i < 9; i++) { a[i] = r8(); b[i] = r8(); }
			} else {
				lc_of((uint8_t)pairs[p].a, voice, a);
				if (pairs[p].a == 0 && pairs[p].b == 0) {
					memcpy(b, a, 9);
					for (int i = 6; i < 9; i++) b[i] = r8();
				} else
					lc_of((uint8_t)pairs[p].b, voice, b);
			}
			if (!memcmp(a, b, 9)) continue;
			dmr_emb_lc_encode(a, fa);
			dmr_emb_lc_encode(b, fb);
			dmr_emb_rx_t rx;
			dmr_emb_rx_reset(&rx);
			dmr_emb_rx_push(&rx, fa[0], DMR_LCSS_FIRST, out);
			dmr_emb_rx_push(&rx, fb[1], DMR_LCSS_CONTINUATION, out);
			dmr_emb_rx_push(&rx, fb[2], DMR_LCSS_CONTINUATION, out);
			if (dmr_emb_rx_push(&rx, fb[3], DMR_LCSS_LAST, out)) {
				got++;
				if (memcmp(out, a, 9) && memcmp(out, b, 9)) wrong++;
			}
		}
		printf("%-28s mixed %ld, accepted %ld, wrong LC %ld\n", pairs[p].name, n, got, wrong);
	}
	return 0;
}
