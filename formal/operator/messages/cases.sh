#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
out=$1
for l in 0 1; do
  for op in {0..9}; do
    if ((op < 5)); then inputs="0 1 2 3"
    elif ((op == 8)); then inputs="0"
    elif ((op == 9)); then inputs="3 4"
    else inputs="0 1 3 4"; fi
    for r in $inputs; do
      file="$out/case-$l-$r-$op.log"
      "$out/probe" "$l" "$r" "$op" > "$file" || { tail -18 "$file"; exit 1; }
    done
  done
done
