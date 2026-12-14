# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
import itertools
import subprocess
from pathlib import Path
import sys

out = Path(sys.argv[1])
for mode, hold in itertools.product(range(6), range(2)):
    def execute(phase, *args):
        p = out / f'{phase}-{mode}-{hold}.log'
        with p.open('wb') as f:
            subprocess.run([out / 'probe', str(mode), str(hold), *map(str, args)], stdout=f, check=True)
        return p.read_text(errors='replace').splitlines()

    old = execute('edit')
    slots = next(s for s in old if s.startswith('SLOTS '))
    marker, val, queued = (int(x.split('=')[1]) for x in slots.split()[1:])
    assert queued == (mode == 1)
    assert (marker, val) == ((0, 0) if mode < 3 else (0x4b02, 21 << (8 * hold)))
    if mode == 4:
        val = 255 << (8 * hold)
    if mode == 5:
        marker = 0
    execute('boot', marker, val)
