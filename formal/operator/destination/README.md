<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# When a focused row matches the underlying talk target

[The documented priority](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/dmr-voice.md#L51-L68)
is the focused row, then a live reply, then a temporary choice, then the configured channel destination.
A target includes both a numeric ID and its group or private type.

**Reproduction on 2eab66fd0.** On a DMR channel with default TG 201, receive a private call and let it end.
Within the three-second reply window hold #, press Up from the reply row to highlight the default TG 201, then
press PTT. Both host layouts show TG 201 selected and send focus ID 201 to the core. The simulated header
and terminator address the previous private caller 9995555. A group call to TG 9 also takes priority incorrectly.
The same inputs after the window in the request-level fixture use TG 201.

Run `bash formal/operator/destination/run.sh` from the proofs checkout with the [parent prerequisites](../README.md#reproduce).
The runner creates a temporary results directory. [Destination.lean](Destination.lean) proves the priority rule
and characterizes a faulty implementation which leaves a reply active whenever the focus equals the underlying
target. Changing the numeric ID or changing only the call type distinguishes this case. The theorem is about
the model. [probe.c](probe.c) separately exercises the pinned C and decodes the simulated link control.

[one_shot_start](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/radio/radio_sm.c#L2720-L2742)
compares the focus with the current effective destination. Reconfiguring the original channel target then leaves
the existing reply in place because [dmr_call_configure](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/dmr/call/dmr_call.c#L2337-L2375)
checks changes to the configured target. The effective destination used in tx_start_voice can still be the reply.

The 72 request sequences combine two underlying groups, nine reply histories and four focus choices.
Four more cases drive the picker on color and monochrome layouts. Eight of 76 traces disagree with the
documented priority. Four use the direct focus request and four use the picker. All eight agree with the
deliberately faulty model. Every observed destination stays stable through an attempted edit during TX.
After release, clearing focus and waiting for expiry, all subsequent calls return to the underlying target.

The arguments in cases.json are manual group (0 for 201 or 1 for 888), incoming traffic (0 none, 1 group,
2 private), reply phase (0 live if heard, 1 expired, 2 canceled, 3 disabled), and focus (0 none, 1 another
private contact, 2 underlying group, 3 same ID as a private contact). An optional fifth argument selects
the keypad layout (0 color, 1 monochrome). The expected and observed arrays give header ID and private bit,
mid-call ID, terminator ID and private bit, then subsequent ID and private bit. This covers idle direct-mode
calls after reception on one stored channel. It excludes real RF, hardware scheduling and calls keyed during RX.
