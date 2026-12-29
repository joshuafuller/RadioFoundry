# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Replay the Lean vectors in fresh host processes. Keep every counterexample."""
import json
import re
import subprocess
import sys
from pathlib import Path

out = Path(sys.argv[1]).resolve()
suite = sys.argv[2]
rows = {}
for line in (out / "oracle.txt").read_text().splitlines():
    command, answer = line.split(" | ")
    program, *args = command.split()
    if program not in ("attempts", "operator") or command in rows:
        raise ValueError(command)
    p = subprocess.run([out / program, *args], cwd=out, text=True, timeout=15,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (out / ("-".join(command.split()) + ".log")).write_text(p.stdout)
    fields = re.findall(r"^RESULT (.+)$", p.stdout, re.M)
    if p.returncode or len(fields) != 1 or "failures=0" not in p.stdout:
        raise RuntimeError((command, p.returncode, p.stdout[-600:]))
    expected = list(map(int, answer.split()))
    observed = list(map(int, fields[0].split()))
    rows[command] = dict(expected=expected, observed=observed,
                         outcome="MATCH" if expected == observed else "DIFF")

(out / "cases.json").write_text(json.dumps(rows, indent=2) + "\n")
diff = {k: (r["expected"], r["observed"]) for k, r in rows.items() if r["outcome"] == "DIFF"}
print(f"{suite}: {len(rows)} cases, {len(diff)} differences")
# Lock both sides of each known counterexample. A firmware fix must be visible too.
known = {}
if suite == "emergency":
    known = {
        "attempts 0 0 1": ([1, 0, 1], [1, 1, 0]),
        "attempts 0 1 1": ([2, 0, 1], [2, 1, 0]),
        "attempts 1 0 1": ([2, 0, 1], [2, 1, 0]),
        **{f"operator 4 {ms}": ([0, 0, 0], [1, 1, 1]) for ms in (500, 1000, 2500)},
    }
if len(rows) != {"slots": 96, "emergency": 19}[suite] or diff != known:
    for k in list(diff)[:12]:
        print(k, rows[k])
    raise SystemExit("Unexpected comparison. See cases.json.")
