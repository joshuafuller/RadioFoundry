#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cp FirstVfo.lean ../lean-toolchain "$1/"
cd "$1"
lean -DwarningAsError=true --run FirstVfo.lean >control.log || { head -15 control.log; exit 1; }
grep 'cases=8 phase=0 unannounced=0' control.log
status=0
lean -DwarningAsError=true --run FirstVfo.lean fault >fault.log || status=$?
test "$status" = 1
grep 'cases=8 phase=2 unannounced=1' fault.log
