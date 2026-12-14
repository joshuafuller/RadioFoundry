#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cp Recipient.lean ../lean-toolchain "$1/"
cd "$1"
lean -DwarningAsError=true --run Recipient.lean >control.log || { cat control.log; exit 1; }
for fault in name cache; do
  status=0
  lean -DwarningAsError=true --run Recipient.lean "$fault" >"$fault.log" || status=$?
  test "$status" = 1
done
grep 'checks=35 violations=0' control.log
grep 'checks=35 violations=8' name.log
grep 'checks=35 violations=1' cache.log
