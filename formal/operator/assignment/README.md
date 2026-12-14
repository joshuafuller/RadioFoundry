<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Does the assigned key still work after restart?

Run `bash formal/operator/assignment/run.sh` using the [parent prerequisites](../README.md#reproduce).
Firmware pin `2eab66fd09136876a81320e99cf3f962f223ba16`.
[Key assignment, section 3.1](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/spec/ui.md#L498-L543)
specifies slot layout, defaults and Monitor toggle. The host fixture's second
side key normally opens the picker on a short press. The test assigns function
21 to either a short press or a hold. A rejected out-of-range setting must
leave that valid choice intact.

The test uses the codeplug test double in `tests/host/radioCoreTest.c`, the
real storage path in `core/ui/ui_svc_storage.c` and real key-map construction
in `core/input/keyassign.c`. The runner starts a new process for each boot
and carries only the marker and synthetic role word from the writer. It feeds
raw bit 2 for 80 or 820 ms into the input engine using the map built by
the firmware. The output checks the selected setting, rendered toast or
picker, active monitor, configured filter and acceptance of unrelated TG 3100.

Each `edit-<mode>-<hold>.log` shows the live monitor working. In the matching
`boot-<mode>-<hold>.log`, only mode 3 retains the assignment.

| Mode | Restart input | Loaded choice and behavior |
|---|---|---|
| 0 | Edit before publishing the job | Default, other group filtered |
| 1 | Job queued, no storage poll | Default, other group filtered |
| 2 | Storage write rejected | Default, other group filtered |
| 3 | Completed save | Monitor toggle, other group accepted |
| 4 | Completed save with invalid byte 255 injected for reload | Default, other group filtered |
| 5 | Completed save with missing layout marker on reload | Default, other group filtered |

`Assignment.lean` emits the reference behavior and detects the deliberate
fault of restoring edits before persistence in six cases. All twelve C pairs
matched the reference, including both gestures. This does not exercise a
partially written physical record, all functions, board scanning or RTOS timing.
