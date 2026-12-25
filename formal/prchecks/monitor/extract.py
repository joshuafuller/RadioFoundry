# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Extract whole production functions, preserving their source text."""
import pathlib
import re
import sys

src, dst = map(pathlib.Path, sys.argv[1:])
functions = {
    "core/radio/radio_sm.c": ["air_mode", "monitor_pos", "monitor_request"],
    "core/ui/ui_screens.c": ["squelch_held_open"],
    "core/ui/ui_app.c": ["quick_monitor", "ui_monitor_toggle"],
}
parts = ["// SPDX-License-Identifier: MIT\n// Copyright (c) 2026 The RadioFoundry Authors\n"]
for path, names in functions.items():
    text = (src / path).read_text()
    assert "SPDX-License-Identifier: MIT" in text[:100]
    for name in names:
        match = re.search(r"^(?:static )?(?:inline )?(?:bool|uint16_t|void) " + name + r"\([^\n]*\)\n\{", text, re.M)
        assert match, name
        # These functions have no brace-bearing strings or comments.
        depth, end = 1, match.end()
        while depth:
            depth += (text[end] == "{") - (text[end] == "}")
            end += 1
        parts.append(f'\n#line {text[:match.start()].count(chr(10)) + 1} "{path}"\n' + text[match.start():end] + "\n")
enum = re.search(r"typedef enum \{ RADIO_MODE_FM[^\n]+radio_mode_t;", (src / "hal/hal_radio.h").read_text())
assert enum
(dst / "modes.inc").write_text(enum.group() + "\n")
(dst / "production.inc").write_text("".join(parts))
