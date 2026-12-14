<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Encrypted group reception across watch modes

[Issue #1866](https://github.com/RadioFoundry/RadioFoundry/issues/1866) compares
two receiving handsets. Hold the receiving channel and the incoming call fixed.
Once the receiver is tuned to that channel, does watch mode alone change which
groups it accepts or which voice frames reach the decoder?

## Run

Use the [operator prerequisites](../README.md#reproduce) and run from the proofs checkout.

```sh
git fetch --no-tags https://github.com/RadioFoundry/RadioFoundry.git \
  8f7eabcccb6a5781485450b6b233072cdc2c7e7b \
  0a3e13537553f856169f91c2b4484d56bccecc63
formal/operator/watchrx/run.sh
```

The script prints the results directory. Each revision has its own host.log.
Run a single row from that directory with the six columns from oracle.txt.
For example, the listed group with monitor off and a standard AES header on
the original revision in Single Watch uses the following arguments.

```sh
./8f7eabcccb6a5781485450b6b233072cdc2c7e7b/probe 0 0 0 1 1 1
```

## Rules and inputs

The [group and privacy rules](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/docs/spec/dmr-voice.md#L25-L33)
distinguish a group that passes the listen filter from encrypted voice with an
[opening header and matching key](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/docs/spec/dmr-voice.md#L254-L261).
The [channel selects its own key ID](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/docs/spec/channel-modes.md#L163-L169).
[Dual watch](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/docs/spec/radio-features.md#L115-L145)
can put the receiver on the other side. These cases start a fresh call while B is tuned
and no reply or post-call wait is active. A [rejected group ends the probe](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/docs/spec/radio-features.md#L85-L92).
Check admission after the first header, skip input while tuned away, and
require uninterrupted B reception only for admitted calls. The model abstracts
the remaining dwell after rejection. The host log counts off-channel slots as
away and measures the final privacy and PCM flags separately.

| Column | Values |
|---|---|
| mode | 0 single B, 1 selected B after B → A → B, 2 same return to B while A stays selected |
| group | 0 listed TG 9, 1 channel target TG 201, 2 TG 9 with B's list removed |
| monitor | 0 off, 1 enabled on B before the first hop |
| kind | 0 clear, 1 AES 0x25, 2 AES alias 0x05, 3 missing PI header, 4 missing channel key, 5 other provisioned key ID in the same system |
| accepted | Expected group admission indicated by RDMR_RX versus RDMR_RX_OTHER |
| play | Expected recovery of all 18 synthetic frames at the decoder input versus zero |

Lean proves the matching-key requirement and listed-group rule and emits the
expected decisions. TLC checks the receiver's round trip, call header, privacy
header and one superframe. Three intentionally broken models ignore the listen
list in Single Watch, follow selection on a visit, or accept another key ID.
Each must violate its specified invariant. The models describe the policy.
The fresh host process for each row independently exercises the pinned C
implementation through the channel tag and traffic record readers,
radio_aes_configure, the DMR call stack, AMBE frame handling and the fixture
decoder callback. The check compares the bits of each frame in sequence.

## Limits

This is local simulation using generated test data. It uses the firmware's own
burst transform on the input side. It checks delivery and recovery within
RadioFoundry, with no independent interoperability claim. The host codeplug,
modem and audio devices are test doubles. The callback returns silence.
The test cannot assess speaker sound, hardware acquisition, marginal reception,
real codeplug contents, or what happens if the call starts during a hop.
The lost-header case omits the opening PI only. No actual device or transmitted
signal is involved.
