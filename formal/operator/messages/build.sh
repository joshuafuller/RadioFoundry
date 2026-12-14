#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
pin=2eab66fd09136876a81320e99cf3f962f223ba16
mkdir "$out/src"
git -C "$here/../../.." archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$out/src"
testdir="$out/src/tests/host"
# Additional entries in the synthetic contact table only.
sed -i '/{ "Local", 9, CONTACT_GROUP, 0 },/r '"$here/contacts.inc" "$testdir/radioCoreTest.c"
sed 's/^int main(/int original_operator_main(/' "$here/../operator.c" > "$testdir/operator.c"
cat "$here/probe.c" >> "$testdir/operator.c"
flock /tmp/rf-build.lock nice make -s -j4 -C "$testdir" -f "$here/../host.mk" out/proof/operator
mv "$testdir/out/proof/operator" "$out/probe"
rm -r -- "$out/src"
