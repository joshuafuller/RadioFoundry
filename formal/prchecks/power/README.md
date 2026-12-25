<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Per-burst PA gate verification

Run `formal/prchecks/run.sh power` from the repository root.

The contract comes from `docs/spec/hardware-anytone.md` section 4.3, the gate
header's measured modulation offsets, and the shared APC ramp's documented
endpoints. Expected times are written independently in the harness. CBMC checks
the real C header and APC function with bounds, pointer, division, unsigned
overflow, and unwinding assertions. The transition proof starts from any state
in an invariant containing every initialized state and proves closure for either
handler, either line level, and either key state. This is a one-step inductive
safety argument for arbitrarily many steps. The ramp proof covers
every physical 12-bit target and every adjacent pair of the 40 ramp steps.

The native harness uses unchanged `burst_timer_start`, `burst_timer_stop`,
`burst_apply`, `burst_step`, both interrupt handlers, `burst_arm`, `burst_disarm`,
and `d578uv_burst_edges` from the archived board source. Register and GPIO
operations are substituted; EXTI setup is excluded. The one-pulse timer is ideal,
with a period of ARR+1 microseconds and no interrupt latency. The harness checks
normal operation for all 4096 DAC targets, release at every microsecond from 0
through 36276, a late timer and both late edge levels after release, rearming,
every microsecond of rekey during the falling delay/ramp/tail, short pulses,
and repeated levels. Three negative controls remove the keyed guards, shorten
the off delay, and corrupt the full-scale APC endpoint. Each must fail its check.

The native timing expectation is full drive 6725 microseconds after PD0 rises,
DAC zero 5475 microseconds after it falls, and PE6 low at 6275 microseconds after
the fall. The first ramp step happens immediately; 39 intervals of 25 microseconds
give a 975 microsecond ramp. This matches the specified approximately 1 ms.

Limits: these proofs cover software action selection and ideal scheduling.
They do not prove RF envelope shape, spectral compliance, actual timer clock,
DAC settling, interrupt latency or pending-interrupt arbitration, pin routing,
the surrounding TX setup, or the accuracy of the measured modulation offsets.
Task/ISR interleavings within arm/disarm and `board_rf_safe` are outside this
suite; late interrupts are exercised after disarm. Immediate PA-off on release
is the existing board behavior and is not claimed to be a smooth ramp.
