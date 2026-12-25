#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=$CHECK_MAIN
head=$CHECK_PR
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for rev in "$base" "$head"; do
 mkdir "$tmp/$rev"
 git archive "$rev" boards/dm32 boards/dm36/pins.h hal core drivers/rf | tar xf - -C "$tmp/$rev"
 (
 cd "$tmp/$rev"
 cp "$here/detect.c" .
 board=boards/dm32/radio_dm32.c
 grep -q 'if (!board_in_band(hz, true) || rf_unlocked)' "$board"
 # Keep the board's selected tables, decision and inhibit flag. No pins or modem.
 {
   grep -E '^#define BOARD_(FD6818_VARIANT_B|BK4829_SETUP)' boards/dm36/pins.h
   if [[ "$rev" == "$base" ]]; then
     grep -E '^#define (RF_LOCK_MS|RF_PROBE_HZ)' "$board"
     sed -n '/^static void rf_detect(void)/,/rf_unlocked =/p' "$board"
     echo '}'
   else
     sed -n '/^static void rf_detect(void)/,/^}/p' "$board"
   fi
 } > selection.h
 opts=(-I. -Icore -Ihal -Idrivers -Iboards/dm32 -DRFOUNDRY_RF_BK4819=1 -DRFOUNDRY_RF_BK4829=1 -DRFOUNDRY_RF_FD6818=0)
 src=(detect.c drivers/rf/{subaudio/subaudio,rfbus/rfbus}.c)
 if [[ "$rev" == "$head" ]]; then
   opts+=(-DCANDIDATE)
   src+=(boards/dm32/rfchip_dm32.c drivers/rf/{bk48xx/bk48xx,bk4819/bk4819_setup,bk4829/bk4829_setup,bk4829/bk4829_setup_tx}.c)
 else
   src+=(drivers/rf/fd6818/{fd6818,fd6818_setup_b}.c)
 fi
 cc -std=gnu11 -O2 -Wall -Wextra -Werror -Wno-unused-parameter "${opts[@]}" "${src[@]}" -o native
 echo "$rev"
 ./native | tee "$here/${rev:0:9}.log"
 if [[ "$rev" == "$head" ]]; then
   rc=0
   "$CBMC" "${opts[@]}" -DFORMAL "${src[@]}" --unwind 70 --unwinding-assertions --slice-formula --trace --compact-trace > "$here/detect.log" 2>&1 || rc=$?
   grep -E 'FAILURE|VERIFICATION|^\[main\.assertion' "$here/detect.log" || tail -12 "$here/detect.log"
   [[ $rc == 10 && $(grep -c ': FAILURE' "$here/detect.log") == 1 ]]
   grep -q 'all-high bus must leave TX inhibited: FAILURE' "$here/detect.log"
 fi
 )
done
