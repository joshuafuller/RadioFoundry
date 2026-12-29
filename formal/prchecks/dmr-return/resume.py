# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Copyright (c) 2026 Joshua Fuller
"""Extract the functions under test from an isolated, pinned source archive."""

from pathlib import Path
import sys
import re

root = Path(sys.argv[1]) / "core/dmr/call"
c = (root / "dmr_call.c").read_text()
h = (root / "dmr_call.h").read_text() + "\n" + (root / "dmr_lc.h").read_text()
out = [
    "// SPDX-License-Identifier: MIT",
    "// Copyright (c) 2026 The RadioFoundry Authors",
]
for m in (
    "DMR_CALL_RESUME_MS",
    "DMR_CALL_FADE_MS",
    "DMR_CALL_OWN_ECHO_MS",
    "DMR_LC_BYTES",
    "VOICE_PERIOD_MS",
):
    out.append(re.search("^#define " + m + r"\s+\d+.*$", h + "\n" + c, re.M)[0])
for fn in [
    "elapsed",
    "fade_ms",
    "sfr_user",
    "cc_known",
    "ts_known",
    "pi_pending_on",
    "own_echo_open",
    "rx_resuming",
    "rx_presume",
    "rx_late_entry",
]:
    s = re.search(r"^static [^\n;{}]*\b" + fn + r"\([^\n]*\)\n\{.*?^\}", c, re.S | re.M)
    assert s, fn
    out.append(s.group())
Path("selection.inc").write_text("\n\n".join(out) + "\n")
