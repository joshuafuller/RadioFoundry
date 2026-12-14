#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/ownership.XXXXXXXX")
echo "Results in $out"
cp Ownership.lean ../lean-toolchain "$out/"
(cd "$out"; lean -DwarningAsError=true --run Ownership.lean) > "$out/control.log" || { cat "$out/control.log"; exit 1; }
status=0
(cd "$out"; lean -DwarningAsError=true --run Ownership.lean fault) > "$out/fault.log" || status=$?
test "$status" = 1
grep -q 'cases=26 violations=8' "$out/fault.log"
bash build.sh "$out" > "$out/build.log" 2>&1 || { tail -30 "$out/build.log"; exit 1; }
for m in {0..12}; do
  for g in 0 1; do
    "$out/probe" "$m" "$g" > "$out/case-$m$g.log"
  done
done
python3 check.py "$out"
