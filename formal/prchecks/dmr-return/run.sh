#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Copyright (c) 2026 Joshua Fuller
set -euo pipefail
repo=$PWD
cd "$(dirname "$0")"
: "${CHECK_MAIN:?use formal/prchecks/run.sh dmr-return}" "${CHECK_REPORTED:?}" "${CBMC:?}"
export PYTHONOPTIMIZE=0
candidate=$(<candidate.pin)
[[ $candidate =~ ^[0-9a-f]{40}$ ]]
archive() {
    echo "$1 $2" | tee -a revisions
    mkdir "$1"
    git -C "$repo" archive "$2" -- AUTHORS LICENSE tools core drivers hal tests/host boards \
        platform/stm32f4/THIRD_PARTY platform/cortexm/hrc/hrc_bus.c | tar -xf - -C "$1"
}
archive reported "$CHECK_REPORTED"
archive main "$CHECK_MAIN"
targets=(main)
if [[ ${DMR_REFERENCE_ONLY:-0} == 1 ]]; then
    echo "Reference model and upstream only."
elif git -C "$repo" cat-file -e "$candidate^{commit}" 2>/dev/null; then
    archive candidate "$candidate"
    targets+=(candidate)
elif [[ ${DMR_REQUIRE_CANDIDATE:-0} == 1 ]]; then
    echo "Missing candidate commit $candidate" >&2
    exit 2
else
    echo "No candidate commit in this checkout. Checking main and the reference model only."
fi
python3 prepare.py
python3 receiver.py
prove() {
    local log=$1
    shift
    timeout -k 5s 180s "$CBMC" "$@" --bounds-check --pointer-check --unwinding-assertions \
        --stop-on-fail --trace --compact-trace >"$log.log" 2>&1 || { tail -15 "$log.log"; exit 1; }
    grep -q '^VERIFICATION SUCCESSFUL' "$log.log"
    if grep -Ei 'has no body|is not declared|no body for|missing function body' "$log.log"; then exit 1; fi
    echo "$log: $(grep '^\*\* 0 of ' "$log.log")"
}
prove prefix prefix.c -I main/core -I main/drivers/modem/hrc_common --unwind 14
prove gate gate.c --unwind 12
prove indication indication.c --unwind 18
prove return return.c -I main/core --unwind 14
prove header header.c -DFORMAL -I main/core --unwind 14
cc -std=c11 -Wall -Wextra -Werror -O2 -I main/core header.c -o check-header
./check-header | tee header-native.log

for revision in reported main; do
    python3 resume.py "$revision"
    prove "presume-$revision" presume.c --unwind 12
    rc=0
    log="witness-$revision.log"
    timeout -k 5s 90s "$CBMC" presume.c -DWITNESS --unwind 12 --unwinding-assertions \
        --pointer-check --bounds-check --trace --compact-trace >"$log" 2>&1 || rc=$?
    if [[ $rc != 10 ]] || ! grep -Fq 'previous group 96 is selected before current group 101 is known: FAILURE' "$log" \
        || ! grep -q '^\*\* 1 of .* failed' "$log"; then
        tail -16 "$log"
        exit 1
    fi
    echo "$revision: expected prior-call counterexample reproduced."
done
cp main/tests/host/dmrRxChainTest.c fixture.c
for version in "${targets[@]}"; do
    python3 host.py "$version"
    echo "$version receiver chain"
    make -s -j4 -C "$version/tests/host" dmrRxChainTest >"build-$version.log" 2>&1 || {
        tail -15 "build-$version.log"; exit 1;
    }
    if grep -i 'warning:' "build-$version.log"; then exit 1; fi
    "$version/tests/host/dmrRxChainTest" | tee "replay-$version.log"
done
echo "Reproduced the expected outcomes for ${targets[*]}."
