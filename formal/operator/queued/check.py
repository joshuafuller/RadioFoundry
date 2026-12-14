# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Compare decoded headers to the radio and to the last visible selection."""
from pathlib import Path
import sys

out = Path(sys.argv[1])
table = {
    1: ("North", 439100000, 201, 0), 4: ("DMR rptr", 438500000, 201, 0),
    7: ("East", 439200000, 9, 0), 8: ("West", 439300000, 9991234, 1)
}


def model(name):
    cases = {}
    for line in (out / name).read_text().splitlines():
        if line.startswith("CASE "):
            dual, drain, step, *result = map(int, line.split()[1:])
            cases[dual, drain, step] = result
    return cases


good, fault = model("control.log"), model("fault.log")
assert len(good) == len(fault) == 96
wrong = clipped = lost_single = 0
for (dual, drain, step), (wanted, screen, current, lost, posts) in fault.items():
    for layout in [0, 1]:
        path = out / f"case-{layout}-{dual}-{drain}-{step}.log"
        lines = path.read_text(errors="replace").splitlines()

        def get(tag):
            return next(line for line in lines if line.startswith(tag + " "))

        def row(tag):
            return {k: int(v) for k, v in (p.split("=") for p in get(tag).split()[1:])}

        assert row("RESULT")["failures"] == 0
        q = row("FIFO")
        assert q["dropped"] == lost and q["accepted"] == posts, path
        assert q["peak"] <= 16
        assert good[dual, drain, step] == [wanted, current, current, lost, posts]
        name, ui_hz, _, _ = table[screen]
        _, freq, dst, unit = table[current]
        assert f"[{name}]" in get("settled"), path
        if dual:
            assert row("HOP") == dict(selected=1, tuner=4, ui=screen), path
        assert row("VIEW") == dict(shown=screen, uiHz=ui_hz, radio=current,
                                   rxHz=freq, side=dual, tuned=dual), path
        assert row("AIR") == dict(ch=current, hz=freq, dst=dst, unit=unit), path
        wrong += screen != current
        clipped += not lost and wanted != current
        lost_single += not dual and lost and wanted != current
        print(path.name, "all-detents", wanted, "accepted", current, "visible", screen,
              "tuned", current, "header", dst, "private", unit, "drops", lost)
assert (wrong, clipped, lost_single) == (16, 20, 4)
print("192 schedules. 16 stale panes after queue loss. 20 clipped final choices without drops.")
