#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
pin=$1
dest=$2
mkdir -p "$dest"
tree=$(mktemp -d "$dest/src.XXXXXXXX")
git -C ../../.. archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY |
  tar -x -C "$tree"
host="$tree/tests/host"
sed 's/^int main(/int original_operator_main(/' ../operator.c > "$host/operator.c"
cat probe.c >> "$host/operator.c"
flock /tmp/rf-build.lock nice make -j4 -s -C "$host" -f "$PWD/../host.mk" out/proof/operator
mv "$host/out/proof/operator" "$dest/probe"
rm -r -- "$tree"
