#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/scan.XXXXXXXX")
echo "Results in $out"
cp Scan.lean ../lean-toolchain "$out/"
(cd "$out" && lean -DwarningAsError=true --run Scan.lean) | tee "$out/control.log"
set +e
(cd "$out" && lean -DwarningAsError=true --run Scan.lean fault) > "$out/fault.log" 2>&1
status=$?
set -e
[[ $status == 1 ]]
grep -q 'scan-model fault=true.*violations=[1-9]' "$out/fault.log"
bash build.sh "$out" > "$out/build.log" 2>&1
"$out/probe" > "$out/host.log" 2>&1 || { tail -50 "$out/host.log"; exit 1; }
tail -3 "$out/host.log"
printf 'PASS: scan model control, stale reply fault, pinned C replay; logs %s\n' "$out"
