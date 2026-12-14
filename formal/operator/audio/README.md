<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Operator volume, squelch and audio routing

Run `bash formal/operator/audio/run.sh` from the repository root. It writes
control, mutation, compiler and host transcripts to the temporary directory it
prints. Lean uses the adjacent pinned toolchain. The host executable is built
from a disposable `git archive` of
`2eab66fd09136876a81320e99cf3f962f223ba16`, with the shared operator fixture and
host makefile. Builds take the shared build lock and use four low-priority jobs.
No production code, device, captured audio or firmware artifact is modified.

## Contract and checks

`Audio.lean` proves mute suppresses the modeled audible result, channel changes
restore the base squelch, and a volume override takes precedence over a knob
hold. Its bounded control enumerates all 17 volume steps, both route types,
wanted and unrelated digital calls, monitor, transmit exclusion, both digital
voice implementations, squelch 0/1/5/9, and 12 noise readings including exact
opening boundaries. The independent volume lookup checks rounding, overrides,
held levels and soft preferences. The deliberate mutation admits an unrelated
digital call without monitor; the runner requires a counterexample and failure.

`probe.c` sends synthetic actions through the pinned real input/UI/radio core,
using the shared fake board and RF event fixture. It compares the screen's
rendered volume number (Muted at zero), rendered Home squelch, UI view, radio view and applied HAL gain for every step;
changes volume through its real editor; checks knob override/hold/release,
one-percent filtering and exact mute/full-scale endpoints. It opens Quick's
squelch editor, sets a temporary channel level, and checks restoration on
channel changes. All nine nonzero squelch levels test noise immediately below
and exactly at the opening line, inside the closing hysteresis and at the
closing line for one/two polls. Monitor, squelch zero, idle and an idle scanning
hop are checked. Wanted/unrelated DMR calls and digital monitor are replayed
with PCM voice and modem voice, checking the configured listen filter, receive
state, board speaker route and PCM gate. Mute must set gain zero while routing
can remain active. The host checks implement concrete instances of the Lean
contract; this is not a formal refinement proof or C verification.

## Sources and limits

The clean-room contract uses the pinned MIT source and its public
`docs/spec/radio-features.md` (scan, squelch, software volume),
`docs/user/05-keys-and-navigation.md` (temporary changes), and
`docs/user/08-fm.md` (Quick squelch and monitor). Every RF message and audio
buffer is synthetic. The original fixture's codec produces silent PCM; a gate
and gain assertion establishes routing decisions, not acoustic audibility,
volume calibration, intelligibility, RF sensitivity or speaker hardware.

The pin's `channel_t` has no stored FM squelch field. Therefore the historical
#1310 scenario (radio default 5 versus a memory stored at level 1, saving level
3 and revisiting) cannot be represented honestly by this replay. Quick's
level-1 temporary override versus default-5 restoration is tested explicitly;
per-memory codeplug squelch decoding, persistence and second-receiver behavior
remain unproven. No later patch is silently substituted for the pinned source.
The model abstracts scheduler timing and carrier history: only the host replay
checks the two-poll close boundary. Voice-peak extension, RX-tone debounce,
beep mixing, APRS mute, other digital protocols and dual-receiver arbitration
are outside this bounded proof.

The separate [decoder replay](../squelch/) tests the channel byte directly
and follows the result through Home and the radio gate.
