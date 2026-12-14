# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
from pathlib import Path
import sys

out = Path(sys.argv[1])


def collisions(model):
    return {int(b): int(same) for line in (out / model).read_text().splitlines()
            if line.startswith('BYTE ') for _, b, same, wire in [line.split()]}


def values(line):
    return {k: int(v) for k, v in (f.split('=') for f in line.split(' display=')[0].split() if '=' in f)}


control, fault = collisions('control.log'), collisions('fault.log')
rows = (out / 'decode.log').read_text().splitlines()
assert values(rows[-1])['powerControl'] != values(rows[-1])['originalPower']
seen = {v['raw']: v['sameAsDefault'] for v in map(values, rows[:-1])}
assert seen == fault and len(seen) == len(control) == 256
assert [b for b in seen if control[b] != seen[b]] == list(range(1, 256))
levels = {}
for line in (out / 'host.log').read_text(errors='replace').splitlines():
    phase = line.split()[0]
    v = values(line)
    if phase == 'RESULT':
        assert v['failures'] == 0
        continue
    levels[phase, v['raw']] = v
    expected = (1, 1, 64, 1, 1) if phase == 'QUICK' else (5, 5, 52, 0, 0)
    assert tuple(v[k] for k in ['ui', 'level', 'threshold', 'audio', 'rx']) == expected, line
assert set(levels) == ({('LOAD', i) for i in range(256)} |
                       {(phase, i) for phase in ['QUICK', 'RETURN'] for i in [1, 2]})
print('All 256 bytes decode identically. Every load used SQ5. Quick SQ1 opened the audio gate.')
