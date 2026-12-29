# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Keep the desired rule separate from the pinned behavior, including known counterexamples."""
import itertools
import json
import re
import subprocess
import sys
from pathlib import Path

dest, host = (Path(x).resolve() for x in sys.argv[1:3])
profile = sys.argv[3]
projected = profile in {"1867", "1867+1859"}
protected_target = profile in {"1867+1859", "main"}
guard = profile == "1844"
expected = {}
for line in (dest.parent / "owner.txt").read_text().splitlines():
    key, v = line.split("=")
    expected[key] = list(map(int, v.split(",")))
A, B = 1, expected["owner"][0]
rows = {}
logs = dest / "ownership"
logs.mkdir(exist_ok=True)


def require(ok, message):
    if not ok:
        raise RuntimeError(f"{profile} {message}")


def replay(kind, a, b=0, c=0):
    name = f"{kind}-{a}-{b}-{c}"
    args = ["out/proof/owner", kind, str(a), str(b), str(c)]
    p = subprocess.run(args, cwd=host, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, timeout=15)
    (logs / (name + ".log")).write_text(p.stdout)
    require(p.returncode == 0 and "failures=0" in p.stdout, name + " fixture failed")
    data = {k: int(v) for k, v in re.findall(r"(\w+)=(\d+)", p.stdout)}
    rows[name] = dict(command=" ".join(args), observed=data)
    return name, data, p.stdout


def compare(name, desired, pinned):
    row = rows[name]
    d = row["observed"]
    row.update(expected=desired, pinned=pinned)
    row["outcome"] = "MATCH" if all(d[k] == v for k, v in desired.items()) else "DIFF"
    delta = {k: (d.get(k), v) for k, v in pinned.items() if d.get(k) != v}
    require(not delta, f"{name}: unexpected (observed, pinned) {delta}")


# Full editor posts to an explicit record. After completion allow one reload, then
# visit both channels. Probe the clear independently of the final live value.
for owner, at, move in itertools.product(range(2), range(2), range(3)):
    name, d, _ = replay("editor", owner, at, move)
    channel = [A, B][owner]
    values = expected["editor" + str(channel)]
    live_a, live_b, store_a, store_b = values
    clear = (A if move == 1 else B) if owner == (1 if projected else at) else 0
    worker = [A, B][1 - at if move == 2 else at]
    reload_ch = clear or worker
    desired = dict(writeCh=channel, powerA=store_a, powerB=store_b, power0=live_a, power1=live_b)
    pinned = dict(desired, selected=1, shown=B, tuned=[A, B][at], workerCh=worker, writes=1,
                  requests=int(bool(clear)), cleared=clear, reloaded=reload_ch, live0=A, live1=B)
    if reload_ch != channel:
        pinned.update(power0=0 if owner == 0 else 2, power1=0 if owner == 1 else 2)
    pinned.update(temp0=int(reload_ch != A), temp1=int(reload_ch != B))
    compare(name, desired, pinned)

# Switching to A and choosing a new temporary setting, before or after B commits.
for target, late in itertools.product(range(2), repeat=2):
    name, d, _ = replay("switch", target, late)
    value = expected["newA" if target else "powerA"][0]
    field = "target0" if target else "power0"
    clear = 0 if target and protected_target else (A if late else B)
    k1, k2 = ("contactA", "contactB") if target else ("powerA", "powerB")
    src, dst = expected["storeTarget" if target else "storePower"]
    desired = dict(writeCh=B, **{field: value, k1: src, k2: dst})
    pinned = dict(desired, selected=1, tuned=B, shown=B, cleared=clear, writes=1, requests=int(bool(clear)))
    pinned["newTarget" if target else "newPower"] = value
    if late and clear == A:
        pinned[field] = 201 if target else 2
    compare(name, desired, pinned)

# No existing B snapshot. Failure modes are forced for just the UI projection.
# Refusing the write or finding the correct record are both acceptable.
for fault, target in itertools.product(range(3), range(2)):
    name, d, _ = replay("fallback", fault, target)
    stop = guard and fault != 0
    write = 0 if stop else B if (projected or guard) and fault == 0 else A
    pinned = dict(selected=1, tuned=A, shown=[B, A, 2][fault], missing=int(fault == 1),
                  accepted=int(not stop), writes=int(not stop), writeCh=write,
                  cleared=0 if stop or (protected_target and target) else B,
                  contactA=3 if target and write == A else 1, contactB=3 if target and write == B else 1,
                  powerA=0 if not target and write == A else 2, powerB=2)
    desired = dict(writeCh=B, contactA=1, powerA=2)
    if fault and not d["accepted"]:
        desired.update(writes=0, writeCh=0, contactB=1, powerB=2, cleared=0)
    elif target:
        desired["contactB"] = 3
    compare(name, desired, pinned)

# W-series hold with a one-step suspension between UI key handling and the save service.
for mono in range(2):
    for offset, gap in [(130, 5), (135, 0), (135, 5), (140, 5)]:
        name, d, _ = replay("sample", mono, offset, gap)
        before = A if offset == 140 else B
        after = A if offset + gap >= 140 else B
        write = B if guard or (projected and before == A) else after
        ca, cb = expected["storeTarget"]
        desired = dict(writeCh=B, contactA=ca, contactB=cb)
        pinned = dict(writes=1, writeCh=write, contactA=ca if write == B else cb,
                      contactB=cb if write == B else ca, selected=1, shown=B, tuned=before,
                      atSubmit=after, tick=3760+offset, after=3760+offset+gap)
        compare(name, desired, pinned)

# Actual picker, A/B, Up, Up, PTT. Decode first header and terminator, not just the toast.
for mono, late in itertools.product(range(2), repeat=2):
    name, d, raw = replay("keys", mono, late)
    step = next(s for s in raw.splitlines() if s.startswith("step=3 "))
    require("Talking to Joe" in step, name + " selection did not reach Joe")
    new = expected["privateA"][0]
    desired = dict(first=new, unit=1, last=new, lastUnit=1)
    pinned = dict(desired, sel=0, ch=A, saved=3, contact1=1, writeCh=B)
    if late and not protected_target:
        pinned.update(first=201, unit=0, last=201, lastUnit=0)
    compare(name, desired, pinned)

# Bind each TLC witness to the matching schedule, including the
# receiver at both events. Initial values and the final failing field must agree.
if profile in {"1867", "main"}:
    # On main #1859 protects a queued target. Exercise an actual power save
    # posted on B, then select A before the job clears the temporary setting.
    follow = "powerSwitch" if profile == "main" else "follow"
    for fault in ("fallback", "resample", follow, "reload"):
        trace = (dest.parent / "tlc" / ("SaveOwnership-" + fault) / "tlc.log").read_text()
        states = [dict(re.findall(r'/\\ (\w+) = "?(\w+)', block))
                  for block in re.split(r"^State \d+:", trace, flags=re.M)[1:]]
        start, end = states[0], states[-1]
        kind = end["path"]
        if fault == "fallback":
            case = f"fallback-1-{int(kind == 'target')}-0"
        elif fault == "resample":
            case = "sample-0-135-5"
        elif fault == follow and kind != "editB":
            case = f"switch-{int(kind == 'target')}-1-0"
        else:
            move = 1 if end["sel"] == "1" else 2 if start["at"] != end["at"] else 0
            case = f"editor-{int(kind == 'editB')}-{int(start['at'] == '4')}-{move}"
        obs = rows[case]["observed"]
        field, key = {follow: ("cleared","clear"), "reload": ("reloaded","loaded")}.get(
            fault, ("writeCh","job"))
        require(rows[case]["outcome"] == "DIFF" and obs[field] == int(end[key])
                and obs["tuned"] == int(start["at"]) and obs["writeCh"] == int(end["job"]),
                f"{fault} trace diverged from {case}")
        rows[case]["trace"] = fault
        print("TLC", fault, "->", case, field, obs[field])

require(len(rows) == 34, "case count")
(dest / "ownership.json").write_text(json.dumps(rows, indent=2) + "\n")
for group in ("editor", "switch", "fallback", "sample", "keys"):
    cases = [r for name, r in rows.items() if name.startswith(group)]
    print(profile, group, sum(r["outcome"] == "MATCH" for r in cases), "match of", len(cases))
