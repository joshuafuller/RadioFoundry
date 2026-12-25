# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
import pathlib
import re
import os
import subprocess
import sys
import tarfile

repo, root = map(pathlib.Path, sys.argv[1:])
results = root / "results"
results.mkdir(exist_ok=True)

def git(*args):
    return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()

main = os.environ["CHECK_MAIN"]
pr = os.environ["CHECK_PR"]
base = git("merge-base", main, pr)
assert main.startswith("6296bfea3"), "This comparison is pinned to the requested main"
(results / "refs.txt").write_text(f"base={base}\nmain={main}\npr={pr}\n")
harness = git("show", f"{pr}:tests/host/radioTaskTest.c").split("int main(void)")[0]
harness = harness.replace('static int fails;', '''static unsigned active_kind;
static int ptt_value, ptt_held;
static int current_value(void);
static int fails;''')
harness = harness.replace("note('T');", "note('T'); ptt_value = current_value(); ptt_held = tx_held(m);")
cases = (root / "cases.c").read_text()
summary = []
for label, revision in [("base", base), ("main", main), ("pr", pr),
                        ("fault-order", pr), ("fault-latest", pr)]:
    src = root / "out" / label
    src.mkdir(parents=True, exist_ok=True)
    proc = subprocess.Popen(["git", "-C", str(repo), "archive", revision,
                             "core", "hal", "drivers", "tests/host/stubs"], stdout=subprocess.PIPE)
    with tarfile.open(fileobj=proc.stdout, mode="r|") as archive:
        archive.extractall(src, filter="data")
    assert proc.wait() == 0
    task = src / "core/radio/radio_task.c"
    text = task.read_text()
    if label == "fault-order":
        needle = "if (settings_unqueued) {"
        assert text.count(needle) == 1
        text = text.replace(needle, "if (false && settings_unqueued) {")
    if label == "fault-latest":
        needle = "req->arg = pending_privacy;"
        assert text.count(needle) == 1
        text = text.replace(needle, "req->arg = 0;")
    task.write_text(text)
    sm = (src / "core/radio/radio_sm.c").read_text()
    held = re.search(r"static bool tx_held\(const radio_sm_t \*sm\)\n\{.*?\n\}", sm, re.S)
    assert held
    probe = harness.replace('#include "../../core/radio/radio_task.c"',
                            '#include "../../core/radio/radio_task.c"\n' + held.group()) + cases
    (src / "tests/host/queueProbe.c").write_text(probe)
    command = ["cc", "-std=gnu99", "-Wall", "-Wextra", "-Wno-unused-parameter", "-Wno-unused-function",
               "-g", "-fsanitize=undefined", "-fno-sanitize-recover=undefined", "-D__attribute__(x)=",
               "-Icore", "-Idrivers", "-Ihal", "-Itests/host/stubs/radio_task", "-DCONFIG_LANG_ES=0",
               "-DCONFIG_HOTSPOT=0", "-DCONFIG_APRS=0", "-DCONFIG_SATELLITE_TLE=0",
               "-DCONFIG_DMR=1", "-DCONFIG_DMR_PRIVACY=1", "-DCONFIG_P25=1", "-DCONFIG_NXDN=1",
               "-DCONFIG_YSF=1", "-o", "probe", "tests/host/queueProbe.c"]
    with (results / f"{label}-build.txt").open("w") as log:
        subprocess.run(command, cwd=src, stdout=log, stderr=subprocess.STDOUT, check=True)
    output = subprocess.check_output([str(src / "probe")], text=True, timeout=30)
    (results / f"{label}.txt").write_text(output)
    bad = 0
    for line in output.splitlines():
        if line.startswith("CASE "):
            kind, depth, count, at_ptt, final, held = map(int, line.split()[1:])
            bad += at_ptt != count or final != count or held != (kind == 0)
    summary.append(f"{label}: 255 cases, {bad} ordering/latest failures; {output.splitlines()[-1]}")
(results / "summary.txt").write_text("\n".join(summary) + "\n")
