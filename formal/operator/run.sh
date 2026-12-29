#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Bring the checks to the requested C snapshot without changing the checkout.
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
mode=${1:-all}
case "$mode" in
  models|main|base|1844|1845|1846|all) ;;
  *) echo "usage: $0 [models|main|base|1844|1845|1846|all]" >&2; exit 2 ;;
esac
out=$(mktemp -d "${TMPDIR:-/tmp}/operator.XXXXXXXX")
echo "Results in $out"
mkdir "$out/lean"
cp Rules.lean Check.lean lean-toolchain "$out/lean/"
(
  cd "$out/lean"
  lean -o Rules.olean Rules.lean
  LEAN_PATH=. lean -DwarningAsError=true --run Check.lean > ../oracle.txt
)
if [[ $mode == models || $mode == all ]]; then
  python3 modelcheck.py "$out" | tee "$out/models.log"
fi
check_host() {
  local profile=$1 pin=$2 dest="$out/$1" tree="$out/src-$1"
  if ! git cat-file -e "$pin^{commit}" 2>/dev/null; then
    echo "Missing $pin for $profile. Fetch the pinned objects as shown in README.md." >&2
    exit 2
  fi
  echo "$profile $pin"
  mkdir "$dest" "$tree"
  printf '%s\n' "$pin" > "$dest/revision"
  git -C "$here/../.." archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY |
    tar -x -C "$tree"
  cp operator.c "$tree/tests/host/"
  cp "$out/oracle.txt" "$dest/"
  flock /tmp/rf-build.lock nice make -s -j4 -C "$tree/tests/host" -f "$here/host.mk" out/proof/operator
  python3 replay.py "$dest" "$tree/tests/host" "$profile" | tee "$dest/replay.log"
  # Keep transcripts and commands. Only discard our scratch copy of the source and objects.
  rm -r -- "$tree"
}
while read -r profile pin; do
  if [[ $mode == all || $mode == "$profile" ]]; then
    check_host "$profile" "$pin"
  fi
done <<PINS
main $(<main.pin)
base 2eab66fd09136876a81320e99cf3f962f223ba16
1844 daa43ebbed6e197bb1bc8270cad86ea007e8472b
1845 b846552613b964fef2ffc19bda80b7a75b91915f
1846 cf35cd1a43917af46ff2a8b796eefd42c756b37d
PINS
