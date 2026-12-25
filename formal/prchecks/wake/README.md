<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# PTT after an unanswered data wake

Run `formal/prchecks/run.sh wake` from the repository root.

The host replay runs all 16 four-input PTT sequences during a two-burst
data list's unanswered repeater wake. Each input is written twice. The
one-attempt budget forces a failure. The list must complete exactly once
without consuming payload bursts. At completion a held PTT must have restored
both voice wake and board keying. A released PTT must remain idle.

PR #2259 passes all 16 sequences. Main and the merge base fail the eight
ending held. Removing the PR's second PTT check reproduces those failures.
See `out/refs.txt`, `out/summary.txt` and the per-revision logs.

CBMC uses the production `wake_listen`, `data_end` and `ptt_check` functions
with a modeled failure poll and voice access start. It covers both initial
listening states, one completion callback, cleared data, key restoration,
same-poll voice access and repeated-input idempotence. It assumes a configured
stack, healthy modem and non-reentrant callback. The simulated modem supplies
the native failure path. Driver interrupts, key release in the full radio
state machine and successful on-air voice are outside this check.
