# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Check the fixture's visible, cached and emitted identity independently."""
from pathlib import Path
import sys

out = Path(sys.argv[1])


def load(name):
    cases = {}
    for row in (out / name).read_text().splitlines():
        if row.startswith('CASE '):
            arg, op, dst, group = map(int, row.split()[1:])
            cases[arg, op] = (dst, group)
    return cases


def parse(line):
    return {k: int(v) for k, v in (token.split('=') for token in line.split()[1:])}


control, cache = load('control.log'), load('cache.log')
assert len(control) == len(cache) == 35
wrong = 0
for layout in range(2):
    for (arg, op), expected in control.items():
        path = out / f'case-{layout}-{arg}-{op}.log'
        lines = path.read_text(errors='replace').splitlines()

        def line(prefix):
            return next(s for s in lines if s.startswith(prefix + ' '))

        assert parse(line('RESULT'))['failures'] == 0
        assert 'dmr=1 sms=1 data=1 edit=1 aprs=0 inbox=4' in line('CONFIG')
        if op < 5:
            idnum, group = control[arg, 0]
            label = '(no name)' if arg == 2 else 'Twin'
            value = ('TG ' if group else '') + str(idnum)
            assert f"label='{label}'" in line('contact') and f'[{label}][{value}]' in line('contact'), path
            assert parse(line('FOCUS')) == dict(id=idnum, unit=1-group)
            if op in [2, 4]:
                assert '[AD_]' in line('draft') and '[A_]' in line('backspace')
            if op == 2:
                assert 'screen=home' in line('action')
            if op == 3:
                assert 'screen=compose' in line('interrupted')
        elif op == 8:
            assert 'No messages yet' in line('list')
        else:
            b = parse(line('INBOX'))
            assert (b['size'], b['index']) == (min(4, arg+1), arg if arg < 4 else -1)
            assert ('From Joe' if arg < 4 else 'Message deleted') in line('refreshed'), path
            if op == 7:
                assert parse(line('AFTER')) == dict(size=arg, index=-1)
                assert 'screen=messages' in line('action')
            if op == 9:
                assert parse(line('MOVED'))['focus'] == (9991234 if arg < 4 else 0)
                assert line('revisited').split('display=')[1] == line('refreshed').split('display=')[1], path
        if op in [0, 5, 9]:
            voice = parse(line('VOICE'))
            assert voice['frames'] > 0
            actual = voice['id'], voice['group']
        elif op == 8:
            actual = (0, 0)
        else:
            data = [parse(v) for v in lines if v.startswith('HEADER ')]
            assert all(v['src'] == 9996543 for v in data)
            ids = {(v['id'], v['group']) for v in data}
            assert len(ids) <= 1
            actual = next(iter(ids), (0, 0))
            if not data:
                assert parse(line('SENT'))['frames'] == 0
        assert actual == cache[arg, op], (path, actual)
        wrong += actual != expected
        print(path.name, 'expected', *expected, 'observed', *actual)
assert wrong == 2
print('70 schedules. Both layouts retain a stale voice target after eviction until focus moves.')
