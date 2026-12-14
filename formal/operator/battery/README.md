<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Battery saver: permission versus master enable

Run from the repository root:

```sh
bash formal/operator/battery/run.sh
```

Requires Bash, git with commit `2eab66fd09136876a81320e99cf3f962f223ba16`
available locally, Lean 4.36.0 (the adjacent toolchain), a C compiler, GNU make,
Python 3, tar and flock. The runner archives that C revision into a fresh `/tmp`
directory, builds with the shared `/tmp/rf-build.lock`, and leaves logs there.
No firmware source is changed. The neighboring operator harness and host makefile
provide fake hardware, synthetic codeplug records, and the actual UI/core linkage.

Issue #1794 expects the channel details row to show Off whenever the global saver
is Off. The documented runtime contract is different: Settings > Power saving >
Battery saver enables idle FM receiver duty cycling; a channel marked "no battery
saving" vetoes it. See `docs/user/16-battery-and-power.md`, Battery saver.

`Rules.lean` proves the corresponding Boolean resolution for all inputs: global
Off always disables saving; the channel veto always disables saving; saving needs
both global On and channel permission. The deliberately faulty OR resolution has
a checked counterexample: global Off plus channel permission incorrectly enables
saving. Lean emits the four expected cases consumed by the actual C host fixture.
This is a small mathematical specification, not a proof of the C implementation.

The C fixture reads the actual `SCR_CHANNEL` item callback, then observes the fake
receiver's sleep callback during 13 seconds of idle FM time. It flushes settings,
reinitializes storage/settings and the core, and repeats the sleep observation.
Each case starts in a fresh process. The synthetic channel record remains in the
fixture's RAM across that core restart.

| Global | Channel no_eco | Channel row | Receiver sleeps, before/after restart |
|---|---|---|---|
| Off | false | On | No / No |
| Off | true | Off | No / No |
| On | false | On | Yes / Yes |
| On | true | Off | No / No |

Focused run on 2026-12-14 passed all four C cases (12 assertions each), the Lean
laws, and the deliberate fault witness. Thus global Off with a channel row of On
is reproduced as a display/meaning mismatch with the issue's expectation; the
receiver does not actually sleep. The UI uses `!ch->no_eco` in
`core/ui/ui_menus.c` (`CE_ECO`), while `save_allowed` in
`core/radio/radio_sm.c` checks both `rx_save` and `no_eco`.

Limits: the pinned C is newer than the reporter's `5ee99d59`; this does not prove
that older binary's behavior. The channel row is obtained through the real UI
item callback, not physical key navigation or a screenshot. Restart covers saved
global settings and core reinitialization, not channel flash persistence, a power
cut, or a physical DM32. No Web CPS field behavior, DMR behavior, RF wake timing,
or electrical power consumption is established. The host board supplies a fake
sleep-capable receiver; hardware support is assumed. No fix to the UI label or
firmware is included.
