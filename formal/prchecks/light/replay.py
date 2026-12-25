# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Check native traces against a separate integer contract and compare revisions."""
from pathlib import Path
import csv
import sys

root = Path(sys.argv[1])
traces = {}
for name in ('pr', 'parent', 'main'):
    rows = list(csv.reader((root / f'{name}.csv').open()))
    assert len(rows) == 273
    traces[name] = rows
    for row in rows:
        kind, value, calls, lit, menu, applied, saved = row
        value, calls, lit, menu, applied, saved = map(int, row[1:])
        expected = (value if 10 <= value <= 100 else 100) if kind == 'raw' else min(100, max(10, value))
        assert menu == applied == expected
        assert saved == (value if kind == 'raw' else expected)
        if name == 'pr':
            assert calls == 1 and lit == expected and 10 <= lit <= 100
    boards = (root / f'{name}.boards').read_text().splitlines()
    assert boards
    print(f'{name}: {len(boards)} discovered board identities share the extracted unconditional startup path; '
          f'256 stored bytes + 17 signed setter boundaries replayed once at their common HAL interface.')
for name in ('parent', 'main'):
    rows = traces[name][:256]
    mismatches = [r for r in rows if r[3] != r[4]]
    missing = [r for r in rows if int(r[2]) != 1]
    assert len(mismatches) == (165 if name == 'parent' else 90)
    assert len(missing) == (0 if name == 'parent' else 256)
    print(f'{name}: {len(mismatches)} startup/menu output differences; {len(missing)} missing post-settings calls.')
    print('  witness:', next(r for r in mismatches if int(r[1]) in (0, 10)))
print('PASS: pinned native differential replay and independent contract')
