# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Extract exact brightness branches and startup region from pinned MIT sources."""
from pathlib import Path
import os
import subprocess
import sys

out = Path(sys.argv[1])
revs = {
    'main': os.environ['CHECK_MAIN'],
    'pr': os.environ['CHECK_PR'],
    'parent': '2e16401db7c876bb51c0684d9539f6344fbb8a0e',
}

def source(rev, path):
    return subprocess.check_output(['git', 'show', f'{rev}:{path}'], text=True)

def region(text, first, last):
    start = text.index(first)
    return text[start:text.index(last, start)]

for name, rev in revs.items():
    app = source(rev, 'core/app/app.c')
    storage = source(rev, 'core/ui/ui_svc_storage.c')
    ui = source(rev, 'core/ui/ui_app.c')
    startup = region(app, '\tsettings_init();', '\tif (written) {')
    getter = region(storage[storage.index('static __attribute__((noinline)) int32_t setting_get_flash'):],
                    '\tcase UI_SET_BRIGHTNESS:', '\tcase UI_SET_SQUELCH:')
    setter = region(storage[storage.index('bool ui_svc_setting_set'):],
                    '\tcase UI_SET_BRIGHTNESS:', '\tcase UI_SET_SQUELCH:')
    apply = region(ui[ui.index('void ui_apply_setting'):],
                   '\tcase UI_SET_BRIGHTNESS:', '\tcase UI_SET_HINTS:')
    result = ('// SPDX-License-Identifier: MIT\n// Copyright (c) 2026 The RadioFoundry Authors\n'
        'static int32_t ui_svc_setting_get(uint8_t id) { switch(id) {\n' + getter +
        'default: return INT32_MIN; }}\n'
        'static bool set_setting(int32_t value) { settings_t *st; switch(UI_SET_BRIGHTNESS) {\n' + setter +
        '} return false; }\n'
        'static void apply_setting(int32_t v) { switch(UI_SET_BRIGHTNESS) {\n' + apply + '} }\n'
        'static void startup(void) {\n' + startup + '(void)cp; }\n')
    (out / f'{name}.inc').write_text(result)
    # Board identities are discovered, not a copied list. Backend hardware is abstracted.
    paths = subprocess.check_output(['git', 'ls-tree', '-r', '--name-only', rev, 'boards'], text=True).splitlines()
    boards = [p.split('/')[1] for p in paths if p.count('/') == 2 and p.endswith('/board.mk')]
    (out / f'{name}.boards').write_text('\n'.join(sorted(boards)) + '\n')
    print(name, rev, 'boards=' + str(len(boards)))
