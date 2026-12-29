#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"
here=$PWD
out=$(mktemp -d "${TMPDIR:-/tmp}/selectedsave.XXXXXXXX")
echo "Results in $out"
base=8f7eabcccb6a5781485450b6b233072cdc2c7e7b
head=7aca9292bfb35cd2cccce33e26bf98e3d3684754
other=daa43ebbed6e197bb1bc8270cad86ea007e8472b
pending=3c3d3597bce0b25d9f68d6d2edbf8790afd954ea
case ${1:-historical} in
  main) pin=$(<../main.pin) ;;
  historical)
    for rev in "$base" "$head" "$other" "$pending"; do
      git cat-file -e "$rev^{commit}" || { echo "Fetch $rev as described in README.md" >&2; exit 2; }
    done
    # Synthetic tree only. Do not merge into a checkout or create a commit.
    combined=$(git merge-tree --write-tree "$head" "$pending")
    test "$combined" = 906cf55876dbd04ecd2f1ffd2768f30ec948c398 ;;
  *) echo "usage: $0 [main|historical]" >&2; exit 2 ;;
esac
mkdir "$out/lean"
cp ../Rules.lean ../Check.lean Owner.lean ../lean-toolchain "$out/lean/"
(
  cd "$out/lean"
  lean -DwarningAsError=true -o Rules.olean Rules.lean
  LEAN_PATH=. lean -DwarningAsError=true --run Check.lean > ../oracle.txt
  LEAN_PATH=. lean -DwarningAsError=true --run Owner.lean > ../owner.txt
)
python3 ../modelcheck.py "$out" DualWatchState DeferredSave SaveOwnership | tee "$out/models.log"

run_cases() {
  local name=$1 rev=$2 dest="$out/$1" tree="$out/src-$1"
  mkdir "$dest" "$tree"
  echo "$rev" | tee "$dest/revision"
  git -C ../../.. archive "$rev" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY |
    tar -x -C "$tree"
  local host="$tree/tests/host"
  cp ../operator.c owner.c "$host/"
  cp "$out/oracle.txt" "$dest/"
  local targets=(out/proof/owner)
  if [[ $name != main ]]; then targets+=(out/proof/operator); fi
  flock /tmp/rf-build.lock nice make -s -j4 -C "$host" -f "$here/owner.mk" "${targets[@]}"
  if [[ $name != main ]]; then
    python3 ../replay.py "$dest" "$host" "$name" | tee "$dest/replay.log"
  fi
  python3 compare.py "$dest" "$host" "$name" | tee "$dest/ownership.log"
  # Retain the commands, results and all raw traces, not the private scratch source and objects.
  rm -r -- "$tree"
}
if [[ ${1:-historical} == main ]]; then
  run_cases main "$pin"
  exit 0
fi
run_cases 1867-base "$base"
run_cases 1867 "$head"
run_cases 1844 "$other"
run_cases 1867+1859 "$combined"
