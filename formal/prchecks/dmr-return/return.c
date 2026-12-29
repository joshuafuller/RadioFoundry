// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Copyright (c) 2026 Joshua Fuller
// One intact voice header, followed by two different settled F reports. No other slot or receive tap.
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include "dmr/call/dmr_lc.h"
#define HRC_PAGE_DATA 2
typedef struct { bool crc_ok; } status_t;
typedef struct { bool lc_valid; uint8_t lc[9]; } burst_t;
static uint8_t reply[9];
static unsigned reads;
static bool ticks;
static bool hrc_voice_at_ticks(int dev) { return ticks; }

static bool hrc_read_burst(int dev, int page, int reg, uint8_t *dst, unsigned len)
{
    __CPROVER_assert(page == 2 && reg == 0 && len == 9 && reads < 2, "read the same LC twice");
    reads++;
    memcpy(dst, reply, 9);
    return true;
}

#include "receiver.inc"

static void set_group(uint32_t id)
{
    reply[3] = id >> 16;
    reply[4] = id >> 8;
    reply[5] = id;
}

static void check(bool fixed, int8_t ts, uint32_t first, uint32_t other)
{
    hrc6000_dmr_t state = {0};
    status_t good = {.crc_ok=true};
    burst_t middle = {0}, last = {0};
    reply[7] = 3;
    reply[8] = 233; // caller 1001
    set_group(first);
    memcpy(state.stale_lc, reply, 9);
    state.p2_count_ok = true;
    state.header_ts = ts;
    state.voice_since_start = 12;
    state.tick = 30;
    lc_slot_set(&state, ts, state.stale_lc, true);

    reads = 0;
    set_group(other);
    if (fixed)
        revised(&state, &middle, &good, ts);
    else
        original(&state, &middle, &good, ts);
    __CPROVER_assert(middle.lc_valid && reads == 2 && !memcmp(middle.lc, reply, 9),
                     "the first changed talkgroup gets through");
    lc_slot_set(&state, ts, middle.lc, true);
    state.tick += 12;
    state.voice_since_start += 6;

    reads = 0;
    set_group(first);
    if (fixed)
        revised(&state, &last, &good, ts);
    else
        original(&state, &last, &good, ts);
    __CPROVER_assert(reads == 2 && !memcmp(last.lc, reply, 9), "both copies of A are correct");
    __CPROVER_assert(last.lc_valid == fixed, "main suppresses A and the candidate restores it");
}

int main(void)
{
    uint32_t a, b;
    uint8_t slot, mode;
    __CPROVER_havoc_object(&a);
    __CPROVER_havoc_object(&b);
    __CPROVER_havoc_object(&slot);
    __CPROVER_havoc_object(&mode);
    __CPROVER_assume(a > 0 && a < 0xffffff && b > 0 && b < 0xffffff && a != b);
    ticks = mode != 0;
    int8_t ts = 1 + (slot & 1);
    check(false, ts, a, b);
#ifdef HAVE_CANDIDATE
    check(true, ts, a, b);
#endif
}
