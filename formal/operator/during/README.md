<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# PTT before and after the incoming call ends

This extends the [destination comparison](../destination/). Open the picker and highlight the
default group 201 or a different private contact before an incoming group or private call.
Key PTT while the call is still playing, or after its terminator. Compare a disabled reply window
with a three-second one. Both representative keymaps run all combinations on upstream 2eab66fd0.

The [user guide](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/09-dmr.md#L428)
describes polite access. The specific direct-mode fixture follows the same busy refusal as
`tests/host/radioCoreTest.c` in `test_dmr_denied`. [Admission.lean](Admission.lean) checks that
this fixture must emit no destination while busy. It detects a deliberate fault that always admits.
After admission, the [focused destination rule](../destination/Destination.lean) applies.

Run `bash formal/operator/during/run.sh` using the [parent dependencies](../README.md#reproduce).
Files are named rx-LGPWE. The digits represent monochrome layout, group caller, private focus,
three-second window and ended reception. A zero selects the opposite case for that digit.

* All 16 busy cases returned the busy reason and emitted no simulated frames. After releasing PTT,
  leaving the picker and waiting 4.5 seconds the target was group 201.
* Twelve admitted calls used the selected ID and type. The remaining four reproduced the priority
  error with a live reply and the default group highlighted. The error also occurs when the row
  already had focus before reception. It requires no key movement during the reply.
* This is one direct-mode access policy. Timing within the last burst, physical channel behavior,
  and other access policies remain outside the check. The script records a mismatch against
  documented priority even when it agrees with the expected fault.
