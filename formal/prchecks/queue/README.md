<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Settings and PTT queue ordering

Run `formal/prchecks/run.sh queue` from the repository root.

The probe uses the #2252 task harness, each revision's radio task and its
`tx_held` function. It records the setting at dispatch and after draining the
queue. Each revision gets 255 combinations of initial occupancy (0–16),
successive writes (1–3) and setting type (generic, P25, NXDN, YSF or privacy).
If full, it dispatches a filler to allow PTT into the queue. Generic writes
set transmit inhibit. Other setters, the scheduler and the mutex are stubs.

Main and the merge base each fail 18 cases. The PR passes. Removing overflow
handling before dispatch produces three failures. Zeroing the pending privacy
value produces 51. Lean checks the recorded observations and proves the
abstract mailbox and overflow rules. See `results/summary.txt` and `results/lean.txt`.

All three versions also coalesce writes across PTT. Enqueue inhibit-on, PTT
and inhibit-off, then drain. PTT observes inhibit-off (`CROSS 0 0 0`) because
the earlier marker reads the later pending value. A strict FIFO policy would
give a different result. The test makes no claim about scheduler timing,
actual transmissions or intended policy across the PTT boundary.
