#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/watch.XXXXXXXX")
echo "Results in $out"
cp Watch.lean ../lean-toolchain "$out/"
(cd "$out"; lean -DwarningAsError=true --run Watch.lean) | tee "$out/control.log"
set +e
(cd "$out"; lean -DwarningAsError=true --run Watch.lean fault) > "$out/fault.log" 2>&1
status=$?
set -e
cat "$out/fault.log"
test "$status" = 1
grep -q 'cases=8 violations=4' "$out/fault.log"
bash build.sh "$out"
for mono in 0 1; do
 for tb in 0 1; do
  for rx in 0 1; do
   for op in 0 1 2; do
    "$out/probe" "$mono" "$tb" "$rx" "$op" > "$out/case-$mono$tb$rx$op.log"
   done
  done
 done
done
python3 check.py "$out"
echo "PASS: watch rule, effective negative control, pinned C ownership matrix"
