<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# First VFO use with B selected

Run `bash formal/operator/firstvfo/run.sh` from the proof checkout with the
[parent prerequisites](../README.md#reproduce). Host C is pinned to
`2eab66fd09136876a81320e99cf3f962f223ba16`.

[Dual Home](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/ux/dual-watch.md#L65-L72)
shows the VFO frequency. The [VFO key](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/ux/dual-watch.md#L145-L146)
acts on the selected pane and returns to its original memory.
The [user guide](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/07-channels-zones-vfo.md#L227-L242)
says an existing frequency survives a return. The first frequency of an empty
VFO is unspecified. Copy to VFO is a different action.

[FirstVfo.lean](FirstVfo.lean) takes B's frequency as one concrete policy for first use.
It checks that a background hop alone cannot change the result and that the last
display before a simulated PTT predicts the simplex call. The fault waits for
the first receiver visit, exposes zero while waiting, and takes the active receiver's
frequency. One of eight model schedules has a zero display just before keying.
Two depart from the B policy. Any fixed initial frequency would still require
the two receiver phases to agree.

[probe.c](probe.c) holds the selection on B, memory 6 at 145.500 MHz. A is memory 4
at 438.500 MHz. Change the receiver phase without changing selection. Press the
logical VFO toggle. Sample 100 ms later. Key immediately or wait for a visit to B.
Observe the simulated TX callback, toggle back to memory, then reenter VFO.
Repeat on color and monochrome with either an empty VFO or 146.550 MHz already set.

| VFO before toggle | Receiver at toggle | B at 100 ms | Simulated TX and later VFO |
|---|---|---|---|
| Empty | A | 0.000 | 438.500 |
| Empty | B | 145.500 | 145.500 |
| 146.550 | A or B | 146.550 | 146.550 |

[check.py](check.py) compares both models with all 16 C traces. In two early
cases the last pre-PTT draw still read 0.000. Waiting showed the actual frequency.
Both phases returned to B's original memory and retained the chosen VFO on reentry.
There is no assertion about panel duration, saved flash, RF or which empty-VFO
policy should be adopted.

[The pane renderer](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/ui/ui_dual.c#L207-L226)
begins with an empty channel when the VFO has no stored value.
[dual_tune](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/radio/radio_sm.c#L4889-L4913)
calls [enter_vfo](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/radio/radio_sm.c#L1390-L1405)
which seeds an empty VFO from the then-current in-band receiver frequency.
The explicit digit case D5 sets 146.550 before PTT, so it does not detect this edge.
