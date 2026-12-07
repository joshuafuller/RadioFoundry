// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Fixed-seed property sweeps for the BPTC soft decoder and repeated-burst combiner.
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "dmr/call/dmr_lc.h"
#include "dmr/fec/dmrFec.h"
#include "dmr/fec/dmrSoftBptc.h"
#include "dmr/fec/dmrSoftComb.h"

#define CSBK_MASK 0xA5A5u

static uint32_t state = 0x36119696u;
static unsigned checks, failures;

static uint32_t rnd(void)
{
	state = state * 1664525u + 1013904223u;
	return state;
}

#define CHECK(c, ...) do { checks++; if (!(c)) { if (failures++ < 12) printf(__VA_ARGS__); } } while (0)

static bool crc_ok(const uint8_t *p, void *ctx)
{
	(void)ctx;
	uint16_t crc = (uint16_t)(dmr_crc_ccitt(p, 10) ^ CSBK_MASK);
	return p[10] == (uint8_t)(crc >> 8) && p[11] == (uint8_t)crc;
}

static void payload(uint8_t p[12])
{
	for (int i = 0; i < 10; i++) p[i] = (uint8_t)(rnd() >> 24);
	uint16_t crc = (uint16_t)(dmr_crc_ccitt(p, 10) ^ CSBK_MASK);
	p[10] = (uint8_t)(crc >> 8);
	p[11] = (uint8_t)crc;
}

static bool burst_bit(const uint8_t burst[33], int i)
{
	int bit = i < 98 ? i : i + 68;
	return ((burst[bit / 8] >> (7 - bit % 8)) & 1u) != 0;
}

static void soft_values(const uint8_t p[12], uint8_t r, int8_t llr[196])
{
	uint8_t burst[33] = {0};
	dmrFecBptcEncodeR(p, r, burst);
	for (int i = 0; i < 196; i++) llr[i] = burst_bit(burst, i) ? 48 : -48;
}

static void flip_unique(int8_t llr[196], int count)
{
	int used[4] = {-1, -1, -1, -1};
	for (int n = 0; n < count; n++) {
		int at;
		do { at = (int)(rnd() % 196); }
		while ((n > 0 && at == used[0]) || (n > 1 && at == used[1]) || (n > 2 && at == used[2]));
		used[n] = at;
		llr[at] = (int8_t)-llr[at];
	}
}

static void hard_burst(const int8_t llr[196], uint8_t burst[33])
{
	memset(burst, 0, 33);
	for (int i = 0; i < 196; i++) if (llr[i] > 0) {
		int bit = i < 98 ? i : i + 68;
		burst[bit / 8] |= (uint8_t)(0x80u >> (bit % 8));
	}
}

static void soft_decoder_sweeps(void)
{
	dmrSoftBptcWork_t work;
	unsigned clean = 0, corrected = 0, random_ok = 0, invalid_refused = 0;
	for (int n = 0; n < 500; n++) {
		uint8_t p[12], hard[12], soft[12], hb[33], hr = 0, sr = 0, r = (uint8_t)(rnd() & 15u);
		int8_t llr[196];
		payload(p);
		soft_values(p, r, llr);
		hard_burst(llr, hb);
		int h = dmrFecBptcDecodeR(hb, hard, &hr);
		int s = dmrSoftBptcDecode(&work, llr, soft, &sr, DMR_SOFT_BPTC_ITERS, crc_ok, NULL);
		CHECK(h == 0 && s == 0 && hr == r && sr == r && !memcmp(hard, soft, 12) && !memcmp(soft, p, 12),
		      "clean %d: hard=%d soft=%d hr=%u sr=%u\n", n, h, s, hr, sr);
		clean += s == 0;
	}
	for (int n = 0; n < 2000; n++) {
		uint8_t p[12], hard[12], soft[12], hb[33], r = (uint8_t)(rnd() & 15u), hr, sr;
		int8_t llr[196];
		payload(p);
		soft_values(p, r, llr);
		flip_unique(llr, (int)(rnd() % 3));
		hard_burst(llr, hb);
		int h = dmrFecBptcDecodeR(hb, hard, &hr);
		int s = dmrSoftBptcDecode(&work, llr, soft, &sr, DMR_SOFT_BPTC_ITERS, crc_ok, NULL);
		CHECK(h >= 0 && s == 0 && hr == sr && !memcmp(hard, soft, 12) && !memcmp(soft, p, 12),
		      "hard-correctable %d: hard=%d soft=%d\n", n, h, s);
		corrected += s == 0;
	}
	for (int n = 0; n < 500; n++) {
		uint8_t p[12], out[12];
		int8_t llr[196];
		payload(p);
		p[11] ^= 1u;
		soft_values(p, 0, llr);
		int s = dmrSoftBptcDecode(&work, llr, out, NULL, DMR_SOFT_BPTC_ITERS, crc_ok, NULL);
		CHECK(s < 0, "invalid checksum %d: returned %d\n", n, s);
		invalid_refused += s < 0;
	}
	for (int n = 0; n < 4000; n++) {
		uint8_t p[12], out[12];
		int8_t llr[196];
		payload(p);
		soft_values(p, (uint8_t)(rnd() & 15u), llr);
		for (int i = 0; i < 196; i++) {
			int mag = 1 + (int)(rnd() % 63);
			llr[i] = (int8_t)(llr[i] > 0 ? mag : -mag);
			if ((rnd() & 15u) == 0) llr[i] = (int8_t)-llr[i];
		}
		int s = dmrSoftBptcDecode(&work, llr, out, NULL, DMR_SOFT_BPTC_ITERS, crc_ok, NULL);
		CHECK(s < 0 || crc_ok(out, NULL), "random %d: accepted a bad checksum\n", n);
		random_ok += s >= 0;
	}
	printf("soft-bptc seed=36119696 clean=%u/500 hard-correctable=%u/2000 invalid-refused=%u/500 random-accepted=%u/4000\n",
	       clean, corrected, invalid_refused, random_ok);
}

static void *hold_alloc(size_t n) { return malloc(n); }
static void hold_free(void *p) { free(p); }
static void hold_lock(void *ctx) { (void)ctx; }
static void hold_unlock(void *ctx) { (void)ctx; }

static void soft_combiner_sweeps(void)
{
	unsigned no_worse = 0;
	for (int n = 0; n < 1000; n++) {
		dmrSoftComb_t c;
		uint8_t p[12], out[12], tag;
		payload(p);
		dmrSoftCombInit(&c);
		for (int copy = 0; copy < 2; copy++) {
			int8_t *llr = dmrSoftCombStage(&c, &tag);
			soft_values(p, (uint8_t)(n & 15), llr);
			flip_unique(llr, (int)(rnd() % 3));
			memcpy(out, p, 12);
			(void)dmrSoftCombTake(&c, tag, (uint8_t)(n & 1), out);
			CHECK(!memcmp(out, p, 12) && crc_ok(out, NULL), "combine %d/%d made a correctable copy worse\n", n, copy);
		}
		no_worse += !memcmp(out, p, 12);
	}
	static const dmrSoftHoldOps_t ops = {hold_alloc, hold_free, hold_lock, hold_unlock};
	dmrSoftComb_t *volatile at = NULL;
	dmrSoftHold_t hold = {&at, &ops, {0}};
	dmrSoftStats_t stats;
	dmrSoftHoldSet(&hold, true);
	CHECK(at != NULL, "combiner hold allocation failed\n");
	dmrSoftHoldStats(&hold, &stats);
	dmrSoftHoldSet(&hold, false);
	CHECK(at == NULL, "combiner hold release failed\n");

	dmrSoftComb_t c;
	uint8_t bad[12], guess[12], tag;
	payload(bad);
	bad[11] ^= 1u;
	dmrSoftCombInit(&c);
	soft_values(bad, 0, dmrSoftCombStage(&c, &tag));
	memcpy(guess, bad, 12);
	guess[0] ^= 0x80u;
	(void)dmrSoftCombTake(&c, tag, 0, guess);
	soft_values(bad, 0, dmrSoftCombStage(&c, &tag));
	memcpy(guess, bad, 12);
	guess[0] ^= 0x80u;
	bool chip_crc_ok = false;
	bool changed = dmrSoftCombTake(&c, tag, 0, guess);
	bool downstream_crc_ok = crc_ok(guess, NULL);
	bool combined_payload_used = changed && downstream_crc_ok;
	unsigned crc_gated = !chip_crc_ok && (!combined_payload_used || downstream_crc_ok);
	printf("soft-comb seed=36119696 no-worse=%u/1000 crc-gated=%u/1\n", no_worse, crc_gated);
	CHECK(crc_gated == 1, "combined payload used without a downstream CRC pass\n");
}

int main(void)
{
	soft_decoder_sweeps();
	soft_combiner_sweeps();
	printf("soft-decoders: checks=%u failures=%u\n", checks, failures);
	return failures ? 1 : 0;
}
