<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Destination, timeslot and emergency behavior on main

These tests compare Lean models with the C host fixtures from
[RadioFoundry d290b8a52](https://github.com/RadioFoundry/RadioFoundry/commit/d290b8a52567ac9583736951c55fd99afcd464d1).
Use the [operator prerequisites](../README.md#reproduce) from the repository root.
These two checks use Lean, GCC, Python and the host tools. They need no PR
objects or TLC. Each command prints a directory containing the revision,
Lean vectors in `oracle.txt`, individual logs and `cases.json`.

```sh
formal/operator/current/run.sh slots
formal/operator/current/run.sh emergency
```

A successful comparison reproduces all listed matches and differences. The
runner fails on a new difference, a changed counterexample or a missing
counterexample. Keep the model and observations separate when changing
[the pin](../main.pin). The theorems cover the models. Each C process
replays one synthetic schedule. No radio, RF signal or audio is measured.

## Destination and slot

[Slots.lean](Slots.lean) shows why a comparison of just the destination
can accept a call on the wrong slot. The [C fixture](slots.c) checks
the header and terminator, the slot of every voice and signaling burst,
and the configured color code, channel and transmit frequency. The fixture
requests a different target, slot and color code during the call and checks
the active call through release. No codeplug writes are expected.

All 96 schedules matched. The test crosses four choices (matching group,
matching private contact, same numeric ID with the wrong call type, or
the channel default), a Quick slot change, a distinct focused group,
two color codes and three times relative to reply expiry (−5, 0 and +5 ms).
The private reply lasts three seconds. The focused group is 888.
An unchanged focus on the existing destination and an incoming call
that changes a displayed list are separate cases in the older runners.

## Emergency controls

[Emergency.lean](Emergency.lean) uses the [project's conventional emergency
rules](../../../docs/spec/dmr-emergency.md). A held PTT survives expiry.
Release after takeover ends the transmission. Cancel stops an automatic
or pending call. One unsuccessful attempt makes the whole alarm fail.
The model rejects two deliberately faulty rules that rearm from a live
timer or keep only the last attempt's result.

| C fixture | Input | Observation on the pin |
|---|---|---|
| [Call](emergency.c) | Cancel before dispatch, during the hot mic or during the preceding alarm. Also let a four-second call expire. | All four controls matched. The next ordinary call used group 201 without the emergency bit. |
| Call | Press PTT at 300 ms. Release at 500, 1000 or 2500 ms from the first automatic key. | In all three cases the hot mic took control again 10 ms after release. The simulator produced five voice bursts between 1 and 1.3 seconds after release. There was no second hardware key request. |
| Call | Take over at 300 ms. Release at 3990, 4000, 4010 or 4300 ms. | No automatic return or late voice in the sampled windows. |
| [Alarm](attempts.c) | Try all eight sequences of three channel-clear results. A zero forces a local timeout. | In 001, 011 and 101 the service reported success after earlier failures. The other five agreed. Every fresh all-clear sequence succeeded. See [PR #1549](https://github.com/RadioFoundry/RadioFoundry/pull/1549). |

In `operator 4 500`, the result fields are automatic ownership at 30 ms,
PTT at 1000 ms and any voice burst from 1000 to 1300 ms after release.
In `attempts 0 0 1`, they are the number of alarm packets observed by the
fake modem and the counts of SENT and FAILED events. One packet reached the
modem in that example. These values say nothing about delivery to a listener.
The schedule omits trunking, physical button timing and cancellation of a
packet already queued for transmission.
