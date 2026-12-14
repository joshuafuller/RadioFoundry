#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/watchrx.XXXXXXXX")
echo "Results in $out"
jar=${TLAJAR:-"$HOME/.local/share/tla/tla2tools.jar"}
cp WatchRx.lean ../lean-toolchain "$out/"
(cd "$out"; lean -DwarningAsError=true --run WatchRx.lean) > "$out/oracle.txt"
test "$(sort -u "$out/oracle.txt" | wc -l)" -eq 108
model() {
  local fault=$1 expected=$2 dir="$out/$1" status=0
  mkdir "$dir"
  cp WatchRx.tla "$dir/"
  printf 'INIT Init\nNEXT Next\nCONSTANT Fault = "%s"\nINVARIANT Filter Recovery\n' "$fault" > "$dir/run.cfg"
  (cd "$dir"; java -Xmx384m -XX:+UseParallelGC -cp "$jar" tlc2.TLC -workers 1 -seed 1 \
    -metadir states -config run.cfg WatchRx) > "$dir/tlc.log" 2>&1 || status=$?
  if [[ $expected == pass ]]; then
    [[ $status == 0 ]] && grep -q 'No error has been found' "$dir/tlc.log" || { cat "$dir/tlc.log"; exit 1; }
  else
    [[ $status != 0 ]] && grep -q "Invariant $expected is violated" "$dir/tlc.log" || { cat "$dir/tlc.log"; exit 1; }
  fi
  echo "TLC $fault ($expected)"
  grep 'distinct states found' "$dir/tlc.log" | tail -1
}
model control pass
model ignoreList Filter
model followSelection Filter
model anyKey Recovery

replay() {
  local rev=$1 dir="$out/$1" failed=0 cases=0
  echo "Testing $rev"
  bash build.sh "$rev" "$dir"
  while read -r mode group monitor kind accepted play; do
    "$dir/probe" "$mode" "$group" "$monitor" "$kind" "$accepted" "$play" >> "$dir/host.log" || ((++failed))
    ((++cases))
  done < "$out/oracle.txt"
  echo "cases=$cases failed=$failed"
  if (( failed || cases != 108 )); then
    grep -B1 'FAIL' "$dir/host.log" | head -30 || true
    exit 1
  fi
  grep 'group=0 monitor=0 kind=1 ' "$dir/host.log"
}
replay 8f7eabcccb6a5781485450b6b233072cdc2c7e7b
replay 0a3e13537553f856169f91c2b4484d56bccecc63
