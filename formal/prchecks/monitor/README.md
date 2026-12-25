<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Monitor and squelch across five modes

Run `formal/prchecks/run.sh monitor` from the repository root.

CBMC checks the production radio and UI monitor handlers against a separate
case table. Inputs cover all five channel and selected modes, request values
0–3 and eight Boolean state flags. DMR and dual watch are independently on
or off in four builds. Native replay evaluates 25,600 combinations per build.

Checks include FM latch and squelch, DMR release after a long press, digital
monitor bits, retuning to the selected mode and UI service dispatch. Removing
the digital latch guard or the UI FM guard, or restoring the earlier squelch
predicate, must produce a counterexample. See `evidence/` for the extracted
source hashes and logs.

The comparison targets #2216 on the pinned main revision. External calls
are recorded by a test adapter. Full scan scheduling, rendered UI and physical
audio are outside the proof.
