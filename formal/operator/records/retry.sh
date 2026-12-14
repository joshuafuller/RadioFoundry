#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$1"
cp "$here/Retry.lean" .
lean -DwarningAsError=true --run Retry.lean > retry-control.log
status=0
lean -DwarningAsError=true --run Retry.lean fault > retry-fault.log || status=$?
test "$status" = 1
grep -q 'cases=12 violations=8' retry-fault.log
while read -r file observation; do
    [[ $file == case-* ]] || continue
    grep -aFxq "$observation" "$file"
    if [[ $observation == 'RETRY queued=0 '* ]]; then
        grep -aEq "^retry .*toast='No changes to save'" "$file"
    fi
done < retry-fault.log
echo 'The 12 failure traces match the early baseline model. Eight attempts did not retry.'
