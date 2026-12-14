<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Leaving a dialog and saving a talkgroup

Run `bash formal/operator/dialogs/run.sh` with the [host prerequisites](../README.md#reproduce).
All C inputs come from `2eab66fd09136876a81320e99cf3f962f223ba16` and a synthetic channel.
The runner reads the selected button bits and action rows from the DM-1701, DM-32
(shared by DM-36) and DB25-D microphone maps. It feeds 80 ms taps and 820 ms holds
through the real input engine on one common host display. It does not sample hardware.

## What should survive?

The [Home rule](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/05-keys-and-navigation.md#L106-L114)
lists the talk target among temporary changes that holding OK should save.
The [DMR table](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/09-dmr.md#L61-L70)
describes making a **focused** contact permanent. Holding OK on a picker row
is a distinct control in the [base cases](../README.md). All three groups used here are stored contacts.

Start with group 201. Set Home arrows to Talk target. Tap Up for 9 or Down for 3100.
Optionally hold OK on Home. Open the menu, Quick, the picker or Quick with a power edit,
then leave using Back. In two other variants change power before the optional save,
then open the menu or Quick. Decode a simulated voice header after closing the dialog
and again after leaving memory 4 for memory 1 and returning. Check the screen,
live target, contact field, stored power and write count separately.

[Dialogs.lean](Dialogs.lean) checks both directions, six dialog paths, two hold choices
and three layouts. The control enforces the Home rule. The extra-step variant changes
the active group during a hold. The lost-save variant retains the change only until
the channel changes. Both mutants violate 36 of 72 scenarios. [check.py](check.py)
compares all three predictions with the same [host traces](probe.c).

* [1390](https://github.com/RadioFoundry/RadioFoundry/issues/1390) asks for retention across dialogs.
  All 72 first calls used the stepped target, including the 36 without a hold.
* [1391](https://github.com/RadioFoundry/RadioFoundry/issues/1391) describes an extra step.
  All 36 holds produced exactly one hold and zero taps. The extra step did not reproduce.
  Every revisit used group 201. With just a target change the 24 holds said
  “Nothing to save”. With a prior power change the 12 holds said “Saved to channel”
  and wrote power alone. This matches the lost-save variant under the Home rule.
  Resolve the intended scope of a Home save before changing that behavior.

[ui_talk_step](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/ui/ui_app.c#L1119-L1155)
sets a manual target. [ui_try_save_channel](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/ui/ui_app.c#L984-L1004)
checks the channel change flags. [save_channel_job](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/core/ui/ui_svc_storage.c#L1205-L1261)
copies power among other fields and has no contact assignment.

## Key controls

Three additional traces per map check the [key reference](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/05-keys-and-navigation.md#L11-L37).
Holding # on DMR Home opened the picker. OK then 3 opened Recent. This follows the detailed
table and conflicts with the introduction. Selecting the dimmed “In contacts” row
gave an explanation and changed no settings or channel data, posted no job and sent
no frames. Holding Down on the handhelds produced a hold and one repeat.
The microphone maps the same short direction to its star key, whose hold opens Quick.
This samples specific mappings, with the microphone lock disabled as on the board.
See [escape](../escape/) for logical navigation and [navigation](../navigation/) for editor lock.
