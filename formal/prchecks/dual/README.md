<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Dual-watch level checks

Run `formal/prchecks/run.sh dual` from the repository root.

The runner archives the PR source into a temporary directory and links its UI,
input engine, storage worker, and radio core with the repository's shared
`formal/operator/operator.c` and `host.mk`. Compatibility adjustments to the
fixture and makefile occur only in the disposable archive. The archive is
removed after the check. Logs are written beside the copied runner in the
build directory. Each checker process has a 2.8 GB virtual-memory cap.

`levels.c` starts dual watch through keypad events and uses two FM memories
with default versus explicit power. It changes power and squelch on both panes,
allows alternating receiver visits, saves B through the storage service, and
clears A's temporary changes. Each sampled tuned pane's power and squelch
strings must match the radio core's effective settings. The replay runs in
color and monochrome configurations and checks B's saved power record.

`extract.py` copies the PR's production `pane_levels` function into a CBMC
harness. Symbolic inputs cover visited flags, legal effective power and squelch,
every stored power byte, mode byte, AM flag, broadcast flag, and board power
counts from 1 through 8. It checks that visited panes use their own effective
power, unvisited panes show only explicit valid stored power, and squelch
appears only on visited FM panes outside broadcast. CBMC also checks bounds and
pointers. Formatting and power-name lookup use small specification doubles.
The native replay exercises the production state machine.

The negative control changes unvisited power to the snapshot's effective
power. CBMC must reject that mutation with exit status 10 and a failed
verification result. The unmodified function and both native runs must pass. Any unexpected result fails the runner.

The native replay covers idle watch, setting requests after keypad start,
save, and clear on two FM memories. It does not cover every rendered pixel,
power-name glyph widths, narrow-layout omissions, DMR/AM/broadcast replay,
VFOs, sustained RX/PTT, reboot, physical RF output, or all interleavings. The
formal proof covers only the readout projection function. These checks make
no hardware or visual-layout claim.
