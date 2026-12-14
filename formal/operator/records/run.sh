#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source_repo=${RF_SOURCE_REPO:-$(git -C "$here" rev-parse --show-toplevel)}
pin=2eab66fd09136876a81320e99cf3f962f223ba16
out=$(mktemp -d "${TMPDIR:-/tmp}/records.XXXXXXXX")
echo "Results in $out"
cp "$here/Records.lean" "$here/../lean-toolchain" "$out/"
(cd "$out"; lean -DwarningAsError=true --run Records.lean) | tee "$out/control.log"
set +e
(cd "$out"; lean -DwarningAsError=true --run Records.lean fault) > "$out/fault.log" 2>&1
status=$?
set -e
cat "$out/fault.log"
[[ $status == 1 ]]
grep -q 'records-model fault=true.*violations=[1-9]' "$out/fault.log"
mkdir "$out/src"
git -C "$source_repo" archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$out/src"
sed 's/^int main(/int original_operator_main(/' "$here/../operator.c" > "$out/src/tests/host/operator.c"
cat "$here/probe.c" >> "$out/src/tests/host/operator.c"
flock /tmp/rf-build.lock nice make -s -j4 -C "$out/src/tests/host" -f "$here/../host.mk" out/proof/operator > "$out/build.log" 2>&1 || { tail -50 "$out/build.log"; exit 1; }
for layout in 0 1; do
 for fresh in 0 1; do
  for fail in 0 1; do
   for schedule in 0 1 2; do
    "$out/src/tests/host/out/proof/operator" "$layout" "$fresh" "$fail" "$schedule" > "$out/case-$layout-$fresh-$fail-$schedule.log" || { cat "$out/case-$layout-$fresh-$fail-$schedule.log"; exit 1; }
   done
  done
 done
 for cancel in 3 4; do
  "$out/src/tests/host/out/proof/operator" "$layout" 0 0 "$cancel" > "$out/cancel-$layout-$cancel.log" || { cat "$out/cancel-$layout-$cancel.log"; exit 1; }
 done
done
bash "$here/retry.sh" "$out"
printf 'PASS: Lean control, detected deliberate fault, 24 record schedules and four cancel traces (%s)\n' "$pin"
rm -r "$out/src"
