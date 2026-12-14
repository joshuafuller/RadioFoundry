#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
pin=2eab66fd09136876a81320e99cf3f962f223ba16
mkdir "$out/src"
git -C "$here/../../.." archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$out/src"
testdir="$out/src/tests/host"
sed 's/^int main(/int original_operator_main(/' "$here/../operator.c" >"$testdir/operator.c"
cat "$here/probe.c" >>"$testdir/operator.c"
flock /tmp/rf-build.lock nice make -s -j4 -C "$testdir" -f "$here/../host.mk" out/proof/operator
for m in 0 1; do
  for seed in 0 1; do
    for at in 0 1; do
      for early in 0 1; do
        f="$out/case-$m-$seed-$at-$early.log"
        "$testdir/out/proof/operator" "$m" "$seed" "$at" "$early" > "$f" || { tail -20 "$f"; exit 1; }
      done
    done
  done
done
rm -r -- "$out/src"
