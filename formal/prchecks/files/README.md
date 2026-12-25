<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Backup fallback at a nonzero codeplug offset

Run `formal/prchecks/run.sh files` from the repository root.

`Fallback.lean` models short-region handling in `detect.locate` and stock
fallback in `open.fromBundle`. It characterizes when the model returns stock,
proves rejection for full-length unknown content and gives counterexamples
for partial readable and unknown regions. The runner requires Lean to reject
a deliberately false claim. The model abstracts the JavaScript parser.

`replay.mjs` calls the actual editor and Tools converter using synthetic
incomplete backups and a synthetic board registry. Three raw classifications
are crossed with lengths 0x9000, TFTP_SIZE minus one and TFTP_SIZE. Main
imports stale stock in all nine cases. On #2245 a full readable region keeps
the eight current channels, full unknown content is refused and blank content
allows fallback. Partial regions still select stale stock despite readable
or unknown RadioFoundry data. See `replay.log` for each comparison.

The check ends at import. Overwriting a radio would require a subsequent write.
