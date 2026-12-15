# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Compare the Lean oracle with one pinned C build. Keep discrepancies visible."""
from collections import Counter
from pathlib import Path
import re
import subprocess
import sys

out = Path(sys.argv[1])
binary = Path(sys.argv[2])
results = Counter()
policy = {}
rows = []


def require(ok, detail):
    if not ok:
        raise RuntimeError(detail)


def replay(mode, pair, pattern, offset=0, window=10, lag=0, action=0):
    args = (mode, pair, pattern, offset, window, lag, action)
    p = subprocess.run([str(binary), *map(str, args)], stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, timeout=10)
    # The UI's built-in glyphs include standalone high bytes.
    log = p.stdout.decode("ascii", errors="replace")
    name = "-".join(map(str, args))
    (out / (name + ".log")).write_text(log)
    require(p.returncode == 0, log)
    fields = {k: int(v) for k, v in re.findall(r"(\w+)=(-?\d+)", log)}
    require(fields["total"] == fields["frames"] == fields["recovered"], log)
    require(fields["frames"] == 3 * fields["bursts"], log)
    return fields


for line in (out.parent / "oracle.txt").read_text().splitlines():
    tag, *rest = line.split()
    vals = list(map(int, rest))
    if tag == "reply":
        frames, enabled, group = vals
        policy[frames, enabled] = group
    elif tag == "hop":
        mode, pair, offset, start, tuned, frames = vals
        d = replay(mode, pair, 0, offset)
        require((d["start"], d["ch"], d["frames"]) == (start, tuned, frames), d)
        require(d["piSeen"] == 1 and d["rx"] == 1, d)
        if pair == 0 and not frames:
            require(d["late"] and not d["headers"] and not d["pi"] and d["drops"] == 7, d)
        if pair in (1, 2, 3):
            require(d["pi"] and d["headers"] == 3 and d["id"] == (7 if frames else 8), d)
        results[mode, pair] += bool(frames)
        rows.append(tag)
    elif tag == "time":
        delay, frames = vals
        d = replay(0, 0, 2, lag=delay)
        require(d["piSeen"] == d["late"] == 1 and bool(d["pi"]) == bool(frames), d)
        require(d["frames"] == frames and d["drops"] == (0 if frames else 8), d)
        print(f'PI to confirmation {360+delay}ms, attached={d["pi"]}, recovered={frames}')
        rows.append(tag)
    else:
        raise ValueError(tag)

require(len(rows) == 613 and len(policy) == 4, len(rows))
for mode in (0, 1):
    print("single" if not mode else "dual", "recovered / 60 by pair",
          [results[mode, pair] for pair in range(5)])

# Pin the observed discrepancies as witnesses, never count them as policy passes.
# 0 normal, 1 missed PI, 2 first E, 3 first F, 4 voice before LC, 5 absent key,
# 6 alternate ID, 7 next A, 8 early LC on A, 9 excluded group.
for pattern, frames in enumerate([36, 0, 24, 0, 21, 0, 0, 0, 36, 0]):
    d = replay(0, 0, pattern, action=1)
    require(d["frames"] == frames, d)
    require(d["reply"] == d["played"] == d["rx"] == (pattern != 9), d)
    require(d["warning"] == d["other"] == (pattern == 9), d)
    require(d["target"] == d["indicated"] == (201 if pattern == 9 else 9), d)
    require(d["header"] == d["tail"] == (0 if pattern == 5 else d["target"]), d)
    if pattern in (1, 3, 5, 6, 7):
        require(d["drops"] > 0 and d["target"] != policy[0, 1], d)
        print(f'WITNESS pattern={pattern} frames=0 warning={d["warning"]} '
              f'reply={d["target"]} played-policy={policy[0,1]} host-header={d["header"]}')
    if pattern in (5, 6):
        require(d["pi"] == 1 and d["drops"] == 12 and d["lost"] == 36, d)
    if pattern == 3:
        require(d["piSeen"] == d["late"] == 1 and d["pi"] == 0, d)
    rows.append("call")

for window, action in [(0, 1), (10, 2), (10, 3)]:
    d = replay(0, 0, 6, window=window, action=action)
    require(d["frames"] == 0 and d["target"] == (9 if window else 201), d)
    require(d["indicated"] == d["header"] == d["tail"] == policy[0, 0], d)
    rows.append("reset")
print("Checked schedules", len(rows), dict(Counter(rows)))
