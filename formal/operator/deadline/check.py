# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
from pathlib import Path
import re
import subprocess
import sys
import json

out = Path(sys.argv[1]).resolve()
rows = []
for line in (out / 'oracle.txt').read_text().splitlines():
    mode,group,t,action,b,bp,tx,tp,later,lp,hint,mutant = map(int,line.split())
    args = list(map(str, (mode,group,t,action)))
    name = 'reply-' + '-'.join(args)
    p = subprocess.run([out/'probe',*args], timeout=12, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, text=True, errors='replace')
    (out/(name+'.log')).write_text(p.stdout)
    if p.returncode or 'failures=0' not in p.stdout:
        raise RuntimeError((name,p.stdout))
    values = {k:int(v) for k,v in re.findall(r'(\w+)=(\d+)',p.stdout)}
    values['offset'] = values['at'] - values['deadline']
    expected = dict(base=b,baseUnit=bp,manual=int(mode!=0),stored=1,offset=t,active=hint,
                    shot=hint*int(mode==6),left=hint,view=tx,viewUnit=tp,dst=tx,unit=tp,mid=tx,
                    tail=tx,tailUnit=tp,later=later,laterUnit=lp,writes=0)
    predicted = dict(expected,active=mutant,left=mutant)
    if mode==6 and not hint:
        screen = next(x for x in p.stdout.splitlines() if x.startswith('before screen='))
        expected['staleText'] = predicted['staleText'] = 0
        predicted['staleText'] = mutant
        values['staleText'] = int('[TG 888 (1s)]' in screen and '[Back end reply]' in screen)
    got = {k:values[k] for k in expected}
    if got != predicted:
        print(name, {k:v for k,v in got.items() if v!=predicted[k]})
    rows.append(dict(name=name, args=args, expected=expected, observed=got, accounted=got==predicted))
(out/'cases.json').write_text(json.dumps(rows,indent=1)+'\n')
diff = [r['name'] for r in rows if r['expected']!=r['observed']]
print(len(rows), 'cases, differing observations',diff[:10])
if len(rows)!=320 or len(diff)!=4 or not all(r['accounted'] for r in rows):
    raise SystemExit('Unexpected comparison. See cases.json.')
