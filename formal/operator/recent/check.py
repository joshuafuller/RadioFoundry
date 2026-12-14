# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Compare a fresh row lookup with cached focus and decoded first and last frames."""
import itertools
from pathlib import Path
import sys

out = Path(sys.argv[1])


def load(name):
    rows = {}
    for line in (out / name).read_text().splitlines():
        if line.startswith('ROW '):
            m, w, *values = map(int, line.split()[1:])
            rows[m, w] = values
    return rows


def fields(line):
    return {k: int(v) for k, v in (token.split('=') for token in line.split() if '=' in token)}


def packed(number, private):
    return number + (private << 24)


def label(t):
    return ('P' + str(t - (1 << 24))) if t >> 24 else ('TG' + str(t) if t else 'none')


good, bad = load('control.log'), load('fault.log')
wrong = sent = stale = 0
for layout, mode, window in itertools.product(range(2), range(12), [0, 10]):
    p = out / f'case-{layout}-{mode}-{window}.log'
    lines = p.read_text(errors='replace').splitlines()

    def row(prefix):
        return next(line for line in lines if line.startswith(prefix))

    assert fields(row('RESULT '))['failures'] == 0
    index, shown, expected_focus, expected_tx, *order = good[mode, window]
    _, _, cached, predicted, *_ = bad[mode, window]
    assert list(map(int, row('ORDER refreshed').split()[2:])) == order, p
    r = fields(row('ROW refreshed'))
    assert (r['index'], r['n']) == (index, len(order)), p
    assert packed(r['core'], r['unit']) == cached, p
    text = row('refreshed screen=')
    if mode == 11:
        assert 'No calls heard yet' in text and not any(l.startswith('AIR ') for l in lines), p
        continue
    assert r['src'] == order[index], p
    name = 'Joe' if r['src'] == 9991234 else str(r['src'])
    assert f"label='{name}'" in text and f'[{name}]' in text, (p, text)
    assert packed(r['dst'] if r['group'] else r['src'], 1 - r['group']) == shown, p
    if r['group']:
        assert 'TG 9' in text, p
    air = fields(row('AIR '))
    actual = packed(air['dst'], air['unit'])
    assert actual == predicted == packed(air['tail'], air['tailUnit']), p
    wrong += actual != expected_tx
    stale += cached != expected_focus
    sent += 1
    print(p.name, 'display', label(shown), 'focus', label(cached),
          'expected', label(expected_tx), 'observed', label(actual))
assert (sent, stale, wrong) == (44, 32, 26), (sent, stale, wrong)
print('48 schedules, 4 empty controls, 32 stale focus values, 26 of 44 calls differ from display')
