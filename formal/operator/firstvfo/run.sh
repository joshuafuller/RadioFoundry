#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/firstvfo.XXXXXXXX")
echo "Results in $out"
bash models.sh "$out"
bash host.sh "$out" >"$out/build.log" 2>&1 || { head -25 "$out/build.log"; exit 1; }
python3 check.py "$out" | tee "$out/results.log"
