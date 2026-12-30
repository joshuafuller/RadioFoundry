<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
<!-- Copyright (c) 2026 Joshua Fuller -->

# DMR receive recovery and emergency confirmation

[Issue #2441](https://github.com/RadioFoundry/RadioFoundry/issues/2441)
reports a filtered call with the right sender and the wrong talkgroup.
[Issue #1652](https://github.com/RadioFoundry/RadioFoundry/issues/1652)
reports unexpected emergency alerts. The same lost link control (LC) update
can produce both symptoms in a receiver test. The [field logs](https://github.com/RadioFoundry/RadioFoundry/issues/2441#issuecomment-8204310992)
also show an invalid header followed by a persistent mismatch between the
assembled LC and the embedded fragments read from the receive tap. The
checks below start with those inputs. They cannot locate the physical
source of the incorrect bits.

## How I found it

I started with [the report of caller 1001 and TG96 instead of TG100](https://github.com/RadioFoundry/RadioFoundry/issues/2441#issuecomment-8195858844).
I kept all eight headers intact and changed one bit in the simulated
modem's nine-byte replies at the first F burst. The call opened on 100,
switched to 96 and stayed filtered after correct replies resumed. The view
said late entry even though the call stack counted zero late entries.

Then I removed the bit error and supplied three valid segments A → B → A.
The receiver still stayed on B. [The driver](https://github.com/RadioFoundry/RadioFoundry/blob/2483f4d95751021bd58f127d80553638598faade/drivers/modem/hrc_common/hrc6000_dmr.c#L1250-L1261)
compares the modem reply with the original capture A. When the active call
has become B, a correct A can look like a duplicate. [The F burst path](https://github.com/RadioFoundry/RadioFoundry/blob/2483f4d95751021bd58f127d80553638598faade/drivers/modem/hrc_common/hrc6000_dmr.c#L1803-L1812)
then withholds that update from the call stack.

I varied just the emergency option next. Dropping the normal update in
emergency → normal → emergency leaves [the confirmation logic](https://github.com/RadioFoundry/RadioFoundry/blob/2483f4d95751021bd58f127d80553638598faade/core/dmr/call/dmr_call.c#L1277-L1292)
with two apparently consecutive indications. This explains how the
[two-indication rule in PR #2171](https://github.com/RadioFoundry/RadioFoundry/pull/2171)
can pass a direct call-stack test while the receiver chain still confirms
a separated pair.

## Receiver replay

[The host fixture](host.py) changes chip replies and records the call view.
[The cases](host.c) run the same fixture against each build's own driver
and call stack. Frame counts are deliveries to the host audio sink.
For the damaged header case I changed the group and sender after the chip's
verdict, leaving the parity bytes in place. The header reads TG96 from 873.
All 16 assembled replies read TG96 from 1001. The tap carries TG100 from 1001.
This is a synthetic call. The reporter's detailed log covers a shorter interval.

| Input | [Main 2483f4d9](https://github.com/RadioFoundry/RadioFoundry/commit/2483f4d95751021bd58f127d80553638598faade) | [PR #2453 6b1588f8](https://github.com/joshuafuller/RadioFoundry/commit/6b1588f8f95c33995d8e82fa8092c0a83ee15491) |
|---|---:|---:|
| TG100 throughout | 288/288 | 288/288 |
| Page 2 reads TG96 only at the first F, tap stays on TG100 | 15/288 | 288/288 |
| Page 2 reads TG96 at every F after a TG100 header, tap stays on TG100 | 15/288 | 288/288 |
| Damaged header, listening on TG100 | 0/288 | 255/288 from burst 12 |
| Same input, listening on TG96 | 273 unwanted frames | 0 unwanted frames |
| TG200 with alternating callers on page 2 alone | 2 starts | 1 start |
| TG200 with the same changes on both inputs | 2 starts | 16 starts |
| Two complete superframes on another group and sender, then return | 69/252 | 252/252 |
| Correctable raw header followed by the same damaged byte | 288/288 | 288/288 |
| Separated emergency pairs confirmed | 33/33 | 0/33 |
| Adjacent emergency pairs confirmed | 3/3 | 3/3 |

The 33 cases use one through eleven intervening normal updates, each with
three variations of the emergency LC. They vary the service option alone,
the option and group, or the option and sender. Single and absent emergency
indications stay unconfirmed.

In both TG200 cases all 288 frames reach the sink. The sender alternates
between 1001 and 617 at successive F bursts. These counts measure call
starts at the sink. Codec playback, physical bus timing and RF are outside
this test. When the receive tap yields no LC, a persistently incorrect
page 2 can still give the receiver the wrong identity.

## Bounded checks

| Harness | Claim and limits |
|---|---|
| [Return](return.c) and [source extraction](receiver.py) | For any distinct group IDs from 1 through 0xfffffe on either fixed slot with sender 1001, start with an intact A and process settled B and A reads. The extracted upstream code reads A correctly and suppresses it. The candidate delivers it. The other slot is idle and the receive tap is off. |
| [Two tap reads](return.c#L75) and [extraction](receiver.py) | On either open slot, start after the chip accepts an invalid header. For distinct group IDs with caller 1001, or distinct callers on TG200, each from 1 through 0xfffffe, one good tap LC blocks the conflicting page 2 read. A second matching one supplies the identity. The model starts after B-E decoding. It assumes an unambiguous tap, each E two ticks before F, no movement or second live slot, and settled page 2 reads. |
| [Admission](gate.c) | With no tap evidence, across all combinations of the modeled conditions the proposed rule preserves existing admissions. A new admission requires a settled, CRC-valid return to the captured identity on the same open, unmoved numbered slot, with ownership and no second live slot. |
| [Emergency](indication.c) | For every 16-update sequence of two LCs differing only in the emergency option, the proposed rule confirms an emergency exactly when a pair is adjacent. The model holds the slot and call open, assumes good reads and reduces the call state to the relevant fields. |
| [Header](header.c) | Both supported parity representations qualify. A changed parity byte cannot qualify under the common symbolic parity result. A separate native run uses actual parity and excludes 159,120 one-byte substitutions in 52 headers. |
| [Transfer](prefix.c) | Identical sampled reply prefixes produce identical first nine bytes in the header and settled reads. The GPIO model checks command and sample order. It has no electrical or real-time model. |
| [Prior call](presume.c) | On both the [reported revision](https://github.com/RadioFoundry/RadioFoundry/commit/fd74b8c2cda62dd7e1394d5c8b4e34b3bbad78ad) and main, a headerless A/B pair can initially select the previous group after an unterminated call. The expected counterexample uses previous TG96, current TG101 and 1,100 ms elapsed. This separate path requires a previous call and does not explain the intact-header replay. |

[Preparation](prepare.py) checks the predicates against the pinned sources
and extracts the relevant functions. With the candidate present, it also
checks the proposed admission rule against that driver and extracts the
tap decision at F. The host replay exercises the complete decoder. Without
the candidate the checks use an independent header model, compare the
modeled admission rules and exercise only the upstream driver. The bounded checks do not
establish what the reporter's modem supplied.

## Run

Use the [host and CBMC prerequisites](../README.md#run-one-suite). Fetch
the two public firmware revisions from a checkout of this proof branch.

```sh
git fetch --no-tags https://github.com/RadioFoundry/RadioFoundry.git \
    $(awk '$1 == "dmr-reported" || $1 == "dmr-current" {print $2}' formal/prchecks/pins)
DMR_REFERENCE_ONLY=1 formal/prchecks/run.sh dmr-return
```

Fetch the exact [candidate commit](candidate.pin) from the fork and require
the full comparison including the tap checks.

```sh
git fetch --no-tags https://github.com/joshuafuller/RadioFoundry.git "$(cat formal/prchecks/dmr-return/candidate.pin)"
DMR_REQUIRE_CANDIDATE=1 formal/prchecks/run.sh dmr-return
```

The default command, `formal/prchecks/run.sh dmr-return`, includes the
candidate when available. The runner prints the revision IDs and output
directory. Each `witness-*.log` must contain exactly the named failure for
the previous-call case. Every other CBMC run must pass. The host replay
must match the applicable columns above. No radio is required.
