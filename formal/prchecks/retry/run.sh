#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git rev-parse --show-toplevel)
out="$here/out"
mkdir -p "$out"
(cd "$here" && lean Retry.lean) > "$out/lean.log" 2>&1
for label in before merged latest; do
    case "$label" in
        before) ref=4f755642d91d6ce9cf4d50364f56fa4e21633812^; argument=old ;;
        merged) ref=4f755642d91d6ce9cf4d50364f56fa4e21633812; argument=original ;;
        latest) ref=$CHECK_MAIN; argument=original ;;
    esac
    src="$out/$label"
    mkdir -p "$src"
    git -C "$repo" rev-parse "$ref" > "$src/revision.txt"
    git -C "$repo" archive "$ref" core hal LICENSE AUTHORS | tar -x -C "$src"
    cc -std=gnu99 -Wall -Wextra -Wno-unused-parameter -g -DCONFIG_DMR_PRIVACY=0 \
        -I"$src/core" "$here/probe.c" "$src/core/fec/crc16.c" -o "$src/probe"
    "$src/probe" "$argument" | tee "$src/trace.log"
    # Sensitivity only: discard a serial already stored as good. This temporary
    # source mutation is not a proposed firmware patch or a full duplicate policy.
    python3 - "$src/core/dmr/dmrData.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
needle = '\tuint8_t serial = burst->payload[0] >> 1;'
assert s.count(needle) == 1
p.write_text(s.replace(needle, needle + '\n\tif ((serial < cnf.total) && ((cnf.good >> serial) & 1)) return DMR_DATA_RX_NONE;'))
PY
    cc -std=gnu99 -Wall -Wextra -Wno-unused-parameter -g -DCONFIG_DMR_PRIVACY=0 \
        -I"$src/core" "$here/probe.c" "$src/core/fec/crc16.c" -o "$src/sensitivity"
    if [[ "$label" != before ]]; then
        "$src/sensitivity" dedup | tee "$src/sensitivity.log"
    fi
done
echo 'PASS: Lean counterexamples and production C agree; duplicate suppression sensitivity passes.'
