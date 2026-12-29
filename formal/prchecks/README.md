<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# PR comparisons and counterexamples

Most checks compare the [December 25 main revision](https://github.com/RadioFoundry/RadioFoundry/commit/6296bfea3d043a19e763bc3539e3302bd405ca52)
with selected PR heads, merge bases or earlier commits. The [DMR return check](dmr-return/README.md)
uses the separate `dmr-reported` and `dmr-current` revisions. The [pins](pins) name
the exact Git objects. The runner reads those objects even when the proofs
branch has different firmware.

**Passing means the recorded outcome was reproduced.** Some checks require
a specific counterexample. Others require a formerly failing case to pass on
a PR and fail on the parent or on a deliberately modified copy. The model,
host replay and assumptions are described in each linked directory. All
hardware and radio events are simulated.

## Run one suite

Use a full Git checkout and the normal Linux host build tools, including Bash,
GCC, GNU Make, tar and Python 3.12 or later. The C checks use CBMC 6.11.0 on
PATH or the executable named by `CBMC`. The queue, retry and files checks
use Lean 4.36.0 through elan. The files check also needs Node.js 24.
For host builds in a linked worktree, set `RFOUNDRY_THIRD_PARTY` to the
absolute path of the full checkout's `third_party` directory.

Fetch missing objects once from the repository root. This leaves the working
branch in place. Inspect the revisions before running host builds, which
execute code from the selected commits.

```sh
git fetch --no-tags https://github.com/RadioFoundry/RadioFoundry.git \
    $(awk '!/^#/ {print $2}' formal/prchecks/pins)
formal/prchecks/run.sh storage
```

Each run prints its output directory under `build/formal/prchecks/`. It
copies the chosen harness there and keeps generated logs and traces separate
from tracked source. The runner makes no network requests.

## Cases to reproduce

| Suite | Revision | Observed behavior |
|---|---|---|
| [dmr-return](dmr-return/README.md) | #2441, main and optional candidate | Suppressing a return to the original LC can keep the wrong group selected and make separated emergency indications appear consecutive (#1652). |
| [storage](storage/README.md) | Before #2189, main and #2252 | A single failed journal read after a power cut leaves a mixed sector through the next clean boot. |
| [files](files/README.md) | #2245 | A backup one byte short can import stale stock channels over readable RadioFoundry data. |
| [nor](nor/README.md) | #2252 | Failed status reads during probe can make ignored writes report success. |
| [permit](permit/README.md) | #865 | A frequency edit during the permit tone can leave the P25 or NXDN key request on the old frequency. |
| [rf](rf/README.md) | #2261 | Negative trim can split FM calibration selection across two rows. The intended row policy needs confirmation. |
| [dm36](dm36/README.md) | Main and #2261 | A simulated bus stuck high passes the lock test. |
| [retry](retry/README.md) | Before and after #1692 | A duplicate data block can consume a receive position and trigger an extra retry. |
| [position](position/README.md) | Before #1505 and main | A usable computer fix can lose priority for satellite scans. GPS saves can reuse stale elevation and blurred coordinates can exceed geographic bounds. |

## Contracts and controls

| Suite | Revision | Checked behavior |
|---|---|---|
| [queue](queue/README.md) | #2252 | Pending settings apply before PTT on overflow. Writes separated by PTT can still coalesce. |
| [trunk](trunk/README.md) | #2252 | P25 group selection, all-call, reassignment and stale address handling |
| [wake](wake/README.md) | #2259 | A held PTT resumes voice access after an unanswered data wake |
| [dual](dual/README.md) | #2247 | Per-channel power and squelch through temporary edits, saves and clearing |
| [light](light/README.md) | #2248 | Startup and menu brightness across stored bytes and signed setter inputs |
| [power](power/README.md) | #2242 | PA gate transitions, interruption handling and DAC ramp steps |
| [repeat](repeat/README.md) | #2219 | Crossband timeout, source locking, cancellation and key refusal |
| [monitor](monitor/README.md) | #2216 | Monitor requests and squelch across five modes |
| [shutdown](shutdown/README.md) | #2199 | Switch thresholds, storage exclusion, shutdown and restart |
| [aprs](aprs/README.md) | #2179 | Ordinary texts beginning with ack or rej and real acknowledgments |
| [input](input/README.md) | #1842 | Shared PTT equivalence and saturation of the new diagnostic counter |
