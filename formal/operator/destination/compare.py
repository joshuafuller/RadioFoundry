# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Decode host observations and compare both the priority rule and a specific fault."""
import json
import re
import subprocess
import sys
from pathlib import Path

out = Path(sys.argv[1]).resolve()
results = []
for line in (out/"oracle.txt").read_text().splitlines():
    m,heard,phase,f,dst,unit,mut,mutunit,base = map(int,line.split())
    variants = [[]]
    if m == 0 and f == 2 and heard and phase == 0:
        variants += [[0],[1]]
    for layout in variants:
        args = [m,heard,phase,f,*layout]
        proc = subprocess.run([out/"probe",*map(str,args)], text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=15, errors="replace")
        name = "ptt-"+"-".join(map(str,args))
        (out/(name+".log")).write_text(proc.stdout)
        if proc.returncode or "failures=0" not in proc.stdout:
            raise RuntimeError((name,proc.stdout))
        v = {k:int(value) for k,value in re.findall(r"(\w+)=(\d+)",proc.stdout.splitlines()[-1])}
        expect = [dst,unit,dst,dst,unit,base,0]
        obs = [v[k] for k in ("dst","private","mid","tail","tailPrivate","later","laterPrivate")]
        faulty = [mut,mutunit,mut,mut,mutunit,base,0]
        matches = obs == faulty and v["active"] == int(heard != 0 and phase == 0)
        results.append(dict(name=name, args=args, expected=expect, observed=obs,
                            reproduced_fault=obs != expect, accounted=matches))
        if obs != expect or not matches:
            print(name, "want",expect,"saw",obs,"fault model",faulty)
(out/"cases.json").write_text(json.dumps(results,indent=2)+"\n")
if len(results) != 76 or sum(r["reproduced_fault"] for r in results) != 8 or not all(r["accounted"] for r in results):
    raise SystemExit("Unexpected comparison. Inspect cases.json and corresponding logs.")
print("76 comparisons. 68 match the documented rule. 8 reproduce the predicted priority error.")
