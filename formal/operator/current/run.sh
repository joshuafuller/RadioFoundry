#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Current firmware only. Each trace starts its own synthetic radio.
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
case ${1:-} in
  slots) model=Slots ;;
  emergency) model=Emergency ;;
  *) echo "usage: $0 slots|emergency" >&2; exit 2 ;;
esac
pin=$(<../main.pin)
out=$(mktemp -d "${TMPDIR:-/tmp}/rf-$1.XXXXXXXX")
echo "Results in $out"
printf '%s\n' "$pin" > "$out/revision"
cp ../lean-toolchain "$model.lean" "$out/"
(cd "$out" && lean -DwarningAsError=true --run "$model.lean" > oracle.txt)
mkdir "$out/src"
git -C ../../.. archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY |
  tar -x -C "$out/src"
host="$out/src/tests/host"
sed 's/^int main(/int original_operator_main(/' ../operator.c > "$host/operator.c"
cat "$1.c" >> "$host/operator.c"
targets=(out/proof/operator)
if [[ $1 == emergency ]]; then
  cp attempts.c "$host/"
  targets+=(out/proof/attempts)
fi
flock /tmp/rf-build.lock nice make -s -j4 -C "$host" -f "$here/current.mk" "${targets[@]}"
for exe in "${targets[@]}"; do mv "$host/$exe" "$out/"; done
rm -r -- "$out/src"
python3 check.py "$out" "$1"
