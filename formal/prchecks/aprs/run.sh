#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
P=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
exec > >(tee "$P/run.log") 2>&1
AFTER=99912142af19db4d64773d91c89445ae29eacb45
BEFORE=d7e27d9a07eb6134337a75164fc115967e64aca7
printf 'APRS #2179 after=%s before=%s\n' "$AFTER" "$BEFORE"
for rev in after before; do
    mkdir "$T/$rev"
    hash=$AFTER; [[ $rev == before ]] && hash=$BEFORE
    git archive "$hash" LICENSE AUTHORS core hal | tar -x -C "$T/$rev"
    python3 "$P/extract.py" "$T/$rev" "$T/$rev"
    flags=(); [[ $rev == before ]] && flags=(-DBEFORE)
    cc -std=c11 -Wall -Wextra -Werror -DCONFIG_APRS=1 -DCONFIG_APRS_AFSK=1 -DCONFIG_APRS_RX=1 "${flags[@]}" -I"$T/$rev/core" -I"$T/$rev/hal" -I"$T/$rev" "$P/replay.c" -o "$T/$rev/replay"
    "$T/$rev/replay" > "$P/native-$rev.log"
done
"$CBMC" "$P/proof.c" -I "$T/after/core" -I "$T/after" --unwind 18 --unwinding-assertions --bounds-check --pointer-check > "$P/proof.log" 2>&1
grep -q 'VERIFICATION SUCCESSFUL' "$P/proof.log"
set +e
"$CBMC" "$P/proof.c" -I "$T/before/core" -I "$T/before" --unwind 18 --unwinding-assertions --bounds-check --pointer-check --trace > "$P/before-failure.log" 2>&1
status=$?
set -e
[[ $status == 10 ]]
grep -q 'VERIFICATION FAILED' "$P/before-failure.log"
grep -q 'p.ack || p.rej' "$P/before-failure.log"
cat "$P/native-after.log" "$P/native-before.log"
printf 'PASS: bounded production parser proof; pre-fix grammar counterexample; native downstream comparison\n'
