#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/admission.XXXXXXXX")
echo "Results in $out"
cp Admission.lean ../lean-toolchain "$out/"
(cd "$out" && lean -DwarningAsError=true --run Admission.lean > oracle.txt)
bash build.sh "$out"
python3 check.py "$out"
