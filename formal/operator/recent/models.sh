#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cp Recent.lean ../lean-toolchain "$1/"
cd "$1"
lean -DwarningAsError=true --run Recent.lean > control.log || { cat control.log; exit 1; }
status=0
lean -DwarningAsError=true --run Recent.lean fault > fault.log || status=$?
test "$status" = 1
grep 'checks=24 violations=0' control.log
grep 'checks=24 violations=13' fault.log
