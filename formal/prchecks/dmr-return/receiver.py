# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Copyright (c) 2026 Joshua Fuller
"""Extract the F decisions and the candidate tap handling after decoding B-E."""

import re
from pathlib import Path
from prepare import function, decision, one, notice, driver, main, candidate, lc

old = (main / driver).read_text()
header = (main / driver).with_suffix(".h").read_text()
(slot,) = re.findall(
    r"^\tstruct \{\n\t\tuint8_t lc\[9\];.*?\} slot_lc\[2\];", header, re.M | re.S
)
pieces = re.findall(r"^#define (?:SLOT_LC_\w+|STALE_LC_VOICE)\s+\d+u", old, re.M)
pieces.extend(
    [
        """typedef struct {
    int dev;
    int8_t lock_ts, header_ts, tap_ts;
    uint32_t tick;
    uint8_t stale_lc[9], voice_since_start;
    bool p2_count_ok, p2_tap_ok, cap_pending, slot_lc_moved;
    uint8_t tr_emb_lc[9], tap_lc[9];
    bool tap_seen, tap_two, tr_emb_bad, tr_emb_ok;
    uint32_t tr_emb_tick;
    struct { uint32_t lc_cap_src, tr_emb_lcs; } st;""",
        slot,
        "} hrc6000_dmr_t;",
        function((main / lc).read_text(), "dmr_lc_is_voice"),
    ]
)
variants = {"original": old}
if candidate.exists():
    variants["revised"] = (candidate / driver).read_text()
    pieces.append("#define HAVE_CANDIDATE 1")
else:
    # The revised arm is unreachable in this mode and no claim is made about it.
    pieces.append("#define revised original")
for name in (
    "lc_src",
    "p2_read",
    "slot_voice_taken",
    "slot_lc_busy",
    "slot_lc_live",
    "slot_lc_open",
    "lc_slot_ok",
    "slot_lc_forget",
    "lc_slot_set",
):
    fn = function(old, name)
    assert all(function(text, name) == fn for text in variants.values()), name
    pieces.append(fn)
for name, text in variants.items():

    def qualify(code):
        return re.sub(r"\b(cap_settled|lc_read)\(", name + r"_\1(", code)

    tap = ""
    if name == "revised":
        # Start at the decoder result. The tap test supplies two good voice LCs.
        tail = function(text, "emb_tap_read").split(
            "dmr_emb_result_t r = tr_emb_put(e, frag, lcss);"
        )
        assert len(tail) == 2
        pieces.append(
            "static void complete(hrc6000_dmr_t *e, dmr_emb_result_t r) {" + tail[1]
        )
        pieces.append(function(text, "tr_emb_take"))
        # An open header slot, no second slot or reassignment. The comparison is live at F.
        start = text.index("bool fresh = e->tap_ts")
        end = text.index("// Page 2 unchanged", start)
        tap = text[start:end] + "\n".join(
            [
                one(text, "dmr_emb_result_t tap = tr_emb_take"),
                "if (tap == DMR_EMB_LC) {",
                one(text, "b->lc_valid = hrc_voice_at_ticks"),
                "return;",
                "}",
                "if (tap == DMR_EMB_LC_BAD_CS) return;",
            ]
        )
    pieces.extend([qualify(function(text, k)) for k in ("cap_settled", "lc_read")])
    pieces.extend(
        [
            "static void "
            + name
            + "(hrc6000_dmr_t *e, burst_t *b, const status_t *s, int8_t ts) {",
            one(text, "bool two = (ts == 1 || ts == 2) && slot_lc_live"),
            one(text, "bool counted = e->voice_since_start"),
            tap,
            qualify(decision(text)),
            "}",
        ]
    )
Path("receiver.inc").write_text(notice + "\n".join(pieces) + "\n")
