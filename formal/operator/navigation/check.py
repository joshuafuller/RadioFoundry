# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Check the bounded lock/edit trace and require useful mutation counterexamples."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

here = Path(__file__).resolve().parent
out = Path(sys.argv[1])
jar = Path(os.environ.get('TLAJAR', Path.home() / '.local/share/tla/tla2tools.jar')).resolve()
for fault, violated in [('control', None), ('inputLeaks', 'DraftSafe'), ('trapped', 'Accessible')]:
    dest = out / fault
    dest.mkdir()
    shutil.copyfile(here / 'Navigation.tla', dest / 'Navigation.tla')
    (dest / 'run.cfg').write_text(f'INIT Init\nNEXT Next\nCONSTANT Fault = "{fault}"\nINVARIANT DraftSafe Accessible Exit\n')
    result = subprocess.run(['java', '-Xmx256m', '-cp', str(jar), 'tlc2.TLC', '-workers', '1', '-seed', '1', '-metadir', 'states', '-config', 'run.cfg', 'Navigation'], cwd=dest, capture_output=True, text=True, timeout=60)
    log = result.stdout + result.stderr
    (dest / 'tlc.log').write_text(log)
    if violated:
        assert result.returncode == 12 and f'Invariant {violated} is violated' in log and 'State 2:' in log, log
    else:
        assert result.returncode == 0 and 'No error has been found' in log, log
    print(f'TLC {fault}: ' + (f'expected {violated} counterexample' if violated else 'complete control passes'), flush=True)
