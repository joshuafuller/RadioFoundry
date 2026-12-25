#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
out=$(cd "$(dirname "$0")" && pwd)
repo=$(git rev-parse --show-toplevel)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
base=$CHECK_MAIN
pr=$CHECK_PR
git -C "$repo" diff --exit-code "$base" "$pr" -- drivers/input/plugptt
git -C "$repo" diff --exit-code 2eab66fd09136876a81320e99cf3f962f223ba16 "$base" -- drivers/input/{sharedptt,plugptt}
git -C "$repo" archive "$pr" core/config.h drivers/input/{sharedptt,plugptt} | tar -xf -
git -C "$repo" show "$base:drivers/input/sharedptt/shared_ptt.c" > before.c
cp drivers/input/sharedptt/shared_ptt.c after.c
opts=(--unwind 3 --unwinding-assertions --slice-formula --trace --compact-trace -DSYMBOLIC)
for diag in 0 1; do
    flags=(-I. -Idrivers -Icore "-DCONFIG_DIAG=$diag")
    cc -std=c11 -O2 "${flags[@]}" "$out/harness.c" -o exercise
    ./exercise | tee "$out/native-$diag.log"
    "$CBMC" "${opts[@]}" "${flags[@]}" "$out/harness.c" > "$out/equivalence-$diag.log" || { grep ': FAILURE' "$out/equivalence-$diag.log"; exit 1; }
    tail -2 "$out/equivalence-$diag.log"
done
sed -i 's/s->data_releases++/s->data_releases=0/' after.c
rc=0
"$CBMC" "${opts[@]}" "${flags[@]}" "$out/harness.c" > "$out/mutation.log" || rc=$?
test "$rc" = 10
test "$(grep -c ': FAILURE' "$out/mutation.log")" = 1
grep 'after->data_releases==want: FAILURE' "$out/mutation.log"
