#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
out=$(mktemp -d "${TMPDIR:-/tmp}/watch-entry.XXXXXXXX")
echo "Results in $out"
jar=${TLAJAR:-"$HOME/.local/share/tla/tla2tools.jar"}
cp Entry.lean ../../lean-toolchain "$out/"
(cd "$out"; lean -DwarningAsError=true --run Entry.lean) > "$out/oracle.txt"
model() {
  local fault=$1 expected=$2 dir="$out/$1" status=0
  mkdir "$dir"
  cp Silent.tla "$dir/"
  printf 'INIT Init\nNEXT Next\nCONSTANT Fault = "%s"\nINVARIANT Key MissingKey Reply\n' "$fault" > "$dir/run.cfg"
  (cd "$dir"; java -Xmx384m -XX:+UseParallelGC -cp "$jar" tlc2.TLC -workers 1 -seed 1 \
    -metadir states -config run.cfg Silent) > "$dir/tlc.log" 2>&1 || status=$?
  if [[ $expected == pass ]]; then
    [[ $status == 0 ]] && grep -q 'No error has been found' "$dir/tlc.log" || { cat "$dir/tlc.log"; exit 1; }
  else
    [[ $status != 0 ]] && grep -q "Invariant $expected is violated" "$dir/tlc.log" || { cat "$dir/tlc.log"; exit 1; }
  fi
  echo "TLC $fault ($expected)"
  grep 'distinct states found' "$dir/tlc.log" | tail -1
}
model control pass
model anyKey Key
model admissionHidesWarning MissingKey
model replyOnAdmission Reply
for rev in 8f7eabcccb6a5781485450b6b233072cdc2c7e7b 59fa5a156ec6c90590c719e1ed4d9cff326d6f4b; do
  echo "Testing $rev"
  tree="$out/$rev/src"
  mkdir -p "$tree"
  git -C ../../../.. archive "$rev" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY |
    tar -x -C "$tree"
  bash compile.sh "$tree"
  python3 check.py "$out/$rev" "$tree/tests/host/out/proof/entry" | tee "$out/$rev/summary.log"
  rm -r -- "$tree"
done
