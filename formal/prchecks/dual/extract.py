# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
import sys
from pathlib import Path
src=Path(sys.argv[1]).read_text()
a=src.index('static void pane_levels(')
b=src.index('\nstatic void pane_fill(',a)
body=src[a:b]
if len(sys.argv)>3: body=body.replace('s->visited ? s->power : c->power','s->power')
Path(sys.argv[2]).write_text(Path(__file__).with_name('proof_prefix.c').read_text()+body+Path(__file__).with_name('proof_suffix.c').read_text())
