<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Scan skip, resume and reply timers

This standalone host replay covers [issue 1515](https://github.com/RadioFoundry/RadioFoundry/issues/1515) at
firmware pin `2eab66fd09136876a81320e99cf3f962f223ba16`.

From the proof checkout:

```sh
bash formal/operator/scan/run.sh
```

Requirements: Git with the pin available, Lean selected by the adjacent
`lean-toolchain`, Bash, a host C toolchain, GNU Make and flock.
The runner archives the pinned C into a temporary directory and uses the existing
operator host harness. It serializes compilation with `/tmp/rf-build.lock` and
`nice make -s -j4`. The firmware files in the checkout are never built or modified.
The printed temporary directory contains `control.log`, `fault.log`, `build.log`,
`host.log` and the executable `probe`. Logs are deliberately outside the repository.

## Rules and implementation

* `docs/user/12-scan.md`, How the scan moves: zone order skips empty records and
  codeplug skip flags; held Monitor pauses; a signal holds and its end starts the
  configured resume delay. Scan actions: nuisance delete lasts until stop.
* `docs/spec/radio-features.md`, section 2 and its setting table: `scan_delay_ms`
  owns the post-signal wait; nuisance moves immediately; STOP stays; a new scan
  needs another eligible channel. The user's 2-second description is the default,
  so the spec is authoritative for nondefault delay values.
* `core/radio/scan.c`: `scan_poll` owns LISTEN/HOLD/RESUME/PAUSED and exact delay
  comparison; `scan_next_pos` implements eligibility, wrap and exhaustion;
  `scan_tuned`, `scan_end` and `scan_begin` clear per-stop or per-session history.
* `core/radio/radio_sm.c`: `scan_usable`, `scan_request`, `scan_step` and
  `scan_service` connect eligibility, skip, tuning and reception. `scan_step` explicitly
  cancels the previous reply before zone/VFO retuning, with a #1515 comment.
  The reply-active scan hold applies only to dual watch, excluded here.

## Inputs and checks

The matrix varies delay **0 / 2000 / 30000 ms**, reply **0 / 1 / 10 seconds** and
skip **off / on** independently. Every case receives synthetic TG 9 on channel 4
(default TG 201, listen list containing TG 9), ends it, and checks HOLD then RESUME.
With skip, the channel moves immediately. With no skip, it waits the configured
delay, checking one poll before the boundary where nonzero. Both paths reach
channel 6, with identical RF/CC/timeslot/default TG but no TG 9 listen-list member.
A TG 9 header there must not play or produce HOLD. Subsequent quiet wraps must not
inherit a 30-second delay. Empty channel 3 and codeplug-skipped channel 2 never
appear. A skipped channel 4 is absent; the no-skip control revisits it.

Each case prints time, actual hardware frequency, channel, position, scan phase,
phase origin, last tune time, skip count and DMR reply/state. Further C checks
cover Monitor pause beyond 30 seconds and release, nuisance exhaustion, restart
clearing skips, one-channel start refusal, STOP, and RAM-only core reboot.
Direct scan-engine checks distinguish delay-minus-one from the exact boundary,
a returned signal entering HOLD and tune resetting the old timer/history.

`Scan.lean` proves that a hop which cancels the old reply cannot make a nonmember
call play, proves the inclusive resume deadline, and proves that a hop preserves
the skip set. It runs 198 independently varied schedules. An intentionally broken
hop retains `replyUntil`; the same nonmember assertion must fail. This expected
failure is a model sensitivity control, not an observed firmware bug.

## Evidence limits

This is deterministic host C with a synthetic modem and no physical radio or RF.
It checks zone scanning in carrier resume mode with priority disabled. It does not
claim VFO frequency sweep, time/stop resume mode, priority revisit, mixed-mode
same-frequency disambiguation, asynchronous hardware timing or flash durability.
Restart means resetting the radio state machine against the in-memory fixture,
not power removal or an MCU reboot. Model clocks abstract receiver scheduling;
C observes time at the existing 5 ms simulated scheduler and radio poll cadence.
No earlier revision is tested, so no regression attribution is made.

## Reading the result

Expected: all 18 C matrix rows and the edge cases pass, the Lean control has zero
violations and the deliberately stale reply variant has nonzero violations.
Actual values are the `CASE`, `held`, `call-ended`, `skip-hop`/`resume-hop`,
`successor-unwanted`, `sweep` and lifecycle records in `host.log`; the final runner
PASS is emitted only if every assertion matches. A skip request updates the tuned
channel synchronously, while the published DMR reply flag can remain from the
previous view until the next tick. The replay records this immediate state, then
checks reply cancellation after 25 ms, before injecting the successor's header.
The unwanted TG 9 reception is checked independently through the actual DMR
receive state; a display refresh alone cannot satisfy it.

For a 30-second no-skip case, the expected resume deadline is the printed
`call-ended phase_ms + 30000`; for a skip case the hop timestamp equals the
request timestamp. The C checks accept only the first eligible radio poll after
the deadline. Quiet successors and wraps have the normal 150 ms dwell, with no
RESUME/HOLD time. This replay can establish that #1515 does not reproduce on this
pin for these inputs; it cannot establish the historical issue's introduction or
prove every hardware/scan-mode combination.
