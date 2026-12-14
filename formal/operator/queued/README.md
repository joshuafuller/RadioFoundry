<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Selection when encoder requests accumulate

Run `bash formal/operator/queued/run.sh` with the [parent prerequisites](../README.md#reproduce).
This extends the [synchronous selection checks](../selection/) at firmware
`2eab66fd09136876a81320e99cf3f962f223ba16`. The exercise uses the normal
input engine and UI but deliberately controls when the receiver can process
a batch of channel requests.

[Dual-watch Home](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/ux/dual-watch.md#L134-L144)
says that the zone key and knob skip the other side. The receiver may hop
to A while B is selected, but PTT should transmit on B. For [single Home](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/07-channels-zones-vfo.md#L11-L19)
the selected memory controls the radio. All channels are synthetic DMR
memories with no incoming frames or active reply. B starts in another zone.
The zone key moves B to Local, whose first entry is already on A, memory 4.
B must land on North and cycle North, East, West. Single Home starts on
North and also visits memory 4.

## Queue boundary

The runner extracts the queue length and the send, post, post_pair,
radio_req_channel_step and radio_req_dual functions from the pinned
`core/radio/radio_task.c`. A bounded first-in-first-out array stands in for
the nonblocking FreeRTOS send. The receiver calls the real radio_sm_request
for each accepted request in order. The pending screen is recorded separately
from settled results. After draining and waiting 1.2 seconds, the test observes
a hop to A, lets the receiver reach B, then decodes the next simulated call.

Each `case-<layout>-<dual>-<delivery>-<signed amount>.log` starts fresh. Both
layouts see 0, 1, −1, 3, 8, ±9, 15, ±16 and ±17 detents. The four schedules are:

| Delivery | Zone request if dual | Encoder |
|---|---|---|
| 0 | Shares the queue | One multi-detent event |
| 1 | Consumed first | One multi-detent event |
| 2 | Consumed first | One event per detent, each consumed immediately |
| 3 | Consumed first | One event per detent, drained after the last |

`Queue.lean` distinguishes the requested, submitted, accepted and visible
positions. In the reference model only an accepted request advances the
settled pane. The fault lets the dual pane advance even after a failed post.
The eight violations among 96 model cases match the 16 host discrepancies
across the two layouts. The checker also compares the drawn label, frequencies,
actual memory, call ID and private bit.

* In mode 3 with 17 forward detents, 16 requests fit and the last is dropped.
  The display showed West, private 9991234. The receiver stayed on East and
  the simulated header used group 9. Mode 2 with the same detents matched
  West. All 80 dual schedules without a drop agreed with the display.
* Single Home always agreed with the receiver. Single Home caps a multi-detent
  event to eight in `steps` in `core/ui/ui_app.c`. In 20 cases without a drop,
  the resulting memory differed from counting every detent. Four more single
  cases lost a queue entry. The limit is a separate input behavior.
* In `core/ui/ui_svc_radio.c`, ui_svc_dual validates the pair and returns
  success after the void post. In `core/ui/ui_dual.c`, step_selected then
  advances the visible pane. A failed send increments req_dropped without
  informing the UI.

The forced backlog establishes the consequence of a failed post. Actual
scheduler latency, incidence on a board, the frequency of batched detents
and effects of other queue producers are not measured. This is a conditional
host result, with no introduction point established.
