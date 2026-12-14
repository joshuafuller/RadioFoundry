#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/escape.XXXXXXXX")
echo "Results in $out"
cp Escape.lean ../lean-toolchain "$out/"
(cd "$out" && lean -DwarningAsError=true --run Escape.lean) | tee "$out/control.log"
set +e
(cd "$out" && lean -DwarningAsError=true --run Escape.lean fault) > "$out/fault.log" 2>&1
status=$?
set -e
[[ $status == 1 ]]
grep -q 'fault=true.*violations=[1-9]' "$out/fault.log"
bash build.sh "$out" > "$out/build.log" 2>&1 || { tail -25 "$out/build.log"; exit 1; }
for mono in 0 1; do
 "$out/probe" "$mono" > "$out/layout-$mono.log" 2>&1 || { tail -20 "$out/layout-$mono.log"; exit 1; }
 tail -1 "$out/layout-$mono.log"
done
echo "PASS model control, long Back mutation rejected, pinned C menu replay; logs $out"
