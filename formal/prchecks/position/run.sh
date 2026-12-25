#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git rev-parse --show-toplevel)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
flags=(-I. -Icore -Ihal -Idrivers -DCONFIG_GPS=1 -DCONFIG_GPS_SKY=0 -DCONFIG_APRS=1 -DCONFIG_SATELLITE_TLE=1 -DCONFIG_DEBUGLINK=1)
main=$CHECK_MAIN
for ref in 28284f419c290d9f33c08de1f06176bf998bfe33 "$main"; do
    echo "$ref"
    mkdir "$ref"; cd "$ref"
    git -C "$repo" archive "$ref" core hal drivers | tar -xf -
    sed -n '/^static bool leap_year(/,/^}/p; /^bool satellite_utc_from_fields(/,/^}/p' core/satellite/tracking.c > utc.h
    sed -n '/uint8_t source = position_fix_for_satellite(/,/!satellite_utc_from_fields(.*{/p' core/satellite/service.c > gate.h
    grep -q 'fix.alt_m == POSITION_ALT_NONE' gate.h
    extra=()
    if [[ $ref != "$main" ]]; then extra=(-DBEFORE); fi
    cc -std=gnu11 -O2 "${flags[@]}" "${extra[@]}" "$here/native.c" core/position/nmea.c -o host
    ./host
    cd ..
done | tee "$here/native.log"
cd "$main"
opts=(--unwind 4 --unwinding-assertions --slice-formula --trace --compact-trace --object-bits 11)
"$CBMC" "${flags[@]}" "$here/proof.c" "${opts[@]}" > "$here/proven.log" || { grep ': FAILURE' "$here/proven.log"; exit 1; }
rc=0
"$CBMC" "${flags[@]}" "$here/proof.c" -DDESIRED "${opts[@]}" > "$here/counterexamples.log" || rc=$?
test "$rc" = 10
test "$(grep -c ': FAILURE' "$here/counterexamples.log")" = 3
for goal in 'satellite preserves usable selected position' 'GPS restart excludes prior altitude' 'blur respects geographic endpoints'; do
    grep "$goal: FAILURE" "$here/counterexamples.log"
done
