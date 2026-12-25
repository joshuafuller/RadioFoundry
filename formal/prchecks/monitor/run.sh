#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
pin=$CHECK_MAIN
test -x "$CBMC"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/src" "$here/evidence"
git archive "$pin" LICENSE AUTHORS core/radio/radio_sm.c core/ui/ui_app.c core/ui/ui_screens.c hal/hal_radio.h | tar -x -C "$tmp/src"
python3 "$here/extract.py" "$tmp/src" "$tmp"
cp "$tmp/src/LICENSE" "$here/LICENSE"
cp "$tmp/src/AUTHORS" "$here/AUTHORS"
{
    printf 'Pinned archive: %s\nMerged fix: 903f65e1640198ce33089181666955279f71e0f0\n' "$pin"
    "$CBMC" --version
    cc --version | head -1
    sha256sum "$tmp/src/core/radio/radio_sm.c" "$tmp/src/core/ui/ui_app.c" "$tmp/src/core/ui/ui_screens.c" "$tmp/production.inc" "$tmp/modes.inc"
} > "$here/evidence/provenance.log"
formal() {
    local dmr=$1 dual=$2 dest=$3
    (ulimit -v 2500000; timeout 120 "$CBMC" "$here/harness.c" -I "$tmp" \
        -DFORMAL -DCONFIG_DMR="$dmr" -DCONFIG_DUAL_WATCH="$dual" --function proof \
        --bounds-check --pointer-check --signed-overflow-check --div-by-zero-check \
        --unwind 2 --unwinding-assertions) > "$dest" 2>&1
    grep -q 'VERIFICATION SUCCESSFUL' "$dest"
}
: > "$here/evidence/native.log"
for dmr in 0 1; do
    for dual in 0 1; do
        cc -std=c11 -O2 -Wall -Wextra -Wno-unused-function -I "$tmp" \
            -DCONFIG_DMR="$dmr" -DCONFIG_DUAL_WATCH="$dual" "$here/harness.c" -o "$tmp/native"
        "$tmp/native" >> "$here/evidence/native.log" 2>&1
        formal "$dmr" "$dual" "$here/evidence/formal-dmr${dmr}-dual${dual}.log"
    done
done
cp "$tmp/production.inc" "$tmp/production.good"
for mutation in latch ui squelch; do
    python3 - "$tmp/production.good" "$tmp/production.inc" "$mutation" <<'PY'
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
import pathlib
import sys
src, dst, mutation = sys.argv[1:]
old, new = {
    "latch": ("if (latch && air_mode(sm->view.ch.mode))", "if (false)"),
    "ui": ("view->ch.mode != RADIO_MODE_FM || !ui_svc_monitor", "!ui_svc_monitor"),
    "squelch": ("v->monitor && v->ch.mode == RADIO_MODE_FM", "v->monitor && v->ch.mode != RADIO_MODE_DMR"),
}[mutation]
text = pathlib.Path(src).read_text()
assert text.count(old) == 1
pathlib.Path(dst).write_text(text.replace(old, new))
PY
    if formal 1 1 "$here/evidence/negative-${mutation}.log"; then
        printf 'FAIL: %s mutation escaped\n' "$mutation" >&2
        exit 1
    fi
    grep -q 'VERIFICATION FAILED' "$here/evidence/negative-${mutation}.log"
done
cat "$here/evidence/native.log"
printf '%s\n' 'PASS: four CBMC configurations; three regression mutations rejected'
