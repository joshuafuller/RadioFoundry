# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
from pathlib import Path
import sys

out = Path(sys.argv[1])
count = 0
for line in (out / 'control.log').read_text().splitlines():
    if not line.startswith('KEY '):
        continue
    mode, held, saved = map(int, line.split()[1:])
    for stage, enabled in [('edit', 1), ('boot', saved)]:
        path = out / f'{stage}-{mode}-{held}.log'
        data = path.read_text(errors='replace')
        short, long = (0, 21*enabled) if held else (21*enabled, 0)
        picker = int(not held and not enabled)
        assert f'short={short} long={long} monitor={enabled} filter={enabled} picker={picker}' in data, path
        assert f'GATE accepted={enabled}' in data, path
        assert 'RESULT failures=0' in data, path
        if enabled:
            assert 'Digital monitor on' in data
        count += 1
assert count == 24
print('12 edit and restart pairs matched key preference, raw dispatch and receive filtering.')
