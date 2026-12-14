#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
here="${1:-$src/..}"
pin=2eab66fd09136876a81320e99cf3f962f223ba16
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
git -C "$here/../.." archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$work"
sed 's/^int main(int argc/int operator_main(int argc/' "$here/operator.c" > "$work/tests/host/operator.c"
cat "$src/isolate.c" >> "$work/tests/host/operator.c"
sed 's/--wrap=gfx_text/--wrap=radio_req_dmr_target_clear,--wrap=gfx_text/' "$here/host.mk" > "$work/isolate.mk"
flock /tmp/rf-build.lock nice make -s -j4 -C "$work/tests/host" -f "$work/isolate.mk" out/proof/operator
cd "$work/tests/host"
for cross in 0 1; do
  for clear in 0 1; do
    for notify in 0 1; do
      out/proof/operator "$cross" "$clear" "$notify"
    done
  done
done
