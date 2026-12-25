<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# DM-36 synthesizer detection

Run `formal/prchecks/run.sh dm36` from the repository root.

For a B-only lock, CBMC checks all 65,536 possible IDs on #2261. The selector
accepts 0x4829 and the two fallback IDs 0 and 0xFFFF. Main uses the lock alone.
The harness checks the detector's decision and transmit inhibit flag.

With every simulated read returning 0xFFFF, three status reads satisfy the
bit-9 lock test. Both main and the PR select A and leave the transmit block
clear. The proposed requirement to reject a consistently unresponsive bus
therefore fails. The test uses synthetic register responses. It does not
determine the actual handset ID, test the synthesizer or attempt transmission.
