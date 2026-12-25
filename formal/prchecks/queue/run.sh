#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
base=$(cd "$(dirname "$0")" && pwd)
repo=$(git rev-parse --show-toplevel)
python3 "$base/build.py" "$repo" "$base"
cd "$base"
lean --run Queue.lean > results/lean.txt
cat results/summary.txt results/lean.txt
