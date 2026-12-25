# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
"""Extract unchanged board glue; fail closed if expected source boundaries move."""
from pathlib import Path
import sys

src = Path(sys.argv[1]).read_text()
start = src.index("static volatile bool burst_keyed;")
end = src.index("void d578uv_pa_counts(", start)
region = src[start:end]
init_start = region.index("static void burst_init(void)")
init_end = region.index("static void burst_arm(", init_start)
region = region[:init_start] + region[init_end:]
Path(sys.argv[2]).write_text("// SPDX-License-Identifier: MIT\n"
    "// Copyright (c) 2026 The RadioFoundry Authors\n" + region)
