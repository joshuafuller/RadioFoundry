<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Crossband repeat verification

Run `formal/prchecks/run.sh repeat` from the repository root.

The requirements come from `docs/spec/radio-features.md`, section 2.3, and the contracts in `core/radio/xband.h`.
The proof uses the unchanged `core/radio/xband.c` from the PR archive.

- `proof_timeout` proves that the next poll exactly at the timeout unkeys and locks the source, even during settling.
  Its initial clock is any 32-bit value, and its timeout is any value from 1 through 180,000 ms.
- `proof_events` checks eight arbitrary events from step, stop, refused key, and ID sent. Poll observations and initial
  clock are arbitrary. Time advances by 0 through 2,000 ms per event, including unsigned wrap. Assertions check timeout
  priority, source preservation while keyed, lock and guard exclusion, settling, action/state consistency, and sticky off.
- Both proofs use the production attack, hang, weak-signal, settling, guard, and clear durations. Bounds, pointer,
  signed-overflow, and unwinding assertions are enabled. Unsigned clock wrap is intentional.
- Native C replays cover both directions, exact strong attack, timeout, ordinary and weak source loss, an opposite
  signal during transmission and guard, refusal, the quiet lock-clear boundary, cancellation, invalid timeout, and wrap.
- A second native executable extracts the actual `radio_sm.c` functions `xband_service`, `xband_can`, `xband_key`,
  `xband_unkey`, and `xband_request`. It checks timeout, switching off, external loss of TX, loss of dual watch,
  denied keying, and an already-held operator PTT. Radio calls, channel swapping, PTT mechanics, and ID scheduling
  are explicit stubs. This is a check of those real functions with a modeled environment.

The passing original is the good control. A temporary mutant suppresses only the timeout return in the real engine.
The same exact-deadline proof must then exit with CBMC's verification-failure status and fail the named timeout
assertion. The script rejects an unexpected success or unrelated tool error. The mutant is never written to the checkout.

The bounded proof is not an induction proof over unlimited traces. It does not prove scheduler fairness or delivery of
polls, the complete `radio_sm`, the operator's `ptt_request` handoff, PTT timing or sub-audio tails, CW ID scheduling,
receiver or DSP behavior, RF cessation, hardware behavior, or release readiness. Arbitrary configuration values beyond
the timeout range above are outside the proof. Native integration stubs cannot establish those physical properties.
