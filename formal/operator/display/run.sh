#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/operator-display.XXXXXXXX")
echo "Results in $out"
cp Display.lean ../lean-toolchain "$out/"
(cd "$out" && lean -DwarningAsError=true --run Display.lean) | tee "$out/control.log"
set +e
(cd "$out" && lean -DwarningAsError=true --run Display.lean fault) > "$out/fault.log" 2>&1
status=$?
set -e
[[ $status == 1 ]]
grep -q 'display-model fault=true.*violations=[1-9]' "$out/fault.log"
bash build.sh "$out" > "$out/build.log" 2>&1 || { tail -40 "$out/build.log"; exit 1; }
"$out/probe" > "$out/host.log" 2>&1 || { tail -40 "$out/host.log"; exit 1; }
tail -3 "$out/host.log"
printf 'PASS: display Lean control, boundary mutation, pinned C; logs %s\n' "$out"
