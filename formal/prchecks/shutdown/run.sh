#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ulimit -v 1900000
mkdir -p "$here/logs"
git archive "$CHECK_MAIN" core hal | tar -x -C "$work"
git rev-parse "$CHECK_MAIN" > "$here/logs/revision.txt"
flags=(-I"$work/core" -I"$work/hal" -DCONFIG_CRASH_LOG=1)
for button in 0 1; do
  gcc -std=c11 -O0 -Wall -Wextra -Werror "${flags[@]}" -DRFOUNDRY_POWER_BUTTON=$button "$here/proof.c" "$work/core/app/power_off.c" -o "$work/replay"
  "$work/replay" > "$here/logs/native-button-$button.log"
  for charge in 0 1; do
    for entry in proof_switch proof_shutdown proof_startup; do
      log="$here/logs/$entry-button-$button-charge-$charge.log"
      timeout 90 "$CBMC" "${flags[@]}" -DRFOUNDRY_POWER_BUTTON=$button -DRFOUNDRY_CHARGE=$charge "$here/proof.c" "$work/core/app/power_off.c" --function "$entry" --unwind 45 --unwinding-assertions --bounds-check --pointer-check --trace > "$log" 2>&1
      grep -q 'VERIFICATION SUCCESSFUL' "$log"
    done
  done
done
# Remove one production synchronization call in the temporary archive only.
sed 's/^[[:space:]]*storage_lock();/\t\/\* negative control: missing storage lock *\//' "$work/core/app/power_off.c" > "$work/negative.c"
set +e
timeout 90 "$CBMC" "${flags[@]}" -DRFOUNDRY_POWER_BUTTON=0 -DRFOUNDRY_CHARGE=0 "$here/proof.c" "$work/negative.c" --function proof_shutdown --unwind 45 --unwinding-assertions --trace > "$here/logs/negative-missing-lock.log" 2>&1
result=$?
set -e
test "$result" = 10
grep -q 'latch drop is between writes under storage lock.*FAILURE' "$here/logs/negative-missing-lock.log"
printf 'PASS: actual C induction and bounded shutdown/startup proofs, native replay, and missing-lock negative control\n'
