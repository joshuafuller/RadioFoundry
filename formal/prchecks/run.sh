#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Run one comparison against immutable objects, leaving the checkout alone.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$here/../.."
suite=${1:-}
if [[ $# != 1 ]]; then
    echo "Usage: formal/prchecks/run.sh <suite> (see formal/prchecks/README.md)" >&2
    exit 2
fi
case "$suite" in
    dmr-return) pr= ;;
    permit) pr=865 ;;
    input) pr=1842 ;;
    repeat) pr=2219 ;;
    power) pr=2242 ;;
    files) pr=2245 ;;
    dual) pr=2247 ;;
    light) pr=2248 ;;
    nor|queue|storage|trunk) pr=2252 ;;
    wake) pr=2259 ;;
    dm36|rf) pr=2261 ;;
    aprs|monitor|position|retry|shutdown) pr= ;;
    *) echo "Unknown suite $suite. See formal/prchecks/README.md." >&2; exit 2 ;;
esac

pin() {
    local sha
    sha=$(awk -v name="$1" '$1 == name {print $2}' "$here/pins")
    if [[ ! $sha =~ ^[0-9a-f]{40}$ ]] || ! git cat-file -e "$sha^{commit}" 2>/dev/null; then
        echo "Missing commit for $1 ($sha). Fetch the pins in formal/prchecks/README.md." >&2
        return 1
    fi
    printf '%s\n' "$sha"
}
if [[ $suite == dmr-return ]]; then
    CHECK_MAIN=$(pin dmr-current)
    export CHECK_REPORTED
    CHECK_REPORTED=$(pin dmr-reported)
else
    CHECK_MAIN=$(pin main)
fi
CHECK_PR=
if [[ -n $pr ]]; then CHECK_PR=$(pin "$pr"); fi
export CHECK_MAIN CHECK_PR
export RFOUNDRY_THIRD_PARTY=${RFOUNDRY_THIRD_PARTY:-"$PWD/third_party"}
case "$suite" in
    queue|retry|files) ;;
    *)
        CBMC=$(command -v "${CBMC:-cbmc}") || { echo 'Install CBMC or set CBMC to its absolute path.' >&2; exit 1; }
        export CBMC
        ;;
esac

mkdir -p build/formal/prchecks
out=$(mktemp -d "$PWD/build/formal/prchecks/$suite.XXXXXXXX")
printf '%s results in %s\n' "$suite" "$out"
cp -R "$here/$suite/." "$out/"
cp "$here/../operator/lean-toolchain" "$out/"
bash "$out/run.sh"
