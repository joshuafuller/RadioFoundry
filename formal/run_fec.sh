#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Lean model of TS 102 361-1 Annex B vs the C code: builds both, diffs every vector. Exit 0 = they agree.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=${OUT:-build/formal}
mkdir -p "$OUT"
PATH=$HOME/.elan/bin:$PATH
(cd formal/lean && lake build -q dmrfec >/dev/null && lake exe dmrfec) > "$OUT/lean.txt"
grep -v ' unsupported$' "$OUT/lean.txt" > /dev/null
cc -std=c11 -O1 -Icore -Ihal -Iinclude -I. -o "$OUT/fec_vectors" formal/harness/fec_vectors.c \
	core/dmr/fec/dmrFec.c core/dmr/fec/dmrCach.c core/dmr/call/dmr_lc.c ${EXTRA_SRC:-} 2> "$OUT/cc.log" || { cat "$OUT/cc.log"; exit 2; }
"$OUT/fec_vectors" < "$OUT/lean.txt" > "$OUT/c.txt"
grep -v ' unsupported$' "$OUT/c.txt" | awk '{print $1}' | sort | uniq -c > "$OUT/coverage.txt"
if diff <(grep -v unsupported "$OUT/c.txt") <(grep -Ff <(grep -v unsupported "$OUT/c.txt" | awk '{print $1" "$2" "}') "$OUT/lean.txt") > "$OUT/diff.txt"; then
	echo "agree: $(grep -vc unsupported "$OUT/c.txt") vectors"; cat "$OUT/coverage.txt"
else
	echo "DISAGREE: $(grep -c '^<' "$OUT/diff.txt") vectors"; head -20 "$OUT/diff.txt"; exit 1
fi
