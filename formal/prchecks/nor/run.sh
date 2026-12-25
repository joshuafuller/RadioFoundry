#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
out=$(cd "$(dirname "$0")" && pwd)
repo=$(git rev-parse --show-toplevel)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
pr=$CHECK_PR
git -C "$repo" show "$pr:tests/host/spiNorTest.c" | sed -n '1,/^static const spi_bus_t bus/p' > chip.h
flags=(-I.. -Icore -Ihal -Idrivers)
for ref in "$CHECK_MAIN" "$pr"; do
    echo "$ref"
    mkdir "$ref"; cd "$ref"
    git -C "$repo" archive "$ref" core hal drivers | tar -xf -
    extra=()
    if [[ $ref == "$pr" ]]; then extra=(-DPR); fi
    cc -std=gnu11 -O2 "${flags[@]}" "${extra[@]}" "$out/native.c" drivers/flash/spi_nor/spi_nor.c -o host
    ./host
    cd ..
done | tee "$out/native.log"
cd "$pr"
opts=(--unwind 14 --unwinding-assertions --slice-formula --trace --compact-trace --object-bits 11)
"$CBMC" "${flags[@]}" "$out/proof.c" "${opts[@]}" > "$out/proven.log" || { grep ': FAILURE' "$out/proven.log" | head; exit 1; }
rc=0
"$CBMC" "${flags[@]}" "$out/proof.c" -DDESIRED "${opts[@]}" > "$out/counterexample.log" || rc=$?
test "$rc" = 10
test "$(grep -c ': FAILURE' "$out/counterexample.log")" = 1
grep 'ignored flash operations cannot report success: FAILURE' "$out/counterexample.log"
