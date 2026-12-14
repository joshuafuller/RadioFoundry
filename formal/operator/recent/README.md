<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Recent can display a different call from the one PTT makes

Run `bash formal/operator/recent/run.sh` from the proof checkout using the
[parent prerequisites](../README.md#reproduce). Every case starts a new host
process built from `2eab66fd09136876a81320e99cf3f962f223ba16`. The test uses
the real DMR core and UI with synthetic calls and a simulated modem. No hardware.

The [Recent rule](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/09-dmr.md#L151-L160)
requires newest-first ordering and PTT to the focused entry. The destination
for a station heard on a group is that group. For a private call, it is the
caller. This rule does not prescribe whether a refresh should keep the same
person highlighted or keep the same row number. Either way, the rendered
selection and PTT must agree.

## Short reproducer

1. Disable the reply window. Receive a group call on TG 9 from 9992222.
2. Press OK then 3. Keep Recent open while a private call arrives from
   Joe (9991234). Allow the call to finish.
3. Joe is now the highlighted first row, marked “To you”. The radio core
   still has TG 9 for that row. Both the first simulated voice header and
   the terminator address **group 9**. See `case-0-3-0.log` in the printed
   results directory. The reverse order gives a private call from a group row.

In `core/ui/ui_app.c`, `recent_update` calls `recent_add`, which shifts the
rows and marks the display dirty. `list_move` republishes the target through
`update_focus_target` and `ui_svc_focus_target` when the operator moves.
The refresh can leave the old published target in place. `recent_target` in
`core/ui/ui_menus.c` resolves the current row when OK is pressed.

## Coverage

The runner crosses both keypad/display fixtures with 0 and 10 second reply
windows. Each `case-<layout>-<mode>-<window>.log` contains text captured
from drawing, highlighted row, full sender order, the core focus and
independently decoded header and terminator. P denotes private Joe, G denotes
TG 9. A third private caller has ID 9993333.

| Mode | Input | Display or action | PTT observed |
|---|---|---|---|
| 0, 1 | Stable P or G | P or G | Matching |
| 2 | P then G | G | P |
| 3 | G then P | P | G |
| 4 | P then G, Down, third caller | Second row G | P |
| 5 | P then G, P again | P moves to front | G |
| 6 | Mode 2, Down then Up | G | G |
| 7 | Mode 2, OK then PTT | Accept G | G |
| 8 | Mode 2, wait 11 s | G | P |
| 9 | Empty, then P | P | TG 201 when replies disabled, otherwise P |
| 10 | Focus last of 12, add new caller | 9997001 | Evicted caller 9997000 |
| 11 | Empty | No entries | No PTT requested |

`Recent.lean` models insertion, duplicate promotion, eviction and fallback.
Each synthetic incoming sender uses one destination throughout. The fault
keeps the prior numeric focus target on refresh. The model flags 13 of 24
mode/window pairs. The host matched the mutation across both layouts, including
32 stale focus values, 26 mismatched calls out of 44, and four empty controls.
Two positive cases in mode 9 rely on an active reply masking the missing
focus. Passing the checker means these exact counterexamples were reproduced.
The frequencies and channel defaults are fixed. The schedules establish
reachability, not prevalence or a historical regression.
