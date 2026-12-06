// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Decoder contracts implied by the minimum distances proved in formal/lean/DmrFec/Props.lean:
// a code of distance d corrects every error of weight <= t = (d-1)/2, and when d is even it can detect every error of
// weight t+1 (such a word is at distance >= t+1 from every code word, so a decoder that reports a correction for it has
// picked a code word it cannot justify). Encoders are the C ones, already shown equal to the model by run_fec.sh.
#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include "dmr/fec/dmrFec.h"
#include "dmr/fec/dmrCach.h"
#include "dmr/call/dmr_lc.h"

static long fails, checks;
#define FAIL(...) do { if (fails++ < 20) printf(__VA_ARGS__); } while (0)

// Every error pattern of exactly w bits in an n-bit word, as a callback
static void patterns(int n, int w, int from, uint32_t e, void (*f)(uint32_t, void *), void *ctx)
{
	if (w == 0) { f(e, ctx); return; }
	for (int i = from; i <= n - w; i++)
		patterns(n, w - 1, i + 1, e | (1u << i), f, ctx);
}

struct golay_ctx { uint8_t m; uint32_t cw; int w; };
static void golay_one(uint32_t e, void *p)
{
	struct golay_ctx *c = p;
	uint8_t d = 0xA5;
	int r = dmrFecGolay2087Decode(c->cw ^ e, &d);
	checks++;
	if (c->w <= 3 && (r != c->w || d != c->m))
		FAIL("golay2087 m=%02x e=%05x: returned %d data %02x (want %d, %02x)\n", c->m, e, r, d, c->w, c->m);
	if (c->w == 4 && r >= 0)
		FAIL("golay2087 m=%02x e=%05x (4 errors): returned %d data %02x, want -1\n", c->m, e, r, d);
}

struct qr_ctx { uint8_t m; uint16_t cw; int w; };
static void qr_one(uint32_t e, void *p)
{
	struct qr_ctx *c = p;
	uint8_t d = 0xA5;
	int r = dmrFecQr1676Decode((uint16_t)(c->cw ^ e), &d);
	checks++;
	if (c->w <= 2 && (r != c->w || d != c->m))
		FAIL("qr1676 m=%02x e=%04x: returned %d data %02x (want %d, %02x)\n", c->m, e, r, d, c->w, c->m);
	if (c->w == 3 && r >= 0)
		FAIL("qr1676 m=%02x e=%04x (3 errors): returned %d data %02x, want -1\n", c->m, e, r, d);
}

struct ham_ctx { uint32_t cw; int n; int which; };
static void ham_one(uint32_t e, void *p)
{
	struct ham_ctx *c = p;
	uint32_t x = c->cw ^ e;
	bool ok;
	checks++;
	if (c->which == 0) { uint16_t v = (uint16_t)x; ok = dmrFecHamming15113Correct(&v); x = v; }
	else if (c->which == 1) { uint16_t v = (uint16_t)x; ok = dmrFecHamming1393Correct(&v); x = v; }
	else { uint32_t v = x; ok = dmrCachHamming1712Correct(&v); x = v; }
	if (!ok || x != c->cw)
		FAIL("hamming%d cw=%05x e=%05x: ok=%d result %05x\n", c->n, c->cw, e, ok, x);
}

static uint32_t lcg = 1;
static uint8_t rnd8(void) { lcg = lcg * 1103515245u + 12345u; return (uint8_t)(lcg >> 16); }

int main(void)
{
	for (int m = 0; m < 256; m++)
		for (int w = 0; w <= 4; w++) {
			struct golay_ctx c = { (uint8_t)m, dmrFecGolay2087Encode((uint8_t)m), w };
			patterns(20, w, 0, 0, golay_one, &c);
		}
	printf("golay2087: %ld checks, %ld failures so far\n", checks, fails);
	for (int m = 0; m < 128; m++)
		for (int w = 0; w <= 3; w++) {
			struct qr_ctx c = { (uint8_t)m, dmrFecQr1676Encode((uint8_t)m), w };
			patterns(16, w, 0, 0, qr_one, &c);
		}
	printf("qr1676: %ld checks, %ld failures so far\n", checks, fails);
	for (int m = 0; m < 2048; m++) {
		struct ham_ctx c = { dmrFecHamming15113Encode((uint16_t)m), 15, 0 };
		patterns(15, 1, 0, 0, ham_one, &c);
		patterns(15, 0, 0, 0, ham_one, &c);
	}
	for (int m = 0; m < 512; m++) {
		struct ham_ctx c = { dmrFecHamming1393Encode((uint16_t)m), 13, 1 };
		patterns(13, 1, 0, 0, ham_one, &c);
		patterns(13, 0, 0, 0, ham_one, &c);
	}
	for (int m = 0; m < 4096; m++) {
		struct ham_ctx c = { dmrCachHamming1712Encode((uint32_t)m), 17, 2 };
		patterns(17, 1, 0, 0, ham_one, &c);
		patterns(17, 0, 0, 0, ham_one, &c);
	}
	printf("hamming: %ld checks, %ld failures so far\n", checks, fails);
	// RS(12,9) with the voice header mask: one bad octet corrected, two bad octets detected
	for (int t = 0; t < 300; t++) {
		uint8_t lc[DMR_LC_BYTES], full[DMR_LC_FULL_BYTES], rx[DMR_LC_FULL_BYTES], out[DMR_LC_BYTES];
		for (int i = 0; i < DMR_LC_BYTES; i++) lc[i] = rnd8();
		dmr_lc_encode_full(lc, DMR_RS_MASK_VOICE_HEADER, full);
		for (int a = 0; a < DMR_LC_FULL_BYTES; a++)
			for (int v = 1; v < 256; v++) {
				memcpy(rx, full, sizeof rx);
				rx[a] ^= (uint8_t)v;
				int r = dmr_lc_decode_full(rx, DMR_RS_MASK_VOICE_HEADER, out);
				checks++;
				if (r != 1 || memcmp(out, lc, DMR_LC_BYTES))
					FAIL("rs129 one bad octet %d ^%02x: returned %d\n", a, v, r);
			}
		for (int a = 0; a < DMR_LC_FULL_BYTES; a++)
			for (int b = a + 1; b < DMR_LC_FULL_BYTES; b++) {
				memcpy(rx, full, sizeof rx);
				rx[a] ^= (uint8_t)(1 + rnd8() % 255);
				rx[b] ^= (uint8_t)(1 + rnd8() % 255);
				int r = dmr_lc_decode_full(rx, DMR_RS_MASK_VOICE_HEADER, out);
				checks++;
				if (r >= 0)
					FAIL("rs129 two bad octets %d,%d: returned %d (want -1)\n", a, b, r);
			}
	}
	printf("rs129: %ld checks, %ld failures so far\n", checks, fails);
	// Embedded LC BPTC: every 1-bit error corrected, every 2-bit error corrected or refused (never another LC), and a
	// matrix whose rows and columns are valid but whose checksum is not (the XOR of three code words) refused
	for (int t = 0; t < 200; t++) {
		uint8_t lc[DMR_LC_BYTES], bits[16], rx[16], out[DMR_LC_BYTES];
		for (int i = 0; i < DMR_LC_BYTES; i++) lc[i] = rnd8();
		dmr_emb_lc_encode_bits(lc, bits);
		for (int a = 0; a < 128; a++)
			for (int b = a; b < 128; b++) {
				memcpy(rx, bits, 16);
				rx[a >> 3] ^= (uint8_t)(0x80 >> (a & 7));
				if (b != a) rx[b >> 3] ^= (uint8_t)(0x80 >> (b & 7));
				bool ok = dmr_emb_lc_decode_bits(rx, out);
				checks++;
				if ((b == a && (!ok || memcmp(out, lc, DMR_LC_BYTES))) || (ok && memcmp(out, lc, DMR_LC_BYTES)))
					FAIL("emblc errors at %d,%d: ok=%d, LC %s\n", a, b, ok, ok && memcmp(out, lc, 9) ? "wrong" : "-");
			}
		uint8_t l2[DMR_LC_BYTES], l3[DMR_LC_BYTES], b2[16], b3[16], x[DMR_LC_BYTES];
		for (int i = 0; i < DMR_LC_BYTES; i++) { l2[i] = rnd8(); l3[i] = rnd8(); x[i] = lc[i] ^ l2[i] ^ l3[i]; }
		dmr_emb_lc_encode_bits(l2, b2);
		dmr_emb_lc_encode_bits(l3, b3);
		for (int i = 0; i < 16; i++) rx[i] = bits[i] ^ b2[i] ^ b3[i];
		checks++;
		if (dmr_emb_lc_checksum(x) != (dmr_emb_lc_checksum(lc) ^ dmr_emb_lc_checksum(l2) ^ dmr_emb_lc_checksum(l3)) &&
		    dmr_emb_lc_decode_bits(rx, out))
			FAIL("emblc: a matrix with a wrong checksum was accepted\n");
	}
	printf("emblc: %ld checks, %ld failures so far\n", checks, fails);
	// BPTC(196,96): distance 9 (3 x 3), so every pattern of up to 2 errors decodes to the payload sent. Weights 3 and 4
	// are counted only: a row-then-column decoder needn't reach the product code's distance
	{
		static const int info[2][2] = {{0, 98}, {166, 98}};
		long w34 = 0, w34wrong = 0;
		for (int t = 0; t < 60; t++) {
			uint8_t pay[12], burst[33], rx[33], out[12];
			int pos[196], np = 0;
			for (int i = 0; i < 12; i++) pay[i] = rnd8();
			memset(burst, 0, sizeof burst);
			dmrFecBptcEncode(pay, burst);
			for (int h = 0; h < 2; h++) for (int i = 0; i < info[h][1]; i++) pos[np++] = info[h][0] + i;
			for (int a = -1; a < 196; a++)
				for (int b = a; b < 196; b++) {
					if (a < 0 && b >= 0) break;
					memcpy(rx, burst, 33);
					if (a >= 0) rx[pos[a] >> 3] ^= (uint8_t)(0x80 >> (pos[a] & 7));
					if (b > a) rx[pos[b] >> 3] ^= (uint8_t)(0x80 >> (pos[b] & 7));
					int r = dmrFecBptcDecode(rx, out);
					checks++;
					if (r < 0 || memcmp(out, pay, 12))
						FAIL("bptc errors at %d,%d: returned %d, payload %s\n", a, b, r, r < 0 ? "-" : "wrong");
				}
			for (int k = 0; k < 2000; k++) {
				int w = 3 + (k & 1);
				memcpy(rx, burst, 33);
				for (int e = 0; e < w; e++) { int p = pos[(rnd8() << 8 | rnd8()) % 196]; rx[p >> 3] ^= (uint8_t)(0x80 >> (p & 7)); }
				int r = dmrFecBptcDecode(rx, out);
				w34++;
				if (r >= 0 && memcmp(out, pay, 12)) w34wrong++;
			}
		}
		printf("bptc: %ld checks, %ld failures so far; 3-4 errors: %ld tried, %ld decoded to a wrong payload\n", checks, fails,
		       w34, w34wrong);
	}
	printf("%s: %ld checks, %ld failures\n", fails ? "FAIL" : "ok", checks, fails);
	return fails ? 1 : 0;
}
