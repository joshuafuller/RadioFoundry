<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Settings restart boundaries and DMR monitor scope

Run from the repository root:

```sh
bash formal/operator/persistence/run.sh
```

Requires git with revision `2eab66fd09136876a81320e99cf3f962f223ba16`,
Lean 4.36.0 (the adjacent toolchain), Bash, a C compiler, GNU make, tar and
flock. The runner archives that revision into a fresh temporary directory and
serializes its host build through the shared build lock. It prints the temporary
location and retains the model oracle, compiler output, host output and synthetic
quick-key image there. The adjacent operator fixture and host makefile supply
fake hardware, synthetic channel records and actual UI, settings and DMR core.
No firmware source is changed.

The independent rules are documented in `docs/user/17-settings.md` (automatic
settings persistence, Monitor by default and Keys), `docs/user/09-dmr.md`
(Digital monitor and group filtering), `docs/user/07-channels-zones-vfo.md`
(VFO mode persistence), `docs/spec/settings-store.md` section 2 (2000 ms quiet
save versus immediate flush), and `docs/spec/ui.md` section 3.1 (key defaults
and invalid assignments).

`Rules.lean` proves that interrupted edits restore the old value, committed
edits restore the edited value, and the startup monitor preference applies to
stored DMR memory channels while excluding the VFO. It emits twelve combinations:
DMR memory/VFO, edit Off/On from the opposite saved baseline, and interruption,
clean flush or automatic save. A deliberate mutation that restores an uncommitted
RAM edit has a checked counterexample. These are finite specification laws;
Lean does not verify the C implementation.

For each emitted case, the C fixture saves a baseline, edits Monitor by default,
and checks the settings record sequence has not advanced at 1999 ms. It then
reinitializes storage and settings at that boundary, after an explicit clean
flush, or after polling at 2000 ms. It checks independently the loaded settings
bit, UI preference getter, selected DMR mode/VFO, applied call filter and visible
radio latch. Synthetic DMR headers and voice bursts for unrelated TG 3100 must
actually enter the accepted or other-group receive state as appropriate. Manual
monitor then accepts that same group while leaving the saved preference intact.

Issue [#1534](https://github.com/RadioFoundry/RadioFoundry/issues/1534) motivates
the startup contrast. With the preference saved On, a stored DMR memory channel
starts with digital monitor active; a DMR VFO starts filtered. This is the
explicit VFO exclusion in `hear_all_tick` in `core/ui/ui_app.c`. The documented
preference says DMR **channel**; this experiment records its VFO scope rather
than claiming that the preference disappeared. A manually enabled VFO monitor
is temporary and is not the stored startup preference.

The key scenario uses separate writer and reader processes. The writer assigns
Monitor toggle through the UI service, observes the applied input action before
the queued write, rejects an invalid assignment without losing the valid one,
and drains the actual storage job. The synthetic codeplug backend's saved slots
are serialized to a temporary image. The reader imports only those slots into a
fresh process, then observes the UI function and applied input map, dispatches
the resulting action and receives unrelated TG 3100. An invalid stored byte then
reloads as Default and the board's raw Monitor action. This checks the key
assignment lifecycle over a synthetic durable codeplug, not physical key flash.

Limits: the settings restart retains simulated NOR bytes and reinitializes
storage, settings, radio and UI; it does not cut a write in progress, simulate
an electrical brownout or reboot hardware. The interruption is just before the
scheduled flush begins. Polling is called explicitly rather than scheduled by an
RTOS. Keys use the existing RAM codeplug backend with a file handoff between
processes, so the actual codeplug sector persistence implementation is outside
this proof. UI observations are getters, input mapping and radio view, not a
screen capture or physical key navigation. DMR acceptance is the real call
stack's state after synthetic bursts, not RF reception or audible speaker
output. Existing timeout, battery saver, audio, backlight, channel edit and
talkgroup override cases remain in their separate fixtures.
