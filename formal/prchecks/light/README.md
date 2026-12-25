<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Brightness at startup and in the menu

Run `formal/prchecks/run.sh light` from the repository root.

CBMC compares the startup code after settings initialization, the menu
getter and setter, and the UI backlight call on #2248. Stored values 10–100
must survive. Invalid bytes must read as 100. Signed 32-bit inputs must
saturate to 10–100. Startup must apply the resulting level once after loading
settings, preserve the record and agree with the menu on the next boot.

Native replay checks every stored byte and 17 setter boundaries. The PR
parent has 165 startup mismatches. Main lacks the post-settings call in the
extracted region and differs from the expected value for 90 bytes. The PR
passes, and the harness detects changing the lower bound to exclude 10.
Source hashes, traces and the board inventory are under `evidence/`.

The shared HAL callback is modeled. This does not establish the splash level,
subsequent changes elsewhere during boot, individual board builds or physical
backlight intensity.
