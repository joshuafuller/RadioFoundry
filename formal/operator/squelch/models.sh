#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cp Squelch.lean ../lean-toolchain "$1/"
cd "$1"
lean -DwarningAsError=true --run Squelch.lean > control.log || { head -15 control.log; exit 1; }
status=0
lean -DwarningAsError=true --run Squelch.lean fault > fault.log || status=$?
test "$status" = 1
grep 'checks=256 violations=0' control.log
grep 'checks=256 violations=255' fault.log
