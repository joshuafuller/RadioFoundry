<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Navigation through inactivity key lock

The documented contract in `docs/user/05-keys-and-navigation.md` (Key lock)
allows auto lock during a menu task and held `*` to unlock from any screen.
This focused extension checks a brightness draft of 50% against an unchanged
100% setting: after 30 seconds of inactivity, digit 9 and held Back cannot
change the draft or escape while locked. Held `*` unlocks; OK can commit the
draft, or held Back can discard it and return Home.

Run from the repository root:

```sh
bash formal/operator/navigation/run.sh
```

Requires Python 3, Java, a host C compiler and make, flock, nice, and
`tla2tools.jar` at `~/.local/share/tla/tla2tools.jar` or `$TLAJAR`.
The pinned commit `2eab66fd09136876a81320e99cf3f962f223ba16` must be present
in the local object database. No network or firmware checkout changes occur.
The runner uses `git archive`, the existing `operator.c` fixture and `host.mk`,
and builds under `/tmp` with `flock /tmp/rf-build.lock nice make -s -j4`.

`Navigation.tla` enumerates both representative layouts and both endings.
The control must finish a complete TLC search with DraftSafe, Accessible and
Exit intact. Deliberate `inputLeaks` and `trapped` faults must produce
counterexamples to DraftSafe and Accessible respectively. The C replay follows
the same edit, inactivity, blocked input, unlock and ending trace through the
real input engine, UI and settings code, with 160x120 color/DM-1701 and 128x64
monochrome/GD-77 fixtures. Every combination runs in a fresh process.

The runner prints its `/tmp/operator-navigation.*` result directory. TLC logs
contain model results and counterexamples; four `replay-*.log` files contain
actual C assertions and their failure counts. A successful run ends with PASS.

Result on 2026-12-14: the focused command passed on its first run. TLC completed
the control and detected both deliberate faults. All four C replays reported
26 fixture checks and zero failures.

Limits: this is a finite trace check, not a proof of arbitrary navigation or
liveness. Thirty seconds is configured through the existing settings fixture,
not by navigating the Key lock menu. The model abstracts key timing and display
geometry; the C replay covers those two fixture layouts with 80 ms taps and
800 ms holds. Faults are model mutations, not claims of observed C defects.
No physical hardware, all-board layouts, PTT/Monitor exceptions, knob behavior,
persistent reboot behavior, or other auto-lock durations are checked.
