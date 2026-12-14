#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
source_repo=${RF_SOURCE_REPO:-$(git rev-parse --show-toplevel)}
pin=2eab66fd09136876a81320e99cf3f962f223ba16
out=$(mktemp -d "${TMPDIR:-/tmp}/selection.XXXXXXXX")
echo "Results in $out"
cp Selection.lean ../lean-toolchain "$out/"
(cd "$out"; lean -DwarningAsError=true --run Selection.lean) | tee "$out/control.log"
set +e
(cd "$out"; lean -DwarningAsError=true --run Selection.lean fault) > "$out/fault.log" 2>&1
status=$?
set -e
cat "$out/fault.log"
[[ $status == 1 ]]
grep -q 'selection-model fault=true.*violations=[1-9]' "$out/fault.log"
mkdir "$out/src"
git -C "$source_repo" archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$out/src"
sed 's/^int main(/int original_operator_main(/' ../operator.c > "$out/src/tests/host/operator.c"
# The existing host.mk still builds operator.c; include its unmodified harness under another name.
mv "$out/src/tests/host/operator.c" "$out/src/tests/host/operator-base.c"
sed 's/#include "operator.c"/#include "operator-base.c"/' selection.c > "$out/src/tests/host/operator.c"
flock /tmp/rf-build.lock nice make -s -j4 -C "$out/src/tests/host" -f "$here/../host.mk" out/proof/operator
for final in 0 1; do
 "$out/src/tests/host/out/proof/operator" "$final" | tee "$out/host-$final.log"
done
printf 'PASS: control, deliberate model fault, memory and VFO incoming-activity replays (%s)\n' "$pin"
rm -r "$out/src"
