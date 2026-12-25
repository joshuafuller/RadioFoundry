<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Calibration selection across frequency correction

Run `formal/prchecks/run.sh rf` from the repository root.

On #2261 the RT10 FM power plan uses the requested channel and the BK4829
chip settings use its frequency after correction. At 910 MHz a correction of
−0.1 ppm gives 909,999,909 Hz before synthesizer rounding. The power plan
selects row 1 while deviation, microphone and CTCSS use row 0.

The proposed rule is one calibration row per nominal channel. CBMC and a
simulated register bus cover 201 correction steps, two bandwidths and two
power settings at 910, 915 and 920 MHz. The runner requires the named
counterexample. Every negative step at 910 and 920 split the selection.
Zero correction and 915 MHz are controls. The fixture uses distinct synthetic
calibration entries. The intended calibration policy and the physical effect
of any difference require separate confirmation.
