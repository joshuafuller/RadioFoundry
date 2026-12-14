<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Selected side during dual watch

Run from the repository root:

```sh
bash formal/operator/watch/run.sh
```

Requires Lean from `../lean-toolchain`, GNU make, a host C compiler, Git, Python 3
and `flock`. The runner prints a temporary directory containing the exact C
transcripts and Lean control/negative-control logs. It extracts pinned upstream C
`2eab66fd09136876a81320e99cf3f962f223ba16` with `git archive` and builds it under
the shared `/tmp/rf-build.lock`; the source tree is unchanged. Synthetic calls
exist only in host memory. No hardware or RF claim.

The supported rule comes from [dual-watch design, sections 1, 4 and 4.2](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/ux/dual-watch.md).
Home Up/Down in Talk target mode and Quick act on the selected channel even when
the other side receives. With talk back Off, an incoming call leaves the PTT
selection alone. With it On, ending a call on the other side selects that side
for ten seconds; replying restarts that interval. The VFO falls back to channel
stepping rather than talk-target stepping. The code explicitly cites
[#1116](https://github.com/RadioFoundry/RadioFoundry/issues/1116).

`Watch.lean` proves selected-B target ownership independently of the receiving
side and proves the Off and expiry rules. Its executable checks all eight
selected/receiving/talk-back Boolean combinations. The mutation deliberately
routes an edit to the receiving side and must produce four violations, including
selected B / receiving A. This finite ownership model does not model radio
protocols or prove correspondence to C.

`probe.c` appends a synthetic fixture to `../operator.c`, linking the real pinned
UI and radio state machine via `../host.mk`. Each fresh process starts with DMR A
(memory 1, 439.500 MHz) and B (memory 4, fixture frequency), both group 201,
contact index 1, power 2; B is selected while the tuner is on A. The 24 cases cross
two keymaps (DM-1701 color / GD-77 monochrome), talk back Off/On, idle/A receiving,
and three gestures: Up, Up then Down, or Quick (`*`, `1`, Back) power. The initial
receiver-A checkpoint, selected side, UI target/power, stored contact indices,
actual simulated first voice header destination/type, hardware TX frequency and
power are logged separately. PTT is repeated after eleven quiet seconds. A clean
settings flush and boot checks the restart path; this is not a power-loss test.

Each case has `before`, `edited`, `call-ended`, `expired`, and `restart` snapshots.
`AIR first` and `AIR after-window` record actual simulated LC fields, independently
of the rendered UI; the host requires actual TX and an emitted header. Stored
contacts must remain unchanged and no codeplug write is expected for temporary
changes. Up/Down is also the boundary case returning to the default rather than
retaining a temporary target. The checker asserts post-window PTT returns to B.

Remaining bounds: these cases extend the untested #1116 key path; they do not
establish all dual-watch behavior. No VFO target-step matrix, failed/deferred channel write, explicit
keypad/debug stop comparison, filter-ownership matrix, two-receiver simulation,
reply-at-the-exact-expiry-tick or historical regression comparison is included.
The earlier D/W/Em/Et checks remain separate evidence. Documented retention on
watch stop conflicts with existing test policy; no retention conclusion is drawn
from restart here. Normal restart is checked after a completed flush only.

## Observed pinned-C results

The completed matrix produced 24 zero-fixture-failure transcripts and 48 actual
simulated voice headers. The two layouts agreed. The Lean control had eight
cases and zero violations; the deliberately misrouted model had four violations.
The runner passes when the control, effective mutation, host sanity assertions,
complete matrix and post-window return to B pass. A passing runner does **not**
assert that every firmware behavior matches the prose rule.

| Input (B selected, tuner A) | Expected from selected-side rule | Observed first / after-window PTT |
|---|---|---|
| Idle, Up, either talk-back setting | B group 9, power 2 | B group 9 / B group 9 |
| Idle, Up then Down | B group 201 | B group 201 / B group 201 |
| Idle or receiving A, Quick power | B group 201, new power 0 | B group 201 power 0 / same |
| A receiving, Up, talk back Off | B group 9 retained | **B group 201 / B group 9** |
| A receiving, Up, talk back On | Ending A selects A; B edit retained | B group 201 / B group 9; selected side briefly moved A then B during RX/retune |
| A receiving, Up then Down, talk back Off | B returns to group 201 | B group 201 / B group 201 |
| A receiving, Up then Down, talk back On | Down acts on whichever pane is selected at that gesture | A group 201 / B group 9; selection changed between the keys |

The receiving-Up trace is a **candidate C discrepancy**, not a confirmed hardware
bug or established regression. The finite synthetic incoming burst sequence
ends with silence, rather than a continuing independently clocked transmitter.
Editing retunes the receiver while the DMR call still reports RX; the UI then
attributes RX to B. In the Off trace, `edited` shows B target 9, `call-ended`
shows target 201, first header sends 201, and after-window sends 9. Separating
reply precedence from retune/call attribution requires a subsequent experiment
with a continuous, frequency-aware incoming stream and explicit terminator.
No claim is made that the On case is a clean natural call-end talk-back control.
The first PTT was 2.2 s after editing; the second follows eleven quiet seconds
following release, not the exact ten-second boundary. Reply activity therefore
precedes the second observation, but timer-extension correctness at a boundary
is not established here.

All restart checkpoints restored group 201 and power 2 with both contact indices
still 1 and no codeplug writes. Restart after temporary edits therefore did not
persist those edits in this fixture. Storage is fake flash and settings were
cleanly flushed; codeplug records remain the fixture's in-memory records. These
observations do not establish physical flash durability.

C correspondence: `core/ui/ui_dual.c` (`ui_dual_view`, `ui_dual_home_key`,
`talk_back`, `talk_back_poll`), `core/ui/ui_app.c` (`ui_talk_step`,
`quick_activate`), and the real radio handlers linked by `../host.mk`.
