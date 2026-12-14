#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
out=$1
for layout in 0 1; do
  for dual in 0 1; do
    for delivery in 0 1 2 3; do
      for amount in 0 1 -1 3 8 9 -9 15 16 -16 17 -17; do
        f="$out/case-$layout-$dual-$delivery-$amount.log"
        "$out/probe" "$layout" "$dual" "$delivery" "$amount" >"$f" || { tail -16 "$f"; exit 1; }
      done
    done
  done
done
