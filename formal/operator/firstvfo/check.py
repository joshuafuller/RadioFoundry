# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Compare both renderers, the VFO instance, live channel, RX and TX to the model."""
import sys
from pathlib import Path

root = Path(sys.argv[1])


def predictions(model):
    cases = {}
    for line in (root / f'{model}.log').read_text().splitlines():
        if line.startswith('CASE '):
            saved, side, early, first, shown, tx = map(int, line.split()[1:])
            cases[saved, side, early] = first, shown, tx
    assert len(cases) == 8
    return cases


ideal, phase = predictions('control'), predictions('fault')
zero, changed, hidden = 0, 0, 0
for key, observed in phase.items():
    saved, side, early = key
    first, shown, tx = observed
    for mono in range(2):
        name = f'case-{mono}-{saved}-{side}-{early}.log'
        data = (root / name).read_text(errors='replace')
        assert data.endswith(' failures=0\n'), name
        states = {}
        for label, hz in [('before', 145500000), ('first', first), ('keying', shown),
                          ('call', tx), ('memory', 145500000), ('again', tx)]:
            view, = (s for s in data.splitlines() if s.startswith(label + ' screen=home '))
            pane = view.split('[B]', 1)[1]
            assert f'[{hz / 1000000:.3f}' in pane, (name, view)
            row, = (s for s in data.splitlines() if s.startswith('FREQ ' + label + ' '))
            values = {k: int(v) for k, v in (pair.split('=') for pair in row.split()[2:])}
            assert values['pane'] == hz and values['selected'] == 1, (name, row)
            assert values['vfo'] == int(label not in ('before', 'memory'))
            assert values['transmitting'] == int(label == 'call')
            states[label] = values
        assert states['before']['at'] == side and states['before']['seeded'] == saved
        assert states['before']['rx'] == (145500000 if side else 438500000)
        for label in ('call', 'memory', 'again'):
            assert states[label]['at'] == 1 and states[label]['stored'] == tx
        assert states['call']['tx'] == states['again']['rx'] == tx
        assert states['memory']['rx'] == 145500000
        zero += int(first == 0)
        hidden += int(shown != tx)
        changed += int(tx != ideal[key][2])
        print(name, 'control', *ideal[key], 'first/keying/tx', first, shown, tx, 'revisit', states['again']['rx'])

assert (zero, changed, hidden) == (4, 4, 2)
print('16 schedules, 4 initially zero, 4 phase-dependent departures from B, 2 zero immediately before PTT')
