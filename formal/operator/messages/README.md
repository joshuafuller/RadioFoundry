<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Contact and message identity during list changes

From the proofs checkout run `bash formal/operator/messages/run.sh` with
the [parent prerequisites](../README.md#reproduce). The live UI and DMR
services are extracted from `2eab66fd09136876a81320e99cf3f962f223ba16`.
Only the archived host fixture's contact table is extended. DMR, the data
core, SMS, contact editing and the keypad capability are enabled. APRS is
off. All messages and voice calls go to the simulator only.

[Contacts](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/09-dmr.md#L162-L168)
defines one-call PTT and the actions menu. [Messages](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/10-messages-and-signaling.md#L23-L73)
specifies open-message identity, deletion, reply, backspace, composition and
PTT. The [DMR target order](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/dmr-voice.md#L52-L66)
gives the focused target priority and the configured group as fallback in
this fixture. The consistency property is that revisiting the same row with
the same message state must not silently change the call destination.

Each `case-<layout>-<input>-<op>.log` is one fresh process. Layouts 0 and 1
use the color and monochrome fixtures. For ops 0–4, OK then 1 opens Contacts.
Inputs 0–3 select respectively group 3001 Twin, private 9994002 Twin,
private 9994003 without a name, and private 3001 Twin. The last and first
share the same name and numeric ID. The group bit matters.

| Op | Input or action | Expected and observed |
|---|---|---|
| 0 | PTT from the selected contact | The decoded voice header matched the row's ID and type |
| 1 | # then 3, send the OK preset | The data header matched the selected contact |
| 2 | Write AD, Back to A, long Back | Home, no simulated frames |
| 3 | Another message arrives while composing a preset | The preset still went to the selected contact |
| 4 | Write AD, Back to A, OK | The data header matched the selected contact |
| 5 | PTT in the original message | The original sender even after replacement |
| 6 | Reply OK in the original message | The original sender while present. No frames after replacement |
| 7 | Delete the original message | Removes only that message. Returns to the list without deleting a replacement |
| 8 | Empty Messages | No messages yet |
| 9 | Down then Up before PTT | Same sender at capacity. Channel group 201 after replacement |

For ops 5–7, open a private message from Joe (9991234) using OK, 2, OK.
Inputs 0, 1, 3 or 4 are counts of subsequent messages from other senders.
Op 9 compares inputs 3 and 4. Real synthetic IP text bursts enter the data
service. The inbox holds four messages. `check.py` checks the inbox ID,
display, saved focus and voice or data headers. The data group bit and
destination bytes follow `parseHeader` in `core/dmr/dmrData.c`. It checks
outgoing recipient identity, not text decoding, delivery or confirmation.

## Two identical deleted screens can issue different calls

After four arrivals the original screen reports “Message deleted”. Pressing
PTT immediately addresses private 9991234. Moving Down and Up first leaves
identical rendered text and row but addresses group 201. This reproduced on
both layouts. A text reply in the deleted state sent nothing. The user guide
does not specify whether PTT should be blocked or revert to the channel
when an open message disappears. Either choice should be consistent.

`msg_target_of` and `msg_target` in `core/ui/ui_menus.c` resolve a surviving
inbox ID. `update_focus_target` in `core/ui/ui_app.c` clears focus when that
lookup fails. Row movement calls it. In the direct PTT traces the index
was already −1 while the cached focus still named the deleted sender.

`Recipient.lean` contrasts identity by ID and type with a first-name-match
fault (8 of 35 cases) and stale focus after replacement (1 of 35 cases).
Across 70 host schedules only the latter mutation matched both observed
differences. These counts refer to deliberate test inputs. No earlier
passing release or physical radio was tested.
