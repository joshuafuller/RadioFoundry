#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
repo=$(pwd)
ref=$CHECK_PR
test -x "$CBMC"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/src" "$here/evidence"
git archive "$ref" boards/d578uv/pa_gate.h boards/d578uv/radio_d578uv.c core/radio/apc_ramp.h |
    tar -x -C "$tmp/src"
python3 "$here/extract.py" "$tmp/src/boards/d578uv/radio_d578uv.c" "$tmp/src/board_glue.inc"
{
    printf 'REF %s\n' "$ref"
    git rev-parse "$ref"
    "$CBMC" --version
    sha256sum "$tmp/src/boards/d578uv/pa_gate.h" "$tmp/src/core/radio/apc_ramp.h" "$tmp/src/board_glue.inc"
} > "$here/evidence/provenance.txt"
incs=(-I "$tmp/src/boards/d578uv" -I "$tmp/src/core" -I "$tmp/src")
cc -std=c11 -O2 -Wall -Wextra -Wno-unused-variable "${incs[@]}" "$here/native.c" -o "$tmp/native"
"$tmp/native" > "$here/evidence/native.log" 2>&1
formal() {
    # A hard virtual memory ceiling below 3 GB, and a separate wall clock ceiling.
    (ulimit -v 2800000; timeout 180 "$CBMC" "$here/proof.c" "${incs[@]}" \
        --function "$1" --bounds-check --pointer-check --div-by-zero-check \
        --unsigned-overflow-check --unwind 45 --unwinding-assertions) > "$2" 2>&1
}
formal proof_transition "$here/evidence/transition.log"
formal proof_ramp "$here/evidence/ramp.log"
# Negative control 1: remove both keyed guards in the archived gate only.
cp "$tmp/src/boards/d578uv/pa_gate.h" "$tmp/gate.good"
sed 's/if (!keyed) {/if (false) {/' "$tmp/gate.good" > "$tmp/src/boards/d578uv/pa_gate.h"
if formal proof_transition "$here/evidence/negative-key-guard.log"; then
    echo 'FAIL: missing keyed guards escaped the proof' >&2; exit 1
else
    grep -q 'VERIFICATION FAILED' "$here/evidence/negative-key-guard.log"
fi
cp "$tmp/gate.good" "$tmp/src/boards/d578uv/pa_gate.h"
# Negative control 2: an early off delay must fail the independently fixed timing contract.
sed 's/4500u/3500u/' "$tmp/gate.good" > "$tmp/src/boards/d578uv/pa_gate.h"
cc -std=c11 -O2 "${incs[@]}" "$here/native.c" -o "$tmp/negative-timing"
ulimit -c 0
if "$tmp/negative-timing" > "$here/evidence/negative-timing.log" 2>&1; then
    echo 'FAIL: early ramp-down escaped the timing test' >&2; exit 1
else
    grep -q 'Assertion' "$here/evidence/negative-timing.log"
fi
cp "$tmp/gate.good" "$tmp/src/boards/d578uv/pa_gate.h"
# Negative control 3: an APC full-scale endpoint error must fail the real-C proof.
cp "$tmp/src/core/radio/apc_ramp.h" "$tmp/ramp.good"
sed 's/return target;/return target == 0 ? 0 : target - 1;/' "$tmp/ramp.good" > "$tmp/src/core/radio/apc_ramp.h"
if formal proof_ramp "$here/evidence/negative-endpoint.log"; then
    echo 'FAIL: full-scale endpoint error escaped the proof' >&2; exit 1
else
    grep -q 'VERIFICATION FAILED' "$here/evidence/negative-endpoint.log"
fi
cat "$here/evidence/native.log"
printf '%s\n' 'PASS: CBMC transition closure and DAC ramp proofs; all three negative controls rejected'
