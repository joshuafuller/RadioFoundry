#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
repo=$(git rev-parse --show-toplevel)
pin=2eab66fd09136876a81320e99cf3f962f223ba16
out=$(mktemp -d /tmp/operator-navigation.XXXXXXXX)
echo "Results in $out"
python3 "$here/check.py" "$out"
mkdir "$out/src"
git -C "$repo" archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$out/src"
python3 - "$here" "$out/src/tests/host/operator.c" <<'PY'
from pathlib import Path
import sys
here = Path(sys.argv[1])
base = (here.parent / 'operator.c').read_text()
assert base.count('int main(int argc,char **argv)') == 1
Path(sys.argv[2]).write_text(base.replace('int main(int argc,char **argv)', 'int operator_original_main(int argc,char **argv)') + '\n' + (here / 'replay.c').read_text())
PY
flock /tmp/rf-build.lock nice make -s -j4 -C "$out/src/tests/host" -f "$here/../host.mk" out/proof/operator
for layout in 0 1; do
  for finish in 0 1; do
    "$out/src/tests/host/out/proof/operator" "$layout" "$finish" > "$out/replay-$layout-$finish.log"
    tail -1 "$out/replay-$layout-$finish.log"
  done
done
rm -r "$out/src"
echo "PASS: TLC control, deliberate faults, four actual-C replays"
