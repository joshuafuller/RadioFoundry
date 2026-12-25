<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Shared serial PTT and release counting

PR #1842 (84dd8868d) adds a diagnostic counter. CBMC shows that the press and
stuck decisions agree with main (6296bfea3) with diagnostics enabled and disabled.
Both start from identical zero state. Given any matching common state in one
of the four defined modes, any new counter value, any pin and line inputs and
any 32-bit timestamp, one scan preserves equality of every common field and
the output. The modes stay within the defined set. This step and the initial
condition extend the result to arbitrary serialized scans, including wraparound.

The suite also checks release while keyed on a recent good byte, the latch until
a high scan, clearing on high, and exact counter saturation. A temporary change
that zeroes the counter on release must fail that assertion. Native runs exercise
257 data releases, a timer wrap, high scans and a separate flagged-byte release.

Run `formal/prchecks/run.sh input` from the checkout. The old and new C bodies
use the PR header so the diagnostic byte can be ignored in the comparison. The
runner checks that the common plug driver is unchanged and that the merge base
matches main for both input modules. See equivalence-*.log, native-*.log and
mutation.log. This checks C state transitions. It excludes binary layout, UART
timing on hardware, interrupt scheduling, external PTT combining and RF behavior.
