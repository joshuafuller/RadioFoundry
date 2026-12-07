// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build from the repository root:
// cc -std=c11 -O2 -DCONFIG_SFR=1 -Icore -Ihal -I. -o build/formal/sfr_repeater_deviations formal/probes/sfr_repeater_deviations.c core/dmr/sfr.c && build/formal/sfr_repeater_deviations

#include <stdio.h>
#include <string.h>
#include "dmr/dmrData.h"
#include "dmr/sfr.h"

static const uint8_t LC_A[SFR_LC_LENGTH] = { 0, 0, 0, 0, 0, 1, 0, 0, 2 };
static const uint8_t LC_B[SFR_LC_LENGTH] = { 0, 0, 0, 0, 0, 3, 0, 0, 4 };

static sfrBurst_t data(uint8_t type, const uint8_t *lc)
{
	sfrBurst_t b = { .kind = SFR_BURST_DATA, .type = type, .length = 12 };

	memcpy(b.payload, lc, SFR_LC_LENGTH);
	return b;
}

static sfrBurst_t voice(uint8_t index, uint8_t tag)
{
	sfrBurst_t b = { .kind = SFR_BURST_VOICE, .type = index, .length = SFR_VOICE_LENGTH };

	memset(b.payload, tag, sizeof(b.payload));
	return b;
}

static void init(sfrEngine_t *e)
{
	const sfrConfig_t cfg = {
		.role = SFR_ROLE_RPT_STANDARD,
		.framing = SFR_FRAMING_TS,
		.inboundSlot = 0,
		.inboundCC = 1,
		.outboundCC = 1,
		.hangMs = 1000,
		.totMs = SFR_TOT_DEFAULT_MS,
	};

	sfrEngineInit(e, &cfg);
}

static int probe_call_hang(void)
{
	sfrEngine_t e;
	sfrBurst_t out;
	sfrBurst_t h = data(DMR_TYPE_VOICE_LC_HEADER, LC_A);
	sfrBurst_t t = data(DMR_TYPE_TERMINATOR_LC, LC_A);

	init(&e);
	(void)sfrEngineRfBurst(&e, &h, 1, SFR_SYNC_TS1, 0);
	(void)sfrEngineOutboundSlot(&e, 90, &out);
	(void)sfrEngineRfBurst(&e, &t, 1, SFR_SYNC_TS1, 120);
	(void)sfrEngineOutboundSlot(&e, 210, &out);
	sfrTxAction_t got = sfrEngineOutboundSlot(&e, 270, &out);

	if (got == SFR_TX_BURST && out.kind == SFR_BURST_DATA && out.type == DMR_TYPE_TERMINATOR_LC) {
		return 0;
	}
	printf("FAIL call_hang: after terminator got action=%u (IDLE=%u), expected repeated Terminator-with-LC\n",
	       (unsigned)got, (unsigned)SFR_TX_IDLE);
	return 1;
}

static int probe_collision_lc_owner(void)
{
	sfrEngine_t e;
	sfrBurst_t out;
	sfrBurst_t ha = data(DMR_TYPE_VOICE_LC_HEADER, LC_A);
	sfrBurst_t va = voice(0, 0xA1);
	sfrBurst_t hb = data(DMR_TYPE_VOICE_LC_HEADER, LC_B);

	init(&e);
	(void)sfrEngineRfBurst(&e, &ha, 1, SFR_SYNC_TS1, 0);
	(void)sfrEngineRfBurst(&e, &va, 1, SFR_SYNC_MS, 60);
	(void)sfrEngineOutboundSlot(&e, 90, &out);
	(void)sfrEngineRfBurst(&e, &hb, 1, SFR_SYNC_TS1, 120);
	(void)sfrEngineOutboundSlot(&e, 150, &out);

	if (memcmp(sfrEngineTxLc(&e), LC_A, SFR_LC_LENGTH) == 0) {
		return 0;
	}
	printf("FAIL collision_lc_owner: talker A voice-A uses LC source=%u destination=%u; expected source=2 destination=1\n",
	       (unsigned)e.txLc[8], (unsigned)e.txLc[5]);
	return 1;
}

int main(void)
{
	int failed = probe_call_hang() + probe_collision_lc_owner();

	printf("sfr_repeater_deviations: %d failed\n", failed);
	return failed != 0;
}
