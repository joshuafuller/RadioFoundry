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
{
  echo '#define radio_req_dual sync_dual'
  echo '#define radio_req_channel_step sync_step'
  sed 's/^int main(/int original_operator_main(/' "$here/../operator.c"
  echo '#undef radio_req_dual'
  echo '#undef radio_req_channel_step'
  cat "$here/queue.inc"
  sed -n -e '/^#define RADIO_QUEUE_LEN/p' \
         -e '/^static bool send(/,/^}/p' -e '/^static void post(/,/^}/p' \
         -e '/^void radio_req_channel_step(/p' -e '/^static void post_pair(/,/^}/p' \
         -e '/^void radio_req_dual(/,/^}/p' "$out/src/core/radio/radio_task.c"
} > "$testdir/operator.c"
cat "$here/probe.c" >> "$testdir/operator.c"
flock /tmp/rf-build.lock nice make -s -j4 -C "$testdir" -f "$here/../host.mk" out/proof/operator
mv "$testdir/out/proof/operator" "$out/probe"
rm -r -- "$out/src"
