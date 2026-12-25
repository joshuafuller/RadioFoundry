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
git -C "$repo" show "$pr:tests/host/spiNorTest.c" | sed -n '1,/^static const spi_bus_t bus/p; /^static spi_nor_t board_nor/,/^static void test_store_16mb(void)/{ /^static void test_store_16mb(void)/!p; }' > model.h
for ref in d1132df5f7e2b7a55aa9e672cab3655ef8d3603d "$CHECK_MAIN" "$pr"; do
    echo "$ref"
    mkdir "$ref"
    git -C "$repo" archive "$ref" core hal drivers | tar -xf - -C "$ref"
    file="$ref/core/storage/storage.c"
    sed -n '/^#define J_MAGIC/,/^#define CHUNK/p; /^static void put32(/,/^}/p; /^static uint32_t get32(/,/^}/p' "$file" > "$ref/layout.h"
    sed -n '/^static void replay(void)/,/^}/p' "$file" > "$ref/replay.h"
    for header in layout.h replay.h; do
        if [[ -f $header ]]; then cmp "$header" "$ref/$header"; else cp "$ref/$header" .; fi
    done
    cc -std=gnu11 -O2 -I. -I"$ref/core" -I"$ref/hal" -I"$ref/drivers" "$out/native.c" "$ref/drivers/flash/spi_nor/spi_nor.c" "$ref/core/storage/storage.c" "$ref/core/settings/settings.c" -o replay
    ./replay
done | tee "$out/native.log"
opts=(-I. --unwind 4 --unwinding-assertions --slice-formula --trace --compact-trace)
"$CBMC" "$out/proof.c" "${opts[@]}" > "$out/classification.log"
rc=0
"$CBMC" "$out/proof.c" -DDESIRED "${opts[@]}" > "$out/counterexample.log" || rc=$?
test "$rc" = 10
test "$(grep -c ': FAILURE' "$out/counterexample.log")" = 1
grep 'replay retains recoverability across one transient fault: FAILURE' "$out/counterexample.log"
