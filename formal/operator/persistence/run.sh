#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$here" rev-parse --show-toplevel)
pin=2eab66fd09136876a81320e99cf3f962f223ba16
out=$(mktemp -d "${TMPDIR:-/tmp}/rf-persistence.XXXXXXXX")
printf 'Results: %s\nPinned C: %s\n' "$out" "$pin"
cp "$here/Rules.lean" "$out/"
cp "$here/../lean-toolchain" "$out/"
(cd "$out" && lean -DwarningAsError=true --run Rules.lean) > "$out/oracle.txt"
mkdir "$out/src"
git -C "$repo" archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$out/src"
sed 's/^int main(int argc,char \*\*argv)/int original_operator_main(int argc,char **argv)/' "$here/../operator.c" > "$out/src/tests/host/operator.c"
cp "$here/fixture.c" "$out/src/tests/host/persistence.c"
sed 's/operator: operator.c/operator: persistence.c/; s/ -o $@ operator.c/ -o $@ persistence.c/' "$here/../host.mk" > "$out/host.mk"
flock /tmp/rf-build.lock nice make -s -j4 -C "$out/src/tests/host" -f "$out/host.mk" out/proof/operator > "$out/build.log" 2>&1 || { tail -60 "$out/build.log"; exit 1; }
while read -r vfo edit boundary stored active; do
 "$out/src/tests/host/out/proof/operator" "$vfo" "$edit" "$boundary" "$stored" "$active"
done < "$out/oracle.txt" | tee "$out/host.log"
"$out/src/tests/host/out/proof/operator" keywrite "$out/quickkeys.bin" | tee -a "$out/host.log"
"$out/src/tests/host/out/proof/operator" keyread "$out/quickkeys.bin" | tee -a "$out/host.log"
echo 'PASS: Lean laws and mutation witness; pinned C restart, save boundaries, DMR acceptance and key action'
