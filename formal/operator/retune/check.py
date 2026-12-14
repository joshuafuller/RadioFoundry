# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Compare the first and second decoded voice headers with both Lean runs."""
import itertools
import sys
from pathlib import Path

out = Path(sys.argv[1])


def pairs(name):
    data = {}
    for line in (out / name).read_text().splitlines():
        if line.startswith("PAIR "):
            m, g, *targets = map(int, line.split()[1:])
            data[m, g] = targets
    return data


control, broken = pairs("control.log"), pairs("fault.log")
differences = []
for mode, group in itertools.product(range(13), range(2)):
    path = out / f"case-{mode}{group}.log"
    rows = {}
    for line in path.read_text(errors="replace").splitlines():
        if line.startswith(("AIR ", "STATE ", "STREAM ", "RESULT ", "CONFIG ")):
            tag, *fields = line.split()
            if tag in ("AIR", "STATE"):
                tag = fields.pop(0)
            assert tag not in rows, (path, tag)
            rows[tag] = {k: int(v) for k, v in (field.split("=") for field in fields)}
    assert rows["RESULT"]["failures"] == 0
    cfg = rows["CONFIG"]
    assert (cfg["mode"], cfg["group"]) == (mode, group)
    start = rows["listening"]
    assert (start["hz"], start["src"], start["rx"]) == (439500000, 9995555, 1)
    assert (rows["STREAM"]["filtered"] == 0) == bool(cfg["late"])
    if not cfg["late"]:
        assert rows["midstream"]["hz"] == 438500000, path
    if mode == 0:
        mid = rows["midstream"]
        assert (mid["uiRx"], mid["uiTarget"], mid["src"]) == (1, 9, 9995555)
    observed = []
    for phase, view in (("first", "settled"), ("second", "expired")):
        tx = rows[phase]
        assert (tx["ch"], tx["hz"]) == (4, 438500000), (path, phase)
        assert rows[view]["uiTarget"] == tx["dst"], (path, phase)
        observed.extend([tx["dst"], tx["private"]])
    expected = control[mode, group]
    assert observed == broken[mode, group], (path, observed, broken[mode, group])
    if expected != observed:
        differences.append((mode, group))
        assert rows["settled"]["reply"] == 1
        print(path.name, "expected", expected, "observed", observed)
assert len(differences) == 8
print("26 schedules, 8 first-header differences, all second headers match")
