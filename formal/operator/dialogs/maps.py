# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Read the key bits and actions of the selected board controls from the pinned source."""
from pathlib import Path
import sys
import re

boards = Path(sys.argv[1]) / 'boards'
assert '../dm32/board_keys.h' in (boards / 'dm36/board.c').read_text()
for i, (src, header) in enumerate([('dm1701/board.c', 'uv380_family/uvf.h'),
                                   ('dm32/board_keys.h', 'dm32/dm32.h'),
                                   ('db25d/board.c', 'db25d/db25d.h')]):
    prefix = 'KEY_MIC_' if i == 2 else 'KEY_'
    controls = (['P4', 'P5', 'HASH', 'STAR', 'P6', 'HASH'] if i == 2 else
                ['GREEN', 'RED', 'UP', 'DOWN', 'STAR', 'HASH'])
    labels = [prefix + k for k in controls + list('0123456789')] + (['KEY_MIC_P7'] if i == 2 else [])
    values = next(e for e in re.findall(r'enum\s*\{([^{}]*)\}', (boards / header).read_text())
                  if 'KEY_COUNT' in e)
    keys = re.findall(r'\bKEY_\w+', re.sub(r'//.*', '', values))
    assert '=' not in values
    bits = [keys.index(label) for label in labels]
    print(f'static const uint8_t physical{i}[] = {{' + ','.join(map(str, bits)) + '};')
    data = (boards / src).read_text()
    print(f'static const keymap_entry_t mapping{i}[] = {{')
    for name in dict.fromkeys(labels):
        row = re.search(r'\{\s*' + name + r',\s*ACT_[^}]+\}', data)
        assert row, name
        print(row[0].replace(name, str(keys.index(name))) + ',')
    print('};')
