#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
out=$1
for layout in 0 1 2; do
  for dialog in {0..8}; do
    for direction in 0 1; do
      for save in 0 1; do
        if ((dialog >= 6 && (direction != 0 || save != 0))); then continue; fi
        f="$out/case-$layout-$direction-$dialog-$save.log"
        "$out/probe" "$layout" "$direction" "$dialog" "$save" >"$f" || { tail -18 "$f"; exit 1; }
      done
    done
  done
done
