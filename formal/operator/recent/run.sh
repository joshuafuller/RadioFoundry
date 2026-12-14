#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/recent.XXXXXXXX")
echo "Results in $out"
bash models.sh "$out"
bash build.sh "$out" > "$out/build.log" 2>&1 || { tail -20 "$out/build.log"; exit 1; }
for l in 0 1; do
  for m in {0..11}; do
    for w in 0 10; do
      "$out/probe" "$l" "$m" "$w" >"$out/case-$l-$m-$w.log"
    done
  done
done
python3 check.py "$out" | tee "$out/results.log"
