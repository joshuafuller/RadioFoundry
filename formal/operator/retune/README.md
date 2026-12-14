<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Does a private reply follow a memory change?

Run `bash formal/operator/retune/run.sh` with the [parent prerequisites](../README.md#reproduce).
The runner builds a Git archive of firmware `2eab66fd09136876a81320e99cf3f962f223ba16`.
Both contacts and incoming frames are synthetic. This is a host simulation.

[Changing memory ends the reply window](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/07-channels-zones-vfo.md#L11-L19).
[DMR precedence](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/dmr-voice.md#L52-L66)
places a live reply before the configured contact. A routine dual-watch hop preserves
the reply. [Dual-watch Home](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/ux/dual-watch.md#L16-L21)
says edits apply to the selected side. The dual-watch experiment tests the more
specific hypothesis that an unfinished call from A should never be attributed
to B solely because the operator edited B. It is distinct from the explicit
ordinary memory-change rule.

## Replay

A is memory 1 on 439.500 MHz. B is memory 4 on 438.500 MHz. Both use slot 1.
The default on A is group 201. The source on A calls the radio privately from
9995555 or calls group 201. At 60 ms intervals it emits three headers, twelve
voice bursts and a terminator. The probe admits a burst only when the simulated
receiver is on A. No frame originates on B. A mid-call change starts after the
first six voice bursts. The late control waits until 200 ms after the terminator.
For a key action the raw Up key is down for 80 ms. Talk back is off.

Each transcript is `case-<mode><group>.log` with group 0 for private and 1
for group. Every first and second simulated header is decoded directly. A later
PTT follows 11 seconds of silence after release. P stands for private 9995555,
all other targets are groups. The two columns of first calls use the two source
types. The second call always went to the group listed under Expected.

| Mode | Action | B color code | Expected | First after private | First after group |
|---|---|---|---|---|---|
| 0 | Dual watch, Up edits B during RX | 2 | 9 | P | 201 |
| 1 | Same, different color code | 3 | 9 | 9 | 9 |
| 2 | Same, reply disabled | 2 | 9 | 9 | 9 |
| 3 | Dual watch, Up after end | 2 | 9 | 9 | 9 |
| 4 | Memory request during RX | 2 | 201 | P | 201 |
| 5 | Memory request during RX | 3 | 201 | 201 | 201 |
| 6 | Memory request after end | 2 | 201 | P | 201 |
| 7 | Home Up during RX | 2 | 201 | P | 201 |
| 8 | Home Up after end | 2 | 201 | P | 201 |
| 9, 10 | Home Up during RX, after end | 3 | 201 | 201 | 201 |
| 11 | Home Up during RX, different contact | 2 | 9 | P | 201 |
| 12 | Home Up after end, different contact | 2 | 9 | 9 | 9 |

The six ordinary mismatches include four keypad examples. In mode 8 the caller
was already gone. In mode 11 even a different configured contact could lose to
the earlier caller. The settled UI target agreed with the actual first header
in every example. In mode 0 the earlier toast named group 9 while the receive
indicator switched from A to B. No B input was delivered. Both first headers
differ from the ownership hypothesis. Clarify the dual-watch reply policy
separately from the ordinary memory defect.

## Detection and limits

`Ownership.lean` checks the owner and expiry rules and emits two targets per
schedule. A deliberate fault retains a completed reply when the slot, color
code and target are unchanged. It also lets a still-active reception complete
on the new channel when the slot and color code match. The control gives zero
differences. The fault gives eight. `check.py` checks the header IDs and call
types against both results and checks the settled UI and simulated frequencies.
Its success means the precise differences were reproduced. If C changes, review
each difference against the documented rule before revising the expected trace.
When both groups are 201, equal headers cannot establish internal ownership.

In `core/radio/radio_sm.c`, `dmr_begin` restarts the modem receiver when
frequency changes. In `core/dmr/call/dmr_call.c`, `dmr_call_configure`
clears the reply on a configuration or target change. Its RF comparison has
no frequency input. An old active call can later reach `rx_end` and set a
reply again. This is a candidate explanation. The harness does not replace
any of those functions. The host modem restart does not simulate every board's
synchronization events. No claim about hardware or the introducing revision.
