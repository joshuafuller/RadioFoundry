<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Does the radio use the value the operator chose?

## Current upstream comparison

`formal/operator/run.sh main` uses [main.pin](main.pin), RadioFoundry
[`d290b8a52`](https://github.com/RadioFoundry/RadioFoundry/commit/d290b8a52567ac9583736951c55fd99afcd464d1).
The command needs only the upstream commit and the local tools below. The historical
`base` profile and PR comparisons keep their original pins. The host build uses the
radio task fixture without the UI simulator's Bluetooth service.

Of the 109 cases, 82 match the rules and 27 have specific, checked differences.
The monitor transfer and late target clear cases now match (#1846 and #1859).
In D9 the first call from B now reaches TG 9, but the permanent write still changes
A. Checking the next call alone misses this. See `main/cases.json` for the individual
fields and `main/host/D9-K.log` for the two transmissions. Counts include multiple
layouts and schedules for the same issue. They are not counts of separate defects.

The [destination, slot and emergency checks](current/README.md) cover 96 call
routes and 19 emergency schedules on the same pin. In three schedules the
hot mic resumes after the operator releases PTT. The [dual-watch checks](selectedsave/README.md)
also reproduce a power override lost when a save on the other pane completes.

## Historical comparisons

Start from the user guide, make the choice explicit in a small model, then exercise the corresponding C handlers.
The tests compare the choice with the screen, the stored record, the call configuration and the next simulated call
where applicable. A successful save can still leave the wrong destination active.

| Pinned comparison | Result for the change | Additional observation |
|---|---|---|
| [PR 1844](#pr-1844) | All 32 original dual-watch cases match | [A later selection can be lost during a queued save](#deferred-save) |
| [PR 1845](#pr-1845) | All 9 timeout cases match | The call is timed from the PTT request, including setup and shutdown |
| [PR 1846](#pr-1846) | All 4 monitor cases match | [A debug stop still depends on receiver phase](#stopping-with-temporary-changes) |

## Additional checks

The following focused runners use the same firmware pin. Run them individually from the repository root.
Each linked directory contains the property, test inputs, commands and coverage limits.

| Check | Result |
|---|---|
| [PTT destination](destination/) | The prior reply can win when the focused row matches the underlying destination. |
| [PTT around an incoming call](during/) | Busy requests were refused. Keeping the default highlighted through reception reproduced the reply error. |
| [Delayed save isolation](isolation/) | A completion clear can drop a newer private selection before the next radio tick. |
| [Channel and VFO selection](selection/) | The screen, tuner and simulated call agreed after both tested rapid changes. |
| [Battery saver](battery/) | The channel permits saving. The global setting controls whether it runs. |
| [Menu lock and recovery](navigation/) | A brightness draft survived lock and unlock on both layouts. |

## Reproduce

Use a Linux checkout of this proofs branch with Git, Bash, GNU Make, GCC, GNU ld, Python 3, util-linux,
Lean 4.36.0 via elan, Java 21 and the TLC 2.19 tools jar. The host tests use the project's own source and test doubles.
Run from the repository root. The script extracts only the required files for each pinned SHA into a fresh temporary
directory. It does not switch branches, update the checkout, access a radio or load a codeplug from disk.

```sh
export TLAJAR="$HOME/.local/share/tla/tla2tools.jar"
# In a fresh clone, obtain the comparison commits once. The parent of each is the pinned base.
git fetch https://github.com/joshuafuller/RadioFoundry.git \
  daa43ebbed6e197bb1bc8270cad86ea007e8472b \
  b846552613b964fef2ffc19bda80b7a75b91915f \
  cf35cd1a43917af46ff2a8b796eefd42c756b37d
formal/operator/run.sh models
formal/operator/run.sh base
formal/operator/run.sh 1844
formal/operator/run.sh 1845
formal/operator/run.sh 1846
```

Use `formal/operator/run.sh all` for the same set in one directory. Each run prints its output directory.
Read `tlc/<model>-<variant>/tlc.log` for the action trace and `<profile>/cases.json` for each case's inputs,
expected values, observations and interpretation. Files under `<profile>/host/` contain raw C output.
The JSON command identifies the arguments to the temporary executable. Use the profile command above to rebuild it.

A `DIFF` identifies a behavior difference, even on a successful run. The [runner](replay.py) requires the exact
known differing fields and values, checks fixture success separately and exits nonzero for unexpected results.
The [TLC driver](modelcheck.py) requires a completed clean search for controls and a trace with the named
invariant violation for every expected counterexample. A parser error cannot satisfy either check.

## PR 1844

[Save on the selected side](https://github.com/RadioFoundry/RadioFoundry/pull/1844) ·
[issue 1843](https://github.com/RadioFoundry/RadioFoundry/issues/1843) · `run.sh 1844` · `daa43ebbe`

The [dual-watch rules](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/ux/dual-watch.md#L16-L21)
give the selected side ownership of the edit. [Lean](Rules.lean) checks that updating one channel leaves the other
alone. [DualWatchState](DualWatchState.tla) lets the receiver hop before capture. Using the tuned channel violates
`Ownership` for both a permanent contact and a power save.

In W3-K, start dual watch on A, select B, hold #, focus TG 9, wait 150 ms and hold OK. On the base the screen
identified B (4), the receiver was on A (1), and the write went to 1. The simulated calls on B then A went to
201 then 9. On the PR the write went to 4 and the calls went to 9 then 201.
All 32 D5–D12 and W0–W7 replays on the two layouts agree with the expected behavior on this PR.
The six Q cases below test a different ordering. Four still differ on both revisions.

## PR 1845

[Apply the new DMR timeout](https://github.com/RadioFoundry/RadioFoundry/pull/1845) ·
[issue 1554](https://github.com/RadioFoundry/RadioFoundry/issues/1554) · `run.sh 1845` · `b84655261`

[Settings](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/17-settings.md#L72)
and [the DMR rule](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/dmr-voice.md#L78)
give a nonzero channel override precedence. Lean's `limit` evaluates the effective limit.
[SettingsLifecycle](SettingsLifecycle.tla) separates the setting, displayed countdown and call engine.
An idle change followed by PTT violates `Timeout` when the call still uses the previous configuration.

S1 changed 180 to 30 seconds without leaving the channel. The view read 30 on both revisions.
The applied value changed from 180 on the base to 30 on this PR. The simulated cutoff moved from 180,250 ms
to 30,450 ms. S1–S8 include FM, a 45-second override, reselecting, enabling and disabling the timer, and the
Settings menu on two layouts. Six of nine differed on the base. All nine match here. The 50 ms sampling and
182-second horizon only establish what happened within that window.

## PR 1846

[Keep the monitor on its own side](https://github.com/RadioFoundry/RadioFoundry/pull/1846) ·
`run.sh 1846` · `cf35cd1a4`

[StopWatch](StopWatch.tla) compares stops with the receiver on A and on B. The `transfer` variant carries A's
monitor to B and violates `Separate`. In Em00, enable digital monitor on A only, select B, stop while tuned to A
and supply an unrelated call to TG 888. On the base, B's latch, active monitor and receive filter were all on
and the simulated call was accepted. On the PR all three were off and the call was classified as other traffic.
Two of four Em cases differed on the base. Both stop paths and both receiver positions match on the PR.
The Et cases below involve a separate setting lifetime question.

## Deferred save

The [talk target lifetime](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/09-dmr.md#L61-L72)
allows a temporary selection until Back or a channel change. [DeferredSave](DeferredSave.tla) reuses the original
hold, write, send and ownership checks. Queue a permanent TG 9 on B, choose TG 888 on A, complete B's job, then
call on A. TLC finds a call to 201 even though B was written correctly and A's stored contact never changed.
[Check.lean](Check.lean) proves why the stored records and selected channel alone cannot determine the next call.

| Host case | Action | Expected and observed on both base and 1844 |
|---|---|---|
| Q00, Q10 | Complete the job first, then select TG 888 on B or A | Both calls go to 888 |
| Q01, Q11 | Choose 888 on B or A before completion | Expected 888, observed 9 on B and 201 on A |
| Qkeys-K, Qkeys-M | In Talk target mode, hold #, Down, hold OK for TG 9, then Up to the private contact before polling storage | The toast names the private contact. The next simulated call uses group 9 |

The service and keypad tests deliberately control the worker order. They establish a reachable effect of the C
handlers, with no estimate of hardware frequency. Inspect [save_target_job](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/ui/ui_svc_storage.c#L1457-L1499),
the selected-side clear request and the reload triggered by a changed codeplug serial. These tests do not isolate
the contribution of each operation. A fix should preserve a newer choice even if the original save succeeded.

## Stopping with temporary changes

Et00–Et11 set temporary TG 9 and power index 0 on B. The keypad stop keeps them on either receiver phase.
The debug stop keeps them when tuned to B. When tuned to A it calls TG 201 at index 2 instead (Et01).
Leaving and reselecting restores 201 and 2 in every case. The same result occurs on the base and PR 1846.

[The UX text](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/ux/dual-watch.md#L20-L21)
and [the feature table](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/radio-features.md#L143)
say to drop both sides' changes. [The existing host test](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/tests/host/radioFeaturesTest.c#L2620-L2633)
expects retention on the selected channel. Et uses the test's policy. Lean's `phaseConflict` and TLC's
`Independent` exclude receiver-dependent outcomes under either policy. Compare the order of retuning and
invalidating `dual_keep` in `dual_request` and `scan_stop_asked`.

## Coverage and proof limits

The reference C is [upstream 2eab66fd0](https://github.com/RadioFoundry/RadioFoundry/commit/2eab66fd09136876a81320e99cf3f962f223ba16).
The base has 33 differing observations in 109 cases, including repeated timings and layouts.
Each bounded model has a passing control. The counts below cover the complete control search only.

| Model | Distinct states / depth | Scope and remaining limits |
|---|---|---|
| [SettingsLifecycle](SettingsLifecycle.tla) | 64 / 5 | S1–S11. Four timeouts, two overrides, FM/DMR. [1534](https://github.com/RadioFoundry/RadioFoundry/issues/1534) did not reproduce after a clean restart on stored DMR memory. No abrupt power loss. |
| [KeyDispatch](KeyDispatch.tla) | 34 / 9 | K1–K9. One alternate target. [1391](https://github.com/RadioFoundry/RadioFoundry/issues/1391) did not advance again. Home and Quick failed to retain the stepped target under the [general guide](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/05-keys-and-navigation.md#L108-L110). Picker save worked. K10ms/K20ms check debounce separately in Lean and C. |
| [MenuNavigation](MenuNavigation.tla) | 184 / 10 | M1–M9. Brightness, a disabled row, incoming call, Back, long Back and clean restart. The [editor rules](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/17-settings.md#L11-L25) matched. One nested group. |
| [DualWatchState](DualWatchState.tla) | 52 / 6 | D1–D12 and W0–W7. [1057](https://github.com/RadioFoundry/RadioFoundry/issues/1057) followed the [collision rules](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/ux/dual-watch.md#L135-L147). The zone key skips A. The menu can select A. Single receiver, talk back off. |
| [DeferredSave](DeferredSave.tla) | 11 / 6 | One permanent write and at most one newer temporary choice on A or B. |
| [StopWatch](StopWatch.tla) | 12 / 2 | One stop, two receiver phases, two routes, three kinds of changes. |

Four deliberate runs show what a weaker check can miss. Each row uses exactly the same faulty transition
with two sets of predicates. The new predicate must produce a counterexample.

| Variant | Weaker checks that pass | Additional check | Evidence |
|---|---|---|---|
| lostInput | Timeout, Monitor | Accepted | Model mutation. Consistency alone misses a discarded edit. |
| dropDraft | Committed, Disabled, Exit | Preserved | Model mutation. The old check could lose the draft during a call. |
| clearNewer | Ownership, ZoneRule, Destination | Latest | Reproduced in C. The correct side can call the wrong target. |
| discardBoth | Separate, Independent | Retain | Policy contrast. Phase independence cannot choose the intended policy. |

[The host harness](operator.c) links the real UI, storage jobs, input engine and radio state machine with
the project's test doubles, synchronous request dispatch, simulated flash and synthetic channels. It samples
draw calls and state, with no claim about clipping, physical audio, scheduling frequency or RF.
Lean proves properties of the rules. TLC explores finite models. The C comparisons are separate evidence.

## Operator follow-ups

Each standalone runner uses the same pinned firmware and synthetic fixture.
Run `bash formal/operator/<directory>/run.sh` from the proof checkout.

| Directory | Check |
|---|---|
| [deadline](deadline/) | Call-back, direct selection and one-shot expiration |
| [watch](watch/) | Selected-side edits, talk back and clean restart |
| [retune](retune/) | Whether a private reply follows a change of frequency |
| [scan](scan/) | Nuisance skip and independent scan and reply timers |
| [records](records/) | Existing and new records, write failures and cancellations |

## Operator checks for lists, settings, audio and illumination

| Directory | Evidence in the runner |
|---|---|
| [recent](recent/) | Highlighted row, published focus, simulated header and terminator during reordering |
| [messages](messages/) | Duplicate names, group bit, missing name, drafts, inbox identity and eviction |
| [persistence](persistence/) | Save deadline, startup on memory or VFO and key storage |
| [assignment](assignment/) | Short and long raw key input after pending, failed or completed storage jobs |
| [audio](audio/) | Software volume, mute, monitor, scan and receive gates |
| [squelch](squelch/) | All values of channel byte 0x37 through the actual decoder and radio |
| [display](display/) | Wake, dim, timeout, battery limits, lock and clean restoration |

## Selection and key handling

| Directory | Evidence in the runner |
|---|---|
| [queued](queued/) | Compare the selected pane, receiver and next call across a zone change and a full request queue |
| [escape](escape/) | Inventory reachable screens and check focus, parent navigation and long Back at a bounded depth |
| [dialogs](dialogs/) | Step a talkgroup, hold OK, leave a dialog and revisit the channel on three key maps |
| [firstvfo](firstvfo/) | Empty and previously set VFO frequencies on B during both receiver phases |
