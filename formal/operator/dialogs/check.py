# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Compare raw gesture dispatch, rendered targets, stored contact and two decoded calls."""
import sys
from pathlib import Path

root = Path(sys.argv[1])


def predictions(model):
    rows = {}
    for line in (root / f'{model}.log').read_text().splitlines():
        if line.startswith('CASE '):
            *key, chosen, now, later, power = map(int, line.split()[1:])
            rows[tuple(key)] = chosen, now, later, power
    assert len(rows) == 72
    return rows


def transcript(*key):
    path = root / ('case-' + '-'.join(map(str, key)) + '.log')
    data = path.read_text(errors='replace')
    assert data.endswith(' failures=0\n'), path
    return data


control, extra, lost = map(predictions, ('control', 'extra', 'lost'))
labels = ['hub', 'quick', 'picker', 'quick', 'hub', 'quick']
wrong, mixed = 0, 0
for key, (chosen, now, later, power) in control.items():
    board, down, dialog, save = key
    data = transcript(*key)
    assert f'GESTURE press=0 holds={save}\n' in data, key
    assert f'dialog screen={labels[dialog]} depth=1 ' in data, key
    actual, restored = lost[key][1:3]
    assert actual == chosen == now and restored == 201
    assert (extra[key][1] != actual) == bool(save)
    assert (restored != later) == bool(save)
    writes = int(power == 0)
    for phase, target in [('stepped', chosen), ('held', actual), ('closed', actual), ('revisit', restored)]:
        line, = (s for s in data.splitlines() if s.startswith(f'{phase} screen='))
        assert 'screen=home depth=0' in line and f'[TG {target} ' in line, (key, phase)
        before = phase == 'stepped'
        manual = int(phase != 'revisit')
        state = (f'STATE {phase} tg={target} private=0 manual={manual} contact=1 '
                 f'power={2 if before else power} writes={0 if before else writes}\n')
        assert state in data, (key, state)
        if phase in ('closed', 'revisit'):
            assert f'AIR {phase} ch=4 dst={target} unit=0\n' in data, (key, phase)
        if phase == 'held' and save:
            message = 'Saved to channel' if writes else 'Nothing to save'
            assert f"toast='{message}'" in line, key
    wrong += int(later != restored)
    mixed += writes
    print(f'case-{board}-{down}-{dialog}-{save} expected={now}/{later} observed={actual}/{restored} '
          f'power={power} writes={writes}')

for layout in range(3):
    paths = transcript(layout, 0, 6, 0)
    for sample in ('hash screen=picker depth=1', 'recent screen=recent depth=2', 'returned screen=home depth=0'):
        assert sample in paths, layout
    dim = transcript(layout, 0, 7, 0)
    assert "disabled screen=actions depth=3 focus=6 label='In contacts' toast='Already in your contacts'" in dim
    assert 'UNCHANGED settings=1 channel=1 writes=0 frames=0' in dim
    held = transcript(layout, 0, 8, 0)
    expected = 'quick' if layout == 2 else 'home'
    assert f'held-down screen={expected} ' in held
    assert f'GESTURE press=0 holds=1 repeats={int(layout != 2)} locked=0' in held
    if layout != 2:
        assert "toast='Talking to TG 9 Local'" in held

assert (wrong, mixed) == (36, 12)
print('72 dialog cases, 0 extra steps, 0 immediate losses, 36 unsaved targets on revisit, 12 power writes')
print('3 maps each passed picker/Recent, disabled row and held direction controls')
