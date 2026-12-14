#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/destination.XXXXXXXX")
echo "Results in $out"
cp Destination.lean ../lean-toolchain "$out/"
(cd "$out" && lean -DwarningAsError=true --run Destination.lean > oracle.txt)
bash build.sh "$out"
python3 compare.py "$out"
