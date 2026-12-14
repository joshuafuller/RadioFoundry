<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# The channel squelch byte does not reach the radio

Run `bash formal/operator/squelch/run.sh` with the [parent prerequisites](../README.md#reproduce).
All code comes from the Git archive of `2eab66fd09136876a81320e99cf3f962f223ba16`.
This check builds on the [audio replay](../audio/) by adding the pinned
codeplug decoder in a separate host process.

The [channel format, section 7.3.3](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/open-firmware-cps.md#L421-L451)
distinguishes the radio default (byte 0) from explicit levels (1 through 21)
at offset 0x37. Its rule for a larger byte is level 10. The [FM guide](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/08-fm.md#L34-L39)
places the current SQ level on Home and specifies 5 as the default.
The smallest useful requirement for [issue 1310](https://github.com/RadioFoundry/RadioFoundry/issues/1310)
is that an explicit level can affect the receiver independently of that default.
The test does not prescribe how a 21-step wire scale maps to nine radio steps.

* `Squelch.lean` checks every byte against the format. Its mutation discards
  the field. The proof shows why an identical decoded value cannot later
  distinguish a default 5 from an explicit 1 using only that value.
* The first process uses the host test board in `codeplugPowerTest.c`. It
  encodes a synthetic FM memory and varies only 0x37, comparing the complete
  zero-initialized `channel_t` from `codeplug_openfw_decode` against byte 0.
  The power control changes 0x19 instead. Only decoded synthetic structures
  cross the local pipe. The second process selects each decoded memory after
  tuning elsewhere, captures Home and the configured threshold, and presents
  the simulated receiver with noise 60. No physical sound is measured.
* All 256 records decoded identically. The power control changed from 0 to 2.
  Every load showed SQ5, threshold 52 and a closed gate. With raw byte 1 or 2,
  Quick to SQ1 changed the threshold to 64 and opened the gate. Leaving and
  returning restored SQ5. `decode.log` and `host.log` contain the comparison.

The pinned `core/codeplug/codeplug.c` decoder does not extract this channel
byte. The radio restores its base squelch on selection in `core/radio/radio_sm.c`.
This demonstrates a read and application gap. Writing via a particular CPS,
per-channel save semantics and a proposed scale conversion remain separate
questions. No historical comparison is made.
