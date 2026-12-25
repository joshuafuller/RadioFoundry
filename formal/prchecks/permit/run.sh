#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
pr=$CHECK_PR
main=$CHECK_MAIN
base=$(git merge-base "$main" "$pr")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git show "$pr:core/radio/radio_sm.c" > "$tmp/sm.c"
git show "$pr:core/radio/sigtone.h" | grep '^#define SIG_MAX_MS' > "$tmp/permit.h"
sed -n -e '/^#define PERMIT_HOLD_MIN_MS/p' -e '/^#define AIR_PERMIT_MAX_MS/p' \
 -e '/^static void air_talk(/,/^}/p' -e '/^static void air_permit_tick(/,/^}/p' \
 -e '/^static void vfo_tx_request(/,/^}/p' "$tmp/sm.c" >> "$tmp/permit.h"
grep 'bool busy = sm->view.state == RS_TX || sm->hotspot;' "$tmp/sm.c" > "$tmp/busy.h"
for profile in observed interlock; do
 opts=()
 if [[ $profile == interlock ]]; then opts=(-DINTERLOCK); fi
 rc=0
 "$CBMC" -I"$tmp" "${opts[@]}" "$here/proof.c" --trace --compact-trace > "$here/$profile.log" 2>&1 || rc=$?
 grep -E 'FAILURE|VERIFICATION|^\[main\.assertion' "$here/$profile.log" || tail -12 "$here/$profile.log"
 if [[ $profile == observed ]]; then
   [[ $rc == 10 && $(grep -c ': FAILURE' "$here/$profile.log") == 1 ]]
   grep -q 'key request agrees with current TX selection: FAILURE' "$here/$profile.log"
 else
   [[ $rc == 0 ]]
 fi
done
for rev in "$pr" "$base" "$main"; do
 mkdir "$tmp/$rev"
 git archive "$rev" AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar xf - -C "$tmp/$rev"
 (
 cd "$tmp/$rev/tests/host"
 sed -i -e 's/^int main(/int original_suite(/' -e 's/\.caps = CAP_GPS/.caps = CAP_BEEP_NOT_ON_AIR | CAP_GPS/' radioCoreTest.c
 echo '#include <stdlib.h>' >> radioCoreTest.c
 cat "$here/native.c" >> radioCoreTest.c
 make -s -j3 radioCoreTestP25Nxdn
 log="$here/${rev:0:9}.txt"
 echo "$rev" > "$log"
 for mode in 0 1; do
   for delay in $(seq 0 5 130); do
     for release in 0 1; do ./radioCoreTestP25Nxdn "$mode" "$delay" "$release" >> "$log"; done
   done
 done
 awk -v pr="$pr" -v rev="$rev" '
 /^OBS / {
   n++
   if (!$4 && $7 != $8) {
     bad[$2]++
     if ($3 > last[$2]) last[$2]=$3
     if ($5 || $7 != 451000000 || $8 != 446100000) exit 1
   }
   if ($4 && !$5 && $6) exit 1
 }
 END {
   print rev, n, "traces, held TX mismatch P25", bad[0]+0, "NXDN", bad[1]+0, "last bad (ms)", last[0]+0, last[1]+0
   if (n != 108 || (rev==pr ? (!bad[0] || !bad[1]) : (bad[0] || bad[1]))) exit 1
 }' "$log"
 )
done
