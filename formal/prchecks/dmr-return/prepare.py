# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Copyright (c) 2026 Joshua Fuller
"""Build the CBMC inputs from unmodified archive copies. Check the exact branches being modeled."""

from pathlib import Path
import re

driver = "drivers/modem/hrc_common/hrc6000_dmr.c"
call = "core/dmr/call/dmr_call.c"
lc = "core/dmr/call/dmr_lc.c"
main, reported, candidate = map(Path, ["main", "reported", "candidate"])
notice = (
    "// SPDX-License-Identifier: MIT\n// Copyright (c) 2026 The RadioFoundry Authors\n"
)


def function(text, name):
    matches = re.findall(
        r"^\w[^\n{};]*\b" + name + r"\([^;\n]*\)\n\{.*?^\}", text, re.M | re.S
    )
    assert len(matches) == 1, (name, len(matches))
    return matches[0]


def one(text, key):
    (item,) = [x.strip() for x in text.splitlines() if key in x]
    return item


def prefix():
    parts = []
    for path, names in (
        ("platform/cortexm/hrc/hrc_bus.c", ["cfg_byte", "cfg_transfer"]),
        ("drivers/modem/hrc_common/hrc.c", ["page_of", "hrc_read_burst"]),
        (driver, ["p2_read"]),
    ):
        text = (main / path).read_text()
        older = (reported / path).read_text()
        if "page_of" in names:
            cmd = one(text, "#define CMD_READ")
            assert cmd == one(older, "#define CMD_READ")
            parts.append(cmd)
        for name in names:
            fn = function(text, name)
            assert fn == function(older, name), name
            parts.append(fn)
    Path("common.inc").write_text(notice + "\n".join(parts) + "\n")


def header():
    source = (main / lc).read_text()
    parts = [
        function(source, "dmr_lc_is_voice"),
        "#ifndef FORMAL",
        function(source, "gf_mul"),
        function(source, "dmr_rs129_parity"),
        """#else
// Compute both sides with the same arbitrary parity result for identical data.
static uint8_t calculated[3];
static void dmr_rs129_parity(const uint8_t *data, uint8_t *out)
{
    (void)data;
    memcpy(out, calculated, sizeof calculated);
}
#endif""",
        function(source, "dmr_lc_encode_full"),
    ]
    if candidate.exists():
        revised = (candidate / driver).read_text()
        assert (
            "e->header_ts = s->kind == DMR_BURST_VOICE_LC_HEADER && header_intact(b) ? b->ts : 0;"
            in revised
        )
        assert (candidate / lc).read_text() == source
        parts.append(function(revised, "header_intact"))
    else:
        parts.append('#include "header_model.h"')
    Path("header.inc").write_text(notice + "\n".join(parts) + "\n")


def indication():
    src = (main / call).read_text()
    assert (main / "core/dmr/call/dmr_lc.h").read_text().split(
        "#define DMR_SVC_EMERGENCY"
    )[1].split()[0] == "0x80"
    if candidate.exists():
        assert src == (candidate / call).read_text()
    fn = function(src, "rx_embedded")
    voice = fn[fn.index("if (dmr_lc_is_voice") : fn.index(" else if (flco")]
    assert "rx_lc(b->lc, b, true, now)" in voice and "emg_confirm();" in voice
    full = function(src, "rx_lc")
    fields = [
        one(full, k)
        for k in (
            "memcpy(s.call_lc, lc, DMR_LC_BYTES);",
            "s.emg_wait =",
            "c->emergency =",
        )
    ]
    parts = [
        function(src, "emg_confirm"),
        """// Continue an already admitted call, retaining only LC and emergency fields.
static void rx_lc(const uint8_t *lc, const dmr_burst_t *b, bool late, uint32_t now)
{
    (void)b;
    (void)now;
    struct { uint8_t svc; } l = { lc[2] };
    caller_t *c = &s.view.caller;""",
        *fields,
        "}",
        "static void voice_only(const dmr_burst_t *b, uint32_t now)\n{",
        voice,
        "}",
    ]
    Path("indication.inc").write_text(notice + "\n".join(parts) + "\n")


def decision(src):
    branch = (
        "else if (s->voice_index == 5) {\t// the embedded LC of B-E is assembled by F"
    )
    _, tail = src.split(branch)
    return tail.split("e->st.lc_other_slot")[0]


def read_predicate(src):
    body = function(src, "lc_read")
    prefix = body[body.index("{") : body.index("return memcmp")]
    prefix = re.sub(r"//[^\n]*", "", prefix)
    expected = """{
        if (!p2_read(e, 0x00, lc, 9)) {
            memcpy(lc, e->stale_lc, 9);
            return false;
        }
        if (e->cap_pending) {
            cap_settled(e, lc);
            return false;
        }"""
    assert prefix.split() == expected.split()
    assert (
        one(src, "bool two = (ts == 1 || ts == 2) && slot_lc_live")
        == "bool two = (ts == 1 || ts == 2) && slot_lc_live(e, 2 - ts);"
    )
    assert (
        one(decision(src), "bool mine =")
        == "bool mine = lc_slot_ok(e, ts, b->lc, s->crc_ok);"
    )
    assert (
        one(decision(src), "b->lc_valid =")
        == "b->lc_valid = s->crc_ok && (changed || counted) && mine;"
    )
    return (
        body.rsplit("return ", 1)[1]
        .split(";")[0]
        .replace("memcmp(lc, e->stale_lc, 9) != 0", "different_capture")
        .replace("active != NULL", "named")
        .replace("memcmp(lc, active, 9) != 0", "different_active")
    )


def gates():
    old = (main / driver).read_text()
    assert one(decision(old), "bool changed =") == "bool changed = lc_read(e, b->lc);"
    pre = read_predicate(old)
    assert pre == "different_capture"
    named = "!two && (ts == 1 || ts == 2) && ts == header && !moved && open"
    post = "different_capture || (named && different_active)"
    if candidate.exists():
        new = (candidate / driver).read_text()
        for name in (
            "p2_read",
            "slot_voice_taken",
            "slot_lc_busy",
            "slot_lc_live",
            "slot_lc_open",
            "lc_slot_ok",
        ):
            assert function(old, name) == function(new, name), name
        assert one(new, "bool counted = e->voice_since_start") == one(
            old, "bool counted = e->voice_since_start"
        )
        assert (
            one(decision(new), "bool changed =")
            == "bool changed = lc_read(e, b->lc, named ? e->slot_lc[ts - 1].lc : NULL);"
        )
        observed = decision(new).split("bool named = ")[1].split(";")[0]
        observed = (
            observed.replace("e->header_ts", "header")
            .replace("e->slot_lc_moved", "moved")
            .replace("slot_lc_open(e, ts - 1)", "open")
        )
        assert observed.split() == named.split() and read_predicate(new) == post
    Path("gate.inc").write_text(
        notice
        + f"""bool named = {named};
bool pre = stable && !pending && ({pre});
bool post = stable && !pending && ({post});
bool before = crc && (pre || counted) && mine;
bool after = crc && (post || counted) && mine;
"""
    )


if __name__ == "__main__":
    prefix()
    header()
    indication()
    gates()
