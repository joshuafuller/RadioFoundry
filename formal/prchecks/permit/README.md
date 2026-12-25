<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Permit tone and a transmit frequency edit

Run `formal/prchecks/run.sh permit` from the repository root.

On #865 a VFO edit during the permit tone can change the selected transmit
frequency to 451 MHz while the simulated board keys at 446.1 MHz. The PR head
had 20 P25 mismatches at delays of 0–95 ms and 16 NXDN mismatches at 0–75 ms.
Main and the merge base had none. The comparison uses the PR head as published.

CBMC checks the permit and VFO handlers with the production busy predicate
and an abstract key request. It must reject the assertion that the request
matches the selected frequency. Blocking edits while the permit is pending
removes the counterexample in this model.

The native replay runs the radio state machine on a simulated board with a
permit tone. Each revision gets 108 schedules, varying mode, release and edit
delay in 5 ms steps. Each OBS row gives mode (0 P25, 1 NXDN), delay, early
release, keyed at edit, key count, selected Hz and simulated TX Hz. Selection
comes from the radio view. The check covers neither rendered text nor RF.
