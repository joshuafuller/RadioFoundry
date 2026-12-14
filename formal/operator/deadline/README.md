<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# PTT at reply expiry

Run `bash formal/operator/deadline/run.sh` from the proof checkout with the
[parent prerequisites](../README.md#reproduce). It builds the pinned
2eab66fd09136876a81320e99cf3f962f223ba16 source in a temporary directory.

[Destination precedence](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/dmr-voice.md#L51-L70)
and [call-back](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/09-dmr.md#L115-L140)
distinguish a temporary choice from a timed response. A live reply takes priority until expiry or cancel.
Choosing the caller explicitly establishes a temporary target. No record should be written.

[Deadline.lean](Deadline.lean) checks the strict deadline, cancellation and explicit promotion, emits
expected values for the host tests and characterizes two deliberate faults. An inclusive upper bound
would direct a call to the wrong recipient at expiry. Publishing a stale hint one radio tick late would
keep the reply indicator up for the first 10 ms after expiry.

The fixture logs the simulated header and terminator destination and call type, the core destination
during attempted changes while keyed, the pre-call display, the subsequent header after expiry, and
codeplug writes. The C clock is advanced to the last received terminator's poll timestamp plus three
seconds, or the core's one-shot deadline, plus an offset. This checks deadline handling and does not
independently establish the origin of the one-shot timer.

| Input in cases.json | Meaning in probe.c |
|---|---|
| First | 0 stored TG 201, 1 direct ID request, 2 core call-back, 3 call-back key action, 4 # then 1, 5 stored private contact, 6 one-shot over TG 888 |
| Second | 0 private caller 9995555, 1 group 9. Cases 1 through 4 first receive the opposite call type and select it for now. |
| Third | PTT offset in ms, −10, −5, 0, 5 or 10 |
| Fourth | 0 wait, 1 call back through the core, 2 direct ID request matching the caller, 3 cancel, 4 call-back key action. The one-shot branch only waits or cancels. |

**Observed.** All 320 trials sent to the expected ID and type, remained stable during attempted edits,
returned to the correct target after expiry and left storage alone. Four one-shot samples at 0 and +5 ms,
both call types, showed “TG 888 (1s)” and “Back end reply” on the restored target. PTT already used 888.
At +10 ms both indications had cleared. The runner requires the exact four discrepancies and rejects
any unpredicted result. [radio_sm_tick](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/radio/radio_sm.c#L10694-L10699)
publishes the DMR state before one_shot_follow restores the previous choice. The UI is drawn on demand.
A physical panel might never display this short interval. This is one layout, synthetic calls, direct mode,
a three-second window, synchronous delivery and no clock wrap. Direct ID requests bypass keypad parsing.
