<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Dual-watch saves across a receiver hop

## December 19 upstream comparison

Use `formal/operator/selectedsave/run.sh main` for the 34 ownership schedules
at [the upstream pin](../main.pin). This needs none of the old PR objects.
Use the unqualified command below for the historical comparison.

On `d290b8a52`, both key layouts preserve a newer private target with either
ordering of the save. A power save can still clear the wrong pane. In
`switch-0-1-0`, save power on B, select A and set its power to 0 before
the worker runs. B is written but A returns to 2. In `switch-0-0-0` the
worker runs first and A keeps 0. The `powerSwitch` mutant starts on B and
tracks this schedule separately from the older editor case on #1867.

16 cases match the intended values. The other 18 comprise seven editor policy
differences, one delayed power clear, six fallback schedules and four samples
where the receiver is on A at submission. Some fallback inputs inject a
failed read or mismatched view. These are schedules, not independent bugs.
The four mapped TLC traces and host outputs are in `main/ownership.json`.

[Issue #1843](https://github.com/RadioFoundry/RadioFoundry/issues/1843) concerns which
channel gets a save. This runner follows a second question through completion.
Which channel loses its temporary settings when the write finishes?

## Run

Use the [operator proof prerequisites](../README.md#reproduce) and Git with
`merge-tree --write-tree`. Run from the root of this proofs checkout.

```sh
git fetch --no-tags https://github.com/RadioFoundry/RadioFoundry.git \
  8f7eabcccb6a5781485450b6b233072cdc2c7e7b \
  7aca9292bfb35cd2cccce33e26bf98e3d3684754
git fetch --no-tags https://github.com/joshuafuller/RadioFoundry.git \
  daa43ebbed6e197bb1bc8270cad86ea007e8472b \
  3c3d3597bce0b25d9f68d6d2edbf8790afd954ea
export TLAJAR="$HOME/.local/share/tla/tla2tools.jar"
formal/operator/selectedsave/run.sh
```

The script prints a fresh results directory. It extracts the pinned sources there.
The comparison named `1867+1859` uses a temporary Git tree built from the two PR
heads without a checkout, branch or merge commit. The #1844 comparison uses
its own historical base. Differences between those two PRs do not establish
which commit introduced a discrepancy.

| Profile | Source | Comparison |
|---|---|---|
| 1867-base | `8f7eabccc` | Common base for the primary comparison |
| 1867 | [#1867](https://github.com/RadioFoundry/RadioFoundry/pull/1867) at `7aca9292b` | Project the selected pane into the storage service |
| 1844 | [#1844](https://github.com/RadioFoundry/RadioFoundry/pull/1844) at `daa43ebbe` | Alternative guard on selected memory identity |
| 1867+1859 | Tree `906cf5587` | #1867 plus [#1859](https://github.com/RadioFoundry/RadioFoundry/pull/1859) at `3c3d3597b` |

Read `cases.json` for the 32 existing selection cases and six deferred saves.
Read `ownership.json` for the new cases, and `ownership/<case>.log` for each C
trace. A successful runner requires the exact expected observations for each
pin, including known `DIFF` rows. `expected` is the intended result, `pinned` the
checked behavior of that revision. A fixture failure always fails the runner.

## Rules and counterexamples

The [dual-watch rules](https://github.com/RadioFoundry/RadioFoundry/blob/7aca9292bfb35cd2cccce33e26bf98e3d3684754/docs/ux/dual-watch.md#L16-L21)
give the selected pane the edit. [Target lifetimes](https://github.com/RadioFoundry/RadioFoundry/blob/7aca9292bfb35cd2cccce33e26bf98e3d3684754/docs/user/09-dmr.md#L63-L69)
distinguish a saved default from a later temporary selection. The [editor specification](https://github.com/RadioFoundry/RadioFoundry/blob/7aca9292bfb35cd2cccce33e26bf98e3d3684754/docs/spec/ui.md#L216-L219)
describes a reload of the channel in use. It does not unambiguously identify
that channel in dual watch. The editor cases use a candidate rule. Editing a
record takes effect on that record and leaves the other pane's override intact.

[Owner.lean](Owner.lean) checks that owner validation only accepts the intended
record and derives the values for an isolated completion. [SaveOwnership.tla](../SaveOwnership.tla)
models two stored channels, one save and one possible selection change or hop.
The control checks write identity, clear identity and the edited record after
reload. Four separate mutations select an invalid fallback, resample the radio,
follow a later selection or reload the tuned pane. [compare.py](compare.py) maps
each TLC counterexample to a matching host schedule on #1867 and checks the
failing field. The older [dual-watch](../DualWatchState.tla) and
[deferred-save](../DeferredSave.tla) models run alongside it.

The fixture uses A = channel 1 and B = channel 4. Both start on TG 201. Stored
contact index 1 means TG 201 and index 3 means TG 9. Power values are fixture
indices. The first parameter of `keys` and `sample` chooses the DM-1701 (0)
or GD-77 (1) key map.

| Case | How to read the schedule |
|---|---|
| `sample-0-135-5` | Start dual watch with the keys and select B. Hold #, move to TG 9, wait 135 ms and hold OK. Allow one 5 ms radio step before entering the save service. Compare with 0 ms at the same offset and with the neighboring 130 and 140 ms offsets. Check both stored contacts. |
| `keys-0-1-0` | Save TG 9 on B. Switch to A, press Up twice for private Joe, finish the pending write and press PTT. Check the decoded simulated header and terminator. `keys-0-0-0` runs the worker before switching. |
| `switch-0-1-0` | Make B's temporary power permanent, switch to A and change its power before B's worker runs. Compare the clear request and both live power values. First parameter 1 exercises the talk target instead. |
| `fallback-1-1-0` | With no B snapshot, fail just the UI's channel read for B. First parameter 2 supplies a UI sample matching neither pane, 0 allows a normal seed. Second parameter 0 exercises the power service with a temporary change on A. A refusal is safe. |
| `editor-0-0-2` | Edit A while B is selected and A tuned. Let the receiver visit B before the worker runs. First parameter is the edited pane, second the initially tuned pane. Third parameter 0 holds still, 1 switches selection, 2 lets the receiver hop. Compare `cleared`, `reloaded` and both live values. |

The C probe uses the real UI projection, storage jobs, input engine, radio state
machine and host doubles. The simulated radio publishes its view synchronously.
The 5 ms step is a controlled interleaving. Neither its probability nor
preemption at that point in the device scheduler is measured. The failed read
and unmatched sample are injected. The editor calls the save service directly.
These checks establish no hardware, RF or power-loss behavior.
