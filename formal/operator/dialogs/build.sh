#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
pin=2eab66fd09136876a81320e99cf3f962f223ba16
mkdir "$out/src"
git -C "$here/../../.." archive "$pin" -- boards/dm1701 boards/dm32 boards/dm36 boards/uv380_family boards/db25d AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$out/src"
testdir="$out/src/tests/host"
python3 "$here/maps.py" "$out/src" > "$testdir/keys.inc"
sed -i '/{ "Local", 9, CONTACT_GROUP, 0 },/a\	{ "Region", 3100, CONTACT_GROUP, 0 },' "$testdir/radioCoreTest.c"
sed 's/out->contacts\[2\]=2/out->contacts[2]=4/; s/^int main(/int original_operator_main(/' "$here/../operator.c" > "$testdir/operator.c"
cat "$here/probe.c" >> "$testdir/operator.c"
flock /tmp/rf-build.lock nice make -s -j4 -C "$testdir" -f "$here/../host.mk" out/proof/operator
mv "$testdir/out/proof/operator" "$out/probe"
rm -r -- "$out/src"
