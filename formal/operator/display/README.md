<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Display illumination and timer contract

Run `bash formal/operator/display/run.sh` from the repository. Requires the
parent's pinned Lean toolchain and the host C compiler. Temporary results include
`control.log`, `fault.log`, `build.log`, and `host.log`; the runner prints their
directory and fails if the deliberate mutation is not detected.

The source and documented rules are pinned to
`2eab66fd09136876a81320e99cf3f962f223ba16`:

* `docs/user/17-settings.md`, Display: requested brightness is 10–100%; dim is
  one fifth (implementation minimum 5%), then off at four times the timeout.
  Negative timeout settings mean dim only; zero means always on.
* `core/ui/ui_svc_storage.c`: setting writes clamp out-of-range brightness;
  invalid stored brightness reads as 100. `ui_apply_setting` separately uses
  100 for invalid direct UI values. Neither is the displayed percentage.
* `core/ui/ui.c`: a key wakes at the selected level, with the low-battery cap
  already applied. The first ordinary key while off only wakes; PTT, monitor,
  and emergency remain live. Radio activity uses the lesser of input idle and
  elapsed time since playable activity. Debug brightness override is temporary.
* `core/radio/battery.c`: dim/off comparisons include the exact boundary;
  low and critical battery cap light at 30%, and keypad light follows the
  selected brightness. This cap is independent of receiver battery saver.
* `docs/user/17-settings.md`, Keys and Power saving; `core/ui/ui_app.c`:
  auto-lock follows time without keys and is inhibited during transmission.
  Receive activity can keep illumination awake while keys lock. Receiver
  battery saver controls listening windows, not illumination policy.

`Display.lean` proves requested-value retention and activity clock reset and
exhaustively evaluates a finite product of brightness inputs, timeout modes,
clock edges, battery conditions and transmit conditions. The mutation changes
inclusive dim expiry to strict expiry; it must yield violations. This is bounded
policy checking, not an unbounded temporal proof or a proof of C refinement.

The synthetic host replay compiles archived production sources with the shared
`../operator.c` and `../host.mk`. Its build follows `../scan/build.sh`'s pinned
archive, serialized build and temporary-tree cleanup. A brace-balanced extractor
copies the pinned UI task's exact brightness, backlight write/wake/target
functions and key-dispatch block into the fixture. Display callbacks capture the
actual requested hardware percentages. The RTOS input idle source and
`radio_backlight_pct` publication/locking boundary are replaced with synchronous
fixture values; the latter calls the real battery policy with real radio
settings. UI tick, key dispatch, setting validation, settings save/load, radio
wake predicate and UI restart use production code.

The C replay varies raw/validated brightness, timeout boundaries, both saver
settings, all three battery levels, temporary override and restoration, dark
first-key behavior, receive activity versus auto-lock, dim/off after activity,
and a clean save/restart. It does not execute the infinite RTOS task, prove
scheduler interleavings, exercise physical PWM/display hardware, measure
brightness or power, simulate battery-saver listening windows, or establish
power-loss durability. The restart is a clean storage flush and boot within the
host fixture, with task-local brightness state explicitly reset.
