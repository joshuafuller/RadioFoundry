#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
ulimit -v 2621440
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git rev-parse --show-toplevel)
mkdir -p "$here/evidence"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
main=$CHECK_MAIN
pr=$CHECK_PR
base=$(git merge-base "$main" "$pr")
printf 'main=%s\npr=%s\nbase=%s\n' "$(git rev-parse "$main")" "$(git rev-parse "$pr")" "$base" > "$here/evidence/revisions.txt"
for rev in main base pr; do
    mkdir "$tmp/$rev"
    ref=$main
    [[ $rev != base ]] || ref=$base
    [[ $rev != pr ]] || ref=$pr
    git archive "$ref" core hal | tar -x -C "$tmp/$rev"
    flags=(-DCONFIG_P25=1 -DCONFIG_P25_TRUNK=1 -DCONFIG_P25_PHASE2=0)
    [[ $rev != pr ]] || flags+=(-DREV_PR)
    gcc -std=c11 -O1 -ffunction-sections -fdata-sections -I"$tmp/$rev/core" "${flags[@]}" "$here/harness.c" "$tmp/$rev/core/p25/p25_tsbk.c" -Wl,--gc-sections -o "$tmp/$rev/check"
    status=0
    "$tmp/$rev/check" > "$here/evidence/native-$rev.txt" || status=$?
    if [[ $rev == pr ]]; then
        [[ $status == 0 ]]
    else
        [[ $status == 1 ]]
        grep -q '^failure_mask=0x3c0$' "$here/evidence/native-$rev.txt"
    fi
done
"$CBMC" --version > "$here/evidence/cbmc-version.txt"
"$CBMC" -DFORMAL -DCONFIG_P25=1 -DCONFIG_P25_TRUNK=1 -DCONFIG_P25_PHASE2=0 -DREV_PR -I "$tmp/pr/core" "$here/harness.c" "$tmp/pr/core/p25/p25_tsbk.c" --function main --unwind 17 --unwinding-assertions --bounds-check --pointer-check --trace > "$here/evidence/formal-pr.txt" 2>&1
# A forced rejection of the configured RX-list group must break the contract.
python3 - "$tmp/pr/core/p25/p25_follow.c" <<'PY'
import pathlib,sys
p=pathlib.Path(sys.argv[1]); s=p.read_text(); old='if (c->groups[i] == tg)\n\t\t\treturn true;'; assert s.count(old)==1
p.write_text(s.replace(old,old.replace('return true','return false')))
PY
status=0
"$CBMC" -DFORMAL -DCONFIG_P25=1 -DCONFIG_P25_TRUNK=1 -DCONFIG_P25_PHASE2=0 -DREV_PR -I "$tmp/pr/core" "$here/harness.c" "$tmp/pr/core/p25/p25_tsbk.c" --function main --unwind 17 --unwinding-assertions --bounds-check --pointer-check --trace > "$here/evidence/formal-mutant.txt" 2>&1 || status=$?
[[ $status == 10 ]]
grep -q 'VERIFICATION FAILED' "$here/evidence/formal-mutant.txt"
printf 'PASS: native main/base expected failures; PR native and symbolic contracts; RX-list negative control rejected.\n'
