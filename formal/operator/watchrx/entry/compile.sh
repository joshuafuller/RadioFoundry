#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
host="$1/tests/host"
{
  sed 's/^int main(/int original_operator_main(/' ../../operator.c
  sed 's/^int main(/int original_watchrx_main(/' ../probe.c
  cat entry.c
} > "$host/operator.c"
flock /tmp/rf-build.lock nice make -s -j4 -C "$host" -f "$PWD/entry.mk" out/proof/entry
