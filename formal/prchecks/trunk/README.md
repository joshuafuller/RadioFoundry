<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# P25 trunk follower contract

Run `formal/prchecks/run.sh trunk` from the repository root.

The contract checks how #2252 changes interact with the RX group list from #1808 and the trunking changes included in #2191. It follows `docs/spec/p25-trunking.md` section 4 and the PR's all-call, reassignment and stale-address corrections. Native comparisons exercise all twelve cases on each revision. CBMC checks the same C on PR #2252 with symbolic inputs, bounds and pointer checks, and unwinding assertions. The three-entry list has a duplicate and a zero entry. Talkgroups are arbitrary distinct nonzero 16-bit values below all-call. Time origin is any 32-bit value, including wraparound. Elapsed age is 3–399 ms, hold is 1000 ms. There is one valid programmed FDMA control channel. The current list and patch deliberately contain different groups.

| Case | Contract |
|---|---|
| 0 | Group zero is rejected |
| 1 | An RX-list group is accepted without a hold |
| 2 | An unrelated group is rejected |
| 3 | The selected group's patch is accepted during its hold |
| 4 | A different listed group waits during the hold |
| 5 | The listed group is accepted exactly at hold expiry |
| 6 | All-call is accepted during another group's hold |
| 7 | Leaving all-call does not start a group hold |
| 8 | Reassignment between overs retains the selected group's hold from its last voice |
| 9 | A new grant is immediately accepted after an address mismatch before first voice |
| 10 | Follow-all accepts an unrelated group without a hold |
| 11 | A patched alias in link control is accepted |

Main and the merge base must fail cases 6–9 (`0x3c0`). The PR fixes these cases. All other cases must pass on both. PR must pass every case. The formal negative control changes the temporary RX-list acceptance branch to reject its group. CBMC must report a failed assertion and exit 10. It guards against an assertion-free or unreachable proof accidentally appearing green.

`evidence/` records exact revisions, native results, CBMC version, the complete proof output and the mutant counterexample. The proof includes actual `group_wanted`, `leave`, `consider`, `p25_follow_call`, and their reachable helpers from archived source. For cases 8 and 9 the harness supplies the post-unit-callback state, including PR's saved prior timestamp and between-overs bit. It does not prove that ingress establishes those values. It does not check complete event traces, control-list loading (#2191), Phase 2, transmit access, malformed signaling, arbitrary configurations, audio, RF behavior or timing on hardware. No new defect is established within this contract.
