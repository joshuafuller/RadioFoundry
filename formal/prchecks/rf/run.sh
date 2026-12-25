#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
rev=$CHECK_PR
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git archive "$rev" boards/rt10 hal core drivers/rf platform/hrc7000/dmr_rfburst_timing.h | tar xf - -C "$tmp"
cd "$tmp"
cp "$here/trim.c" .
# Use the PR's FM transmit function with the physical pins, delays and DAC mocked.
{
  sed -n '/^static const band_t bands\[\] = {/,/^};/p' boards/rt10/board.c
  sed -n -e '/^#define CTCSS_.*_X10/p' -e '/^static uint32_t synth_hz(/,/^}/p' \
    -e '/^static bool tx(/,/^}/p' -e '/^static bool ref_trim(/,/^}/p' boards/rt10/radio_rt10.c
} > selection.h
opts=(-I. -Icore -Ihal -Idrivers -Iboards/rt10 -Iplatform/hrc7000 -DCONFIG_DMR=1 -DCONFIG_REF_TRIM=1
      -DRFOUNDRY_RF_BK4819=0 -DRFOUNDRY_RF_BK4829=1 -DRFOUNDRY_RF_FD6818=1 -DCONFIG_AM_RX=0)
src=(trim.c boards/rt10/{rfchip_rt10,bk4829_rt10}.c drivers/rf/{bk48xx/bk48xx,bk4829/bk4829_setup_tx,subaudio/subaudio,fd6818/fd6818,rfbus/rfbus}.c)
cc -std=gnu11 -Wall -Wextra -Wno-unused-parameter -Werror -O1 "${opts[@]}" "${src[@]}" -o native
./native | tee "$here/native.log"
"$CBMC" --version
rc=0
"$CBMC" "${opts[@]}" -DFORMAL "${src[@]}" --unwind 35 --unwinding-assertions --slice-formula --trace --compact-trace > "$here/trim.log" 2>&1 || rc=$?
grep -E 'FAILURE|VERIFICATION|properties failed|^\[main\.assertion' "$here/trim.log" || tail -16 "$here/trim.log"
[[ $rc == 10 && $(grep -c ': FAILURE' "$here/trim.log") == 1 ]]
grep -q 'one FM key-up uses one factory row: FAILURE' "$here/trim.log"
