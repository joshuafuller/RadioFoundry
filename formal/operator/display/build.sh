#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Same pinned archive and shared host build as ../scan/build.sh; additionally
# extract actual UI-task illumination functions without its infinite RTOS loop.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1
pin=2eab66fd09136876a81320e99cf3f962f223ba16
mkdir "$out/src"
git -C "$here/../../.." archive "$pin" -- AUTHORS tools core drivers hal tests/host platform/stm32f4/THIRD_PARTY | tar -x -C "$out/src"
testdir="$out/src/tests/host"
python3 - "$here" "$out/src" <<'PY'
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
from pathlib import Path
import sys
here, src = map(Path, sys.argv[1:])
ui = (src / 'core/ui/ui.c').read_text()
def block(start):
    a = ui.index(start)
    b = ui.index('{', a)
    depth = 1
    c = b+1
    while depth:
        depth += (ui[c] == '{') - (ui[c] == '}')
        c += 1
    return ui[a:c]
base = '#define ui_brightness_override fixture_brightness_override\n' + (here.parent/'operator.c').read_text().replace('int main(', 'int original_operator_main(') + '\n#undef ui_brightness_override\n'
extra = '\n#include "radio/battery.h"\nstatic uint8_t backlight_now=255, key_light_now=255;\nstatic volatile uint8_t brightness_override;\nstatic uint32_t radio_active_ms, fixture_idle;\nuint32_t input_idle_ms(void) { return fixture_idle; }\n'
extra += '\n'.join(block(name) for name in ['void ui_brightness_override(', 'static uint8_t brightness(', 'static void set_backlight(', 'static uint8_t backlight_wake(', 'static uint8_t backlight_target('])
key = block('if (got) {')
extra += '\nstatic void task_key(input_event_t ev) { bool got=true, dirty=false;\n'+key+'\n(void)dirty; }\n'
(src/'tests/host/operator.c').write_text(base+extra+'\n'+(here/'probe.c').read_text())
PY
flock /tmp/rf-build.lock nice make -s -j4 -C "$testdir" -f "$here/../host.mk" out/proof/operator
mv "$testdir/out/proof/operator" "$out/probe"
rm -r -- "$out/src"
