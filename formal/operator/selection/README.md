<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Rapid memory/VFO selection during incoming FM

Expectation: the most recent accepted selection controls the visible identity, receive tuner and next transmission. Incoming activity may open audio but must not select an older memory. This extends D1–D5's isolated dual-watch menu/VFO cases with a burst of mode and memory requests while reception is active.

See the pinned specifications below.
- [Channel selection and VFO](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/07-channels-zones-vfo.md#changing-the-channel): selecting a stored channel changes identity; the VFO tunes a frequency by hand.
- [Home identity and activity](https://github.com/RadioFoundry/RadioFoundry/blob/2eab66fd09136876a81320e99cf3f962f223ba16/docs/user/06-home-screen.md): memory number/name versus VFO frequency, with Receiving for open FM squelch.

`Selection.lean` proves that incoming activity preserves identity and an accepted selection replaces it. Its executable enumerates all 243 five-event words over memory selection, VFO selection and incoming activity, checking every prefix against independently tracked operator intent. All 243 control leaves pass. A deliberate model fault resets identity to memory on incoming activity: 33 violating prefixes are detected (144 complete clean leaves). The runner requires the expected nonzero exit and diagnostic, so a compiler error cannot stand in for fault detection.

The host replay includes the existing `operator.c` harness and links the actual C at `2eab66fd09136876a81320e99cf3f962f223ba16` through `host.mk`. With synthetic FM reception already audible, it sends VFO 146.550 MHz, memory 2, memory 1, and optionally VFO restore, without a radio poll between requests. After 150 ms it compares selected identity and frequency against the real UI view and receive tuner, prints real rendered Home text, then removes activity and checks the next actual transmit configuration.

Observed: both final identities passed all fixture assertions. Memory 1 rendered Simplex and tuned/transmitted at 146.520 MHz. VFO rendered 146.550 and tuned/transmitted at 146.550 MHz. Incoming RX and audio remained active in both. No C discrepancy was found in these two traces.

Rerun from the repository root:

```sh
bash formal/operator/selection/run.sh
```

Requires Bash, Git, GNU Make/GCC, util-linux `flock`, and the parent's pinned Lean toolchain. `RF_SOURCE_REPO` can point to another local repository containing the pinned object; by default it uses the current Git checkout. No fetch or checkout changes occur. Results and raw logs remain in the printed `/tmp/selection.*` directory; the temporary extracted source is removed after success. Builds share `/tmp/rf-build.lock` and use `nice make -s -j4`.

Limits: the Lean model is an abstract bounded identity check, not a refinement proof of C. Only two concrete host traces are replayed, using synchronous request dispatch and continuous synthetic signal on every frequency. The replay does not assert pixel layout, model queued task scheduling, identify a remote caller, exercise DMR, dual watch, physical RF or hardware timing. No firmware changes or hardware evidence are supplied.
