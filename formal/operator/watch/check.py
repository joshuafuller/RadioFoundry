# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Recognize the exact observations on the pinned fixture, including discrepancies."""
import itertools
from pathlib import Path
import sys

out = Path(sys.argv[1])
for mono, tb, rx, op in itertools.product(range(2), range(2), range(2), range(3)):
    path = out / f"case-{mono}{tb}{rx}{op}.log"
    rows = {}
    for line in path.read_text().splitlines():
        if line.startswith(("WATCH ", "AIR ", "RESULT ")):
            print(path.name, line)
            fields = line.split()
            label = "result" if fields[0] == "RESULT" else fields[1]
            assert label not in rows, path
            rows[label] = {k: int(v) for k, v in
                           (f.split("=") for f in fields[1:] if "=" in f)}
    assert rows["result"]["failures"] == 0, path
    assert rows["before"]["sel"] == 1 and rows["before"]["tuned"] == 0, path
    assert rows["before"]["rx"] == rx, path
    if op == 0:
        assert rows["edited"]["target"] == 9, path
        assert rows["edited"]["uiTarget"] == (201 if tb and rx else 9), path
    moved = bool(tb and rx and op == 1)
    power = 0 if op == 2 else 2
    for phase in ("first", "after-window"):
        side_a = moved and phase == "first"
        target = 9 if (op == 0 and not rx) or (
            phase == "after-window" and (moved or op == 0)) else 201
        expected = dict(ch=1 if side_a else 4, hz=439500000 if side_a else 438500000,
                        dst=target, private=0, power=power, sel=int(not side_a))
        assert rows[phase] == expected, (path, phase, rows[phase], expected)
    restart = rows["restart"]
    assert (restart["uiTarget"], restart["uiPower"], restart["writes"],
            restart["storedA"], restart["storedB"]) == (201, 2, 0, 1, 1), path
