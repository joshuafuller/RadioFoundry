// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build: cc -std=c11 -O2 -ffunction-sections -fdata-sections -Icore -Ihal -I. -Wl,--gc-sections -o build/formal/sfr_echo_collision formal/probes/sfr_echo_collision.c && build/formal/sfr_echo_collision
// Expected after a fix: prints echo=0 and exits 0. Current C prints echo=1 and exits nonzero.
#include <stdio.h>
#include <string.h>
#include "dmr/sfrRunner.c"

int main(void)
{
	static const uint8_t sent[SFR_VOICE_LENGTH] = {
		0xc5, 0x05, 0xf3, 0x3d, 0x10, 0xb0, 0x4e, 0x3b, 0x9d,
		0x7d, 0x64, 0xce, 0xee, 0x94, 0x3d, 0xc1, 0x60, 0xad,
		0x09, 0x68, 0xe2, 0x4b, 0xe1, 0xa4, 0x6b, 0x28, 0xfa,
	};
	static const uint8_t received[SFR_VOICE_LENGTH] = {
		0x7c, 0xce, 0x86, 0x06, 0x51, 0x13, 0xca, 0x78, 0x27,
		0x91, 0x80, 0x57, 0xa0, 0x96, 0xb9, 0xe5, 0x38, 0x8f,
		0x0e, 0x7f, 0x11, 0x27, 0xc5, 0x8a, 0x8e, 0x6a, 0xb0,
	};
	sfrRunner_t r = {0};
	sfrBurst_t b = { .kind = SFR_BURST_VOICE, .type = 0, .length = SFR_VOICE_LENGTH };

	memcpy(b.payload, received, sizeof(received));
	hash_payload(sent, sizeof(sent), r.sent[0].hash);
	r.sent[0].kind = b.kind;
	r.sent[0].type = b.type;
	r.sent[0].ms = 1;
	int echo = is_echo(&r, &b, 2);

	printf("sent_hash=%02x%02x%02x%02x received_hash=", r.sent[0].hash[3], r.sent[0].hash[2],
	       r.sent[0].hash[1], r.sent[0].hash[0]);
	uint8_t h[4];
	hash_payload(received, sizeof(received), h);
	printf("%02x%02x%02x%02x distinct=%d echo=%d\n", h[3], h[2], h[1], h[0],
	       memcmp(sent, received, sizeof(sent)) != 0, echo);
	return echo ? 1 : 0;
}
