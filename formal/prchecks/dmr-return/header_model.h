// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Copyright (c) 2026 Joshua Fuller
// The independent rule accepts exactly the two valid encodings of the same voice LC.
static bool header_intact(const dmr_burst_t *b)
{
    if (b->len != DMR_LC_FULL_BYTES || !dmr_lc_is_voice(b->lc))
        return false;
    uint8_t masked[DMR_LC_FULL_BYTES], plain[DMR_LC_FULL_BYTES];
    dmr_lc_encode_full(b->lc, DMR_RS_MASK_VOICE_HEADER, masked);
    dmr_lc_encode_full(b->lc, 0, plain);
    return !memcmp(b->payload, masked, sizeof masked) || !memcmp(b->payload, plain, sizeof plain);
}
