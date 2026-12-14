#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cp Dialogs.lean ../lean-toolchain "$1/"
cd "$1"
lean -DwarningAsError=true --run Dialogs.lean >control.log || { head -15 control.log; exit 1; }
grep 'cases=72 violations=0' control.log
for variant in extra lost; do
  status=0
  lean -DwarningAsError=true --run Dialogs.lean "$variant" >"$variant.log" || status=$?
  test "$status" = 1
  grep 'cases=72 violations=36' "$variant.log"
done
