#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$here/evidence"
python3 "$here/extract.py" "$tmp" > "$here/evidence/provenance.log"
"$CBMC" --version >> "$here/evidence/provenance.log"
cc --version | head -1 >> "$here/evidence/provenance.log"
sha256sum "$tmp/"*.inc "$here/model.c" >> "$here/evidence/provenance.log"
formal() {
    (ulimit -v 2000000; timeout 90 "$CBMC" "$here/model.c" -I "$tmp" -DFORMAL \
        --function proof --bounds-check --pointer-check --signed-overflow-check \
        --unwinding-assertions --trace) > "$here/evidence/$1.log" 2>&1
}
for name in pr parent main; do
    cp "$tmp/$name.inc" "$tmp/selected.inc"
    cc -std=gnu11 -O2 -Wall -Wextra "$here/model.c" -I "$tmp" -o "$tmp/native"
    "$tmp/native" > "$tmp/$name.csv"
    cp "$tmp/$name.csv" "$here/evidence/$name.csv"
    cp "$tmp/$name.boards" "$here/evidence/$name.boards"
    if [[ $name == pr ]]; then
        formal pr-positive
    else
        if formal "$name-negative"; then
            echo "FAIL: $name escaped sensitivity check" >&2; exit 1
        fi
        grep -q 'VERIFICATION FAILED' "$here/evidence/$name-negative.log"
    fi
done
# A one-boundary regression in the real extracted getter must be detected.
sed 's/brightness >= 10/brightness > 10/' "$tmp/pr.inc" > "$tmp/selected.inc"
if formal getter-boundary-negative; then
    echo 'FAIL: boundary mutant escaped' >&2; exit 1
fi
grep -q 'VERIFICATION FAILED' "$here/evidence/getter-boundary-negative.log"
python3 "$here/replay.py" "$tmp" | tee "$here/evidence/native.log"
printf '%s\n' 'PASS: PR universal brightness proof; parent, main and boundary-mutant sensitivity checks rejected' | tee "$here/evidence/result.log"
