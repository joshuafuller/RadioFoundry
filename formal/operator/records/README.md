<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Channel editor records and queued writes

Pinned C `2eab66fd09136876a81320e99cf3f962f223ba16`.
Synthetic host records only; no firmware changes, hardware or RF.

Run from the proof checkout:

```bash
bash formal/operator/records/run.sh
```

Requirements: Bash, Git with the pinned object, GNU make, a C compiler, util-linux
`flock`, and Lean selected by `formal/operator/lean-toolchain`. The runner archives
only the pinned firmware into a temporary directory and appends `probe.c` to the
existing `formal/operator/operator.c` fixture. It uses `host.mk` and the same archive
pattern as `destination/build.sh`; compilation is serialized with
`flock /tmp/rf-build.lock nice make -s -j4`. `RF_SOURCE_REPO` can select another Git
repository containing the pin. All sources are independent of local checkout paths.
Logs remain in the `Results in ...` directory printed at startup. Extracted build
sources are removed after success.

## Rules and implementation

The normative rules are pinned [UI specification §2.1](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/ui.md#21-channel-editor)
and the [user guide's Editing a channel](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/07-channels-zones-vfo.md#editing-a-channel):

- The editor changes a working copy; it writes nothing until save.
- Long OK saves; Back asks with keep-editing as default; long Back drops the copy.
- Save as new writes the copy to the lowest free number, preserving its original.
- Saving is a storage job; failure raises `UI_EV_SAVE_FAILED`.
- A codeplug serial change reloads the channel in use and drops quick changes.

The mapping is `chinfo_select`, `chinfo_key`, `ced_save`, and `ced_write` in
[`ui_menus.c`](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/ui/ui_menus.c),
`write_channel_post` and `write_channel_job` in
[`ui_svc_storage.c`](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/ui/ui_svc_storage.c#L1295-L1350),
and `UI_EV_SAVE_FAILED` handling in
[`ui_app.c`](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/ui/ui_app.c).

`Records.lean` proves failed completion preserves the records and successful
completion preserves unrelated records. Its executable checks 64 bounded
record/identity comparisons for existing target 4 or new target 3, selection 4 or 6,
success/failure and two draft values. The deliberate fault writes to the current
selection rather than the captured identity: the control has zero violations and
the fault has 12. This model is a specification control, not a translation proof of
C. The independent newer draft is exercised in C; the model does not represent the
editor's dirty marker or UI notification timing.

## C replay and observed results

Each case starts a new process. The source is DMR record 4, initially power index 2,
contact 1 (group 201), TS1, CC2. Through the real editor the replay selects power
index 1, contact 3 (group 9), TS2 and CC9. Row lookup only positions focus; ordinary
logical actions perform the edits. Both DM-1701 color and GD-77 monochrome layouts
are used, without claiming raw-key timing coverage.

| Cases | Expected | Actual at the pin |
|---|---|---|
| Existing and save-as-new, before job | No stored field changes | Stored arrays and usage bits unchanged; job pending; editor says `Saved channel 4` or `Saved as channel 3` |
| Successful completion, unchanged selection | Exactly target record changes | Independent codeplug reads match all four fields; every other record and usage bit preserved |
| Completion after changing memory and zone | Captured target remains the destination of the write | Selection moves to record 6 in zone Two; record 4 or new record 3 receives the captured fields; other records preserved |
| Completion after newer editor CC7 | Old job stores CC9; newer draft remains CC7 | First independent read sees CC9; saving again writes CC7 without re-entering it |
| Failed completion | Original records preserved and failure reported | No write/serial effect in fixture; `Couldn't write the codeplug: not saved` replaces the earlier success text |
| Reopen, reload, host reboot after success | Captured record fields retained | Four fields retained; active power, TS, CC and configured group-9 target checked for existing-channel cases without a selection switch |
| Long Back and short Back/discard | No queued write; original records unchanged | Both paths pass; short Back starts on keep-editing; returning to editing and then confirming discard also passes |

There are 24 record schedules: two layouts × two identities × success/failure ×
three interleavings (unchanged, switch zone/memory, newer draft), plus four cancel
traces. Successful paths assert the actual stored result separately from display
text. Failure paths assert the actual stored result and the eventual failure text.
The scripted checks all pass. This does not mean the broader storage lifecycle has
no defects.

### Reproduced recovery gap: retry after failure

`case-0-0-1-0.log` and `case-1-0-1-0.log` show an existing-channel save failing with
the original record unchanged. The editor still displays power M, Local, TS2 and
CC9. A second hold-OK, after the fixture permits writes, says `No changes to save`
and does not queue a job. `case-0-1-1-0.log` and its monochrome counterpart do the
same for save-as-new: editor identity 3 remains selected, but record 3 does not
exist. The switch-to-zone-Two variants also reproduce this. With an intervening
newer edit the retry does queue a job.

These retry observations are diagnostic output (`RETRY queued=...`), not assertions
that inability to retry is intended. `ced_save` updates `ced_orig` and the editor
identity immediately after posting, before persistence is known; the later failure
handler does not restore that state. The C behavior is reproduced. The cited
specification requires failure indication but does not explicitly prescribe retry
semantics, so classify the retry as a recovery gap requiring policy confirmation,
not a proven regression. The early success notice is likewise kept separate from
the final failure notice; the guide itself describes a background write with a
success notice. No earlier passing revision was compared.

## Evidence and limits

The successful run reports:

```text
records-model fault=false checks=64 violations=0
records-model fault=true checks=64 violations=12
PASS: Lean control, detected deliberate fault, 24 record schedules and four cancel traces (2eab66fd09136876a81320e99cf3f962f223ba16)
```

Files: `control.log`, `fault.log`, `build.log`,
`case-<layout>-<new>-<failure>-<schedule>.log`, and
`cancel-<layout>-<schedule>.log`. Layout 0 is color, 1 monochrome; new/failure are
Booleans; schedules 0/1/2 mean unchanged/switch/newer edit; cancel 3/4 mean long
Back/short Back with discard.

The host codeplug is the existing `radioCoreTest.c` array-backed implementation.
Write failure is its existing `cp_write_fails` switch; the test does not emulate a
partial flash write. `codeplug_reload` increments the fixture serial; reboot resets
the radio/settings/UI against the same retained array. These establish clean
record reuse and applied configuration, not physical flash restart durability or
power-cut atomicity. The existing fixture's free-channel provider returns 3;
free-slot search, exhaustion and insertion into a zone are untested. Save-as-new
opens the new editor identity, not a newly tuned radio channel. No applied-PTT
claim is made for a new unzoned record.

This fixture excludes actual persistent codeplug erase/program and
power-cut recovery, completion while other quick overrides change, foreign-codeplug
questions, tagged P25/NXDN/AES records and tag-copy failure, contact-record mutation,
and zone membership changes. Earlier D/W/Q/isolation cases cover other ownership
paths and are not rerun here.

### Testing a retry policy

The runner also uses `Retry.lean` and `retry.sh` to compare all twelve failed
jobs to a **proposed** policy. Only a successful write advances the baseline
used to detect edits. The original record has CC2 or is absent, the queued
draft has CC9 and a newer draft has CC7. With the deliberate fault, merely
posting the job advances that baseline. All twelve C observations matched
this early update. Eight attempts reported no changes. Four attempts with
a newer edit posted another job. This comparison recognizes the observed
behavior and tests how the proposed rule differs. No claim of a documented
retry guarantee or a second successful write follows from queuing a retry.
