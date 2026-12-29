# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""TLC controls, mutation tests and deliberate runs with only the earlier predicates."""
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

here = Path(__file__).resolve().parent
out = Path(sys.argv[1]).resolve() / "tlc"
jar = Path(os.environ.get("TLAJAR", Path.home()/".local/share/tla/tla2tools.jar")).resolve()
models = {
    "SettingsLifecycle": ("Timeout Monitor Accepted", {
        "staleDMR": "Timeout", "ignoreOverride": "Timeout", "loseMonitor": "Monitor", "lostInput": "Accepted"}),
    "KeyDispatch": ("Single NoAdvance Keep", {"omitHome": "Keep", "advance": "NoAdvance", "double": "Single"}),
    "MenuNavigation": ("Committed Disabled Exit Preserved", {
        "leak": "Committed", "badStep": "Committed", "saveOnBack": "Committed", "disabled": "Disabled",
        "trapped": "Exit", "dropDraft": "Preserved"}),
    "DualWatchState": ("Ownership ZoneRule Destination", {
        "target": "Ownership", "power": "Ownership", "skip": "ZoneRule", "digits": "ZoneRule",
        "wrongPTT": "Destination"}),
    "DeferredSave": ("Ownership ZoneRule Destination Latest", {"clearNewer": "Latest"}),
    "SaveOwnership": ("BoundWrite BoundClear Edited", {
        "fallback": "BoundWrite", "resample": "BoundWrite", "follow": "BoundClear",
        "powerSwitch": "BoundClear", "reload": "Edited"}),
    "StopWatch": ("Separate Independent Retain", {
        "transfer": "Separate", "discardEarly": "Independent", "discardBoth": "Retain"}),
}
# The same bad transition must be reachable with the weaker predicates alone.
# A completed search there means the bad transition escaped those predicates.
weak = {"lostInput": "Timeout Monitor", "dropDraft": "Committed Disabled Exit",
        "clearNewer": "Ownership ZoneRule Destination", "discardBoth": "Separate Independent"}
observed = {"staleDMR", "omitHome", "target", "power", "transfer", "discardEarly", "clearNewer"}


def run(name, variant, props, error, group):
    stem = f"{name}-{variant}" + ("-weak" if group == "escape" else "")
    if sys.argv[2:] and not any(stem.startswith(f) for f in sys.argv[2:]):
        return
    d = out/stem
    d.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(here/(name+".tla"), d/(name+".tla"))
    init, step = "Init", "Next"
    if name == "DeferredSave":
        shutil.copyfile(here/"DualWatchState.tla", d/"DualWatchState.tla")
        init, step = "Start", "Step"
    cfg = f'INIT {init}\nNEXT {step}\nCONSTANT Fault = "{variant}"\nINVARIANT {props}\n'
    (d/"run.cfg").write_text(cfg)
    cmd = ["java", "-Xmx384m", "-XX:+UseParallelGC", "-cp", str(jar), "tlc2.TLC", "-workers", "1",
           "-seed", "1", "-metadir", "states", "-config", "run.cfg", name]
    p = subprocess.run(cmd, cwd=d, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90)
    log = p.stdout
    (d/"tlc.log").write_text(log)
    bad = re.search(r'Invariant (\w+) is violated', log)
    n = re.search(r'([0-9,]+) states generated, ([0-9,]+) distinct states found', log)
    depth = re.search(r'depth of the complete state graph search is (\d+)', log)
    if error:
        ok = p.returncode == 12 and bad and bad[1] == error and 'State 2:' in log and n
    else:
        ok = p.returncode == 0 and 'No error has been found' in log and n and depth
    if not ok:
        raise RuntimeError(f"{stem} exit {p.returncode}\n{log[-1100:]}")
    print(stem, group, error or props, n[2], "distinct",
          "depth=" + depth[1] if depth else "prefix only", flush=True)


for name, (props, variants) in models.items():
    run(name, "control", props, None, "control")
    for variant, invariant in variants.items():
        if variant in weak:
            run(name, variant, weak[variant], None, "escape")
        run(name, variant, invariant, invariant, "replay" if variant in observed else "mutation")
