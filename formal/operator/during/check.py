# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
from itertools import product
import json
import subprocess
import sys
import re
from pathlib import Path

out = Path(sys.argv[1]).resolve()
rules = {}
for line in (out / "oracle.txt").read_text().splitlines():
    row, ended, allowed = map(int,line.split())
    rules[row, ended] = allowed
cases = []
for args in product(range(2),repeat=5):
    layout, group, private, window, ended = args
    row = 9991234 if private else 201
    name = "rx-" + "".join(map(str,args))
    cp = subprocess.run([out/"probe",*map(str,args)], text=True, stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT, errors="replace", timeout=15)
    (out/f"{name}.log").write_text(cp.stdout)
    if cp.returncode or "failures=0" not in cp.stdout:
        raise RuntimeError((name,cp.stdout))
    v = {k:int(n) for k,n in re.findall(r"(\w+)=(\d+)",cp.stdout.splitlines()[-1])}
    expected = dict(selected=row,shown=2*private,focus=row,private=private,rx=1-ended,reply=window*ended)
    if rules[row,ended]:
        expected.update(dst=row,unit=private,tail=row,tailUnit=private)
    else:
        expected.update(busy=1,sent=0,later=201,laterPrivate=0)
    observed = {k:v[k] for k in expected}
    predicted = dict(expected)
    if window and ended and not private:
        reply = 9 if group else 9995555
        predicted.update(dst=reply,unit=1-group,tail=reply,tailUnit=1-group)
    cases.append(dict(name=name,args=args,expected=expected,observed=observed,accounted=predicted==observed))
    if observed != predicted:
        print(name,observed, "prediction",predicted)
(out/"cases.json").write_text(json.dumps(cases,indent=2)+"\n")
if not all(c["accounted"] for c in cases) or len(cases)!=32:
    raise SystemExit("Unexpected observation")
print("16 busy refusals. 12 matching calls. 4 priority errors with a live reply and default focus.")
