// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// The EmbRx.tla counterexample on the C: burst B of one superframe, bursts C-E of a later one (5 bursts lost between).
// Counts how often dmr_emb_rx_push hands back an LC, and how often that LC is neither of the two sent.
#include <stdio.h>
#include <string.h>
#include "dmr/call/dmr_lc.h"

static unsigned lcg = 7;
static unsigned char r8(void) { lcg = lcg * 1103515245u + 12345u; return (unsigned char)(lcg >> 16); }

int main(void)
{
	for (int mode = 0; mode < 2; mode++) {
		long n = 0, got = 0, wrong = 0;
		for (int t = 0; t < 200000; t++, n++) {
			uint8_t a[9], b[9], fa[4][4], fb[4][4], out[9];
			for (int i = 0; i < 9; i++) a[i] = b[i] = r8();
			if (mode == 0) for (int i = 0; i < 9; i++) b[i] = r8();	// any two LCs
			else for (int i = 6; i < 9; i++) b[i] = r8();	// same call, another talker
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
		printf("%s: mixed assemblies %ld, accepted %ld, accepted LC neither sent %ld\n",
		       mode ? "same call, other talker" : "any two LCs", n, got, wrong);
	}
	return 0;
}
