<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Power switch, shutdown and restart

Run `formal/prchecks/run.sh shutdown` from the repository root.

CBMC checks the production power code on the main revision containing #2199.
Switch induction covers legal counts, saturation, release history and both
switch kinds for arbitrarily long input sequences. The battery threshold
check covers every 32-bit millivolt value against 5,500 mV.

Startup and shutdown checks cover up to 40 arbitrary switch readings.
Startup latch drop requires three off readings, a settings flush and a dark
screen. Knob restart needs three consecutive on readings. A critical-battery
shutdown must not restart from switch readings alone. Charging entry is
permitted while off. The storage lock must protect latch drop and the 500 ms
fall interval and release before the 2,000 ms survival wait and restart.

The runner checks 12 solver configurations and two native switch builds,
including bounce patterns. Removing the storage lock must break its specific
assertion. See `logs/` for the comparison. The model assumes successful flush
and that the lock drains outstanding writes and excludes new writers.
Application dispatch, the RTOS mutex implementation, physical supply decay
and eventual progress under indefinite bounce are outside this proof.
