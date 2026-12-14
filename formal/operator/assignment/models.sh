#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cp Assignment.lean ../lean-toolchain "$1/"
cd "$1"
lean -DwarningAsError=true --run Assignment.lean > control.log || { head -20 control.log; exit 1; }
status=0
lean -DwarningAsError=true --run Assignment.lean fault > fault.log || status=$?
test "$status" = 1
grep 'cases=12 violations=0' control.log
grep 'cases=12 violations=6' fault.log
