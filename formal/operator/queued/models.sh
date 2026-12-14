#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cp Queue.lean ../lean-toolchain "$1/"
cd "$1"
lean -DwarningAsError=true --run Queue.lean > control.log || { head -15 control.log; exit 1; }
status=0
lean -DwarningAsError=true --run Queue.lean fault > fault.log || status=$?
test "$status" = 1
grep 'cases=96 violations=0' control.log
grep 'cases=96 violations=8' fault.log
