<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Formal models

The DMR models below use public standards and are checked against C.

[PR comparisons](prchecks/README.md) pair formal checks with host replays of pinned firmware.
They cover radio and UI behavior, storage recovery, backup imports, position reporting and device drivers.
[DMR receive recovery](prchecks/dmr-return/README.md) traces the connection between a muted talkgroup and unexpected emergency confirmations.

[Operator selection and persistence](operator/README.md) covers the radio's own user guide and UX rules.
It includes the Lean rules, TLC counterexamples and pinned C comparisons for
[PR 1844](operator/README.md#pr-1844), [PR 1845](operator/README.md#pr-1845)
and [PR 1846](operator/README.md#pr-1846).

## Inductive TLA+ safety checks

The following checks cover arbitrarily long executions of the indicated models, not the firmware or RF.
Apalache 0.63.0 checks `Init => Invariant` at length zero, then `IndInv /\ Next => Invariant'` at length
one. `IndInv` generates arbitrary typed states satisfying the invariant, not states reached by a short run.
Stuttering preserves state invariants. Each mutant must violate the named property after a step from
the same induction states. A mutant can take two steps when it first has to queue a burst or start a
new request. A tool, parse, or type error does not count.
The runner leaves logs and mutant traces under `build/formal/induction/`.

Use the official Apalache 0.63.0 release under `~/.local/share` or set `APALACHE` to the absolute path of
its `apalache-mc` launcher. Run the commands below from the repository root.

| Property | Model scope | Rerun | Mutant rejected |
|---|---|---|---|
| `SyncWindow` | `Wake`, all five scenarios, 360 ms fix enabled, arbitrary natural attempt budget | `formal/check_induction.sh SyncWindow` | 600 ms timer leaves a sent wake listening at 360 ms |
| `WakeBudget` | `Wake`, all five scenarios, entry budget check enabled, arbitrary natural attempt budget per wake cycle | `formal/check_induction.sh WakeBudget` | Off-by-one admits a wake at an already exhausted budget |
| `TermFollowsBurstF` | `CallTx`, fixed variants, four-burst FIFO lead, arbitrary voice count | `formal/check_induction.sh TermFollowsBurstF` | Removing the voice guard permits an EOT after only headers |
| `TermOnDrain` | `CallTx`, same scope, at most one EOT per call and exactly one on a normal completed drain | `formal/check_induction.sh TermOnDrain` | A terminator left in the FIFO is transmitted twice |
| `AckAnswersRequest` | `SuppSvc` outbound CSBK lanes, arbitrary request counts and time horizons, canonical direction and 4.5 s response-lifetime holdoff | `formal/check_induction.sh AckAnswersRequest` | Dropping the destination check credits an ACK addressed to another radio |
| `CreditMatchesRequest` | Confirmed data, single peer, arbitrary request counts and any positive response lifetime with a matching holdoff | `formal/check_induction.sh CreditMatchesRequest` | Starting early lets a stale ACK with a reused N(S) credit the next request |

`TermFollowsBurstF` strengthens `TermAfterF`. A count divisible by six includes zero, so the fixed model
requires a real preceding F. The step checks the FIFO's header prefix and A–F ordering, including when
timeout truncates the FIFO. `termF` is an observer of the previous air burst and does not gate transmission.

The CSBK proof uses the same outbound transitions as `SuppSvc`. The holdoff applies before every new
request, not just a consecutive repeat. Otherwise A, B, A can reuse a tuple while the first A's answer
is still in flight. The 4.5 s response lifetime remains a model assumption, not a measured bound.

The data proof shares `CnfData`'s on-wire ACK test. It watches one arbitrary answer in flight rather than
storing the entire answer history. Other answers can finish the current request or change its N(S) without
changing its identity. The model fix waits out the response lifetime after the last on-air attempt before
starting a new request. It proves matching credit under that policy, not payload delivery or that this
lifetime is bounded on a real link. `CnfData` itself has no such holdoff. Its wrap witness retains message
1's ACK, gives up on messages 1–8, then credits the lost ninth message when N(S) returns to zero. TLC
finds the expected `OkMeansDelivered` violation in 28 states even with `StepOnFail = TRUE`.

```sh
cd formal/tla
java -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir ../../build/formal/tlc-CnfDataWrap -config CnfDataWrap.cfg CnfDataWrap
```

## Expected TLC outcomes

Every row below is expected to fail. With the known-answer and mutant configurations (`*Known*`, `*Broken*`,
`*Mutant*`), each documented with its model and failing by design, this is the complete set of failing configurations
reported by the TLC audit (rechecked 2026-12-07: 232 configurations); passing controls are documented with their model
sections. TLC reports the first invariant it finds violated, so a configuration listing several can name a different one
first; each row's named invariant was checked alone. A pre-fix configuration deliberately retains the old C
behavior after the named fix branch. `UNEXPLAINED` means the configuration still describes current C, but no finding
row or fix branch records the counterexample.

| Config | Invariant | Expected | Reason |
|---|---|---|---|
| `BsOutboundAlignKnown.cfg` | `AlignedSchedule` | FAIL | known-answer split-clock parity reversal documented in Split-duplex BS outbound |
| `BsOutboundControl.cfg` | `GracefulStopDropsNothing` | FAIL | pre-fix model fixed by `fix/dmr-split-graceful-stop` |
| `CallRx.cfg` | `NewOverIdentity` | FAIL | pre-fix model fixed by PR #1550 (`pr/dmr-voice`) |
| `CallRxData.cfg` | `DataEnds` | FAIL | **UNEXPLAINED:** current C leaves the voice call open after outbound data sync; reproduced by a temporary host probe |
| `CallRxDataFade.cfg` | `FadeBound` | FAIL | **UNEXPLAINED:** same current-C data-refresh behavior as `CallRxData.cfg`; reproduced through 480 ms of data |
| `CallRxEarly.cfg` | `LateEntryEvidence` | FAIL | known-answer; `BreakEarly` is documented in the Call receive table |
| `CallTx.cfg` | `TermAfterF` | FAIL | pre-fix model fixed by `fix/dmr-drop-terminator` |
| `CallTxBurstF.cfg` | `InboundBurstFNull` | FAIL | pre-fix model fixed by `fix/dmr-null-burst-f` |
| `CallTxRotation.cfg` | `InbandRate` | FAIL | pre-fix model fixed by PR #1550 (`pr/dmr-voice`) |
| `CallTxStaleLc.cfg` | `SameCallLc` | FAIL | known-answer; `BreakRekey` is documented in the Call transmit table |
| `CallTxTotAhead.cfg` | `TotAirBound` | FAIL | pre-fix model fixed by `fix/dmr-tot-overrun` |
| `CallTxTotTail.cfg` | `TailBound` | FAIL | pre-fix model fixed by `fix/dmr-tot-overrun` |
| `ChanAccess.cfg` | `PoliteVoice` | FAIL | pre-fix model fixed by `fix/dmr-polite-cc-data` |
| `ChanAccessBreak.cfg` | `AllowedImpolite` | FAIL | known-answer; `BreakAdmit` is documented in the Channel access table |
| `ChanAccessDataTot.cfg` | `DataAtTot` | FAIL | pre-fix model fixed by `fix/dmr-data-tot` |
| `ChanAccessIp.cfg` | `IpAtLimit` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `ChanAccessReply.cfg` | `RepeaterReplyImpolite` | FAIL | **UNEXPLAINED:** current C waits for `channelClear` before a solicited reply; reproduced by a temporary host probe |
| `ChanAccessTotPermit.cfg` | `VoiceAtTot` | FAIL | pre-fix model fixed by `fix/dmr-tot-overrun` |
| `ChanAccessTotTail.cfg` | `VoiceAtTot` | FAIL | pre-fix model fixed by `fix/dmr-tot-overrun` |
| `ChannelStateCarry.cfg` | `NoCarry` | FAIL | known-answer mutant documented in the Channel, zone and VFO state table |
| `ChannelStateContactSlot.cfg` | `SelectedState` | FAIL | known-answer mutant documented in the Channel, zone and VFO state table |
| `ChannelStateControl.cfg` | `TxDestinationFrozen` | FAIL | pre-fix model fixed by PR #1548 (`fix/dmr-tx-target-lock`) |
| `ChannelStateModem.cfg` | `ModemRouting` | FAIL | known-answer mutant documented in the Channel, zone and VFO state table |
| `ChannelStateMonitor.cfg` | `RxFilters` | FAIL | known-answer mutant documented in the Channel, zone and VFO state table |
| `ChannelStateRxRetune.cfg` | `RxRetuneEnds` | FAIL | known-answer mutant documented in the Channel, zone and VFO state table |
| `ChannelStateStale.cfg` | `SelectedState` | FAIL | known-answer mutant documented in the Channel, zone and VFO state table |
| `ChannelStateTxRetune.cfg` | `TxRfFrozen` | FAIL | known-answer mutant documented in the Channel, zone and VFO state table |
| `ChannelStateTxTarget.cfg` | `TxDestinationFrozen` | FAIL | pre-fix model fixed by PR #1548 (`fix/dmr-tx-target-lock`) |
| `CnfData.cfg` | `OkMeansDelivered` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `CnfDataOurs.cfg` | `OkMeansDelivered` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `CnfDataOursEvict.cfg` | `OkMeansDelivered` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `CnfDataOursExpire.cfg` | `AtMostOnce` | FAIL | known-answer; the Confirmed data receive section documents the bounded 20 s duplicate-history policy |
| `CnfDataOursSame.cfg` | `OkMeansDelivered` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `CnfDataWrap.cfg` | `OkMeansDelivered` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `CnfRx.cfg` | `Checked` | FAIL | known-answer; the Confirmed data receive section documents the intentional CRC-9 policy |
| `CnfRxAge.cfg` | `AtMostOnce` | FAIL | known-answer; the Confirmed data receive section documents the bounded 20 s duplicate-history policy |
| `CnfRxBadSack.cfg` | `ExactSack` | FAIL | known-answer; `BreakSack` is documented in the Confirmed data receive table |
| `CnfRxEvict.cfg` | `AtMostOnce` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `CnfRxGiveUp.cfg` | `OnePacket` | FAIL | known-answer robustness trace; the Confirmed data receive section documents that C rejects the mixed retry |
| `EmbRx.cfg` | `OneSuperframe` | FAIL | pre-fix model fixed by PR #1550 (`pr/dmr-voice`) |
| `HotspotNetCrossWire.cfg` | `SlotIsolation` | FAIL | known-answer; `CrossWire` is documented in Hotspot network stream |
| `HotspotNetFull.cfg` | `TimelyTerm` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetHandoff.cfg` | `HandoffClosed` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetIndex.cfg` | `FreshIndex` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetLateTerm.cfg` | `Termination` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetOrder.cfg` | `AirOrder` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetSched.cfg` | `TimelyTerm` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetSfrExpiry.cfg` | `Termination` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetSfrHandoff.cfg` | `HandoffClosed` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetSfrIndex.cfg` | `FreshIndex` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetSfrLc.cfg` | `WholeEmbedded` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetSfrOrder.cfg` | `AirOrder` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetSfrStaleTerm.cfg` | `TermOwner` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetSplitTimeout.cfg` | `AirOrder` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetStaleTerm.cfg` | `TermOwner` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotNetStrictAck.cfg` | `ExactlyOneReply` | FAIL | known-answer protocol-policy alternative documented in Hotspot network stream |
| `HotspotUplinkTrunk.cfg` | `VoiceOrder` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `HotspotUplinkTrunkClose.cfg` | `OneClosePerCall` | FAIL | pre-fix model fixed by PR #1553 (`pr/dmr-hotspot`) |
| `ModemContract.cfg` | `TapComplete` | FAIL | pre-fix model fixed by `fix/dmr-rc-tap-identity` |
| `ModemContractAirKnown.cfg` | `KeyedReportsValidated` | FAIL | known-answer keyed chip-CRC trust documented in DMR modem event contract |
| `TxSlotPhaseStale.cfg` | `ReplyOtherTsSlot` | FAIL | pre-fix HR_C7000 b19 phase choice; the current b31 fix is in `fix/dmr-key-in-call-hang` |
| `PrivacyControl.cfg` | `AllContentCovered` | FAIL | finding “Clear Talker Alias/GPS on privacy channels” |
| `RadioGlueControl.cfg` | `StunBlocksPending` | FAIL | pre-fix model fixed by `fix/dmr-t3-grant-match` |
| `RcCeaseControl.cfg` | `HonorsCease` | FAIL | pre-fix model fixed by PR #1559 (`fix/dmr-rc-cease-once`) |
| `RcCeaseFirst.cfg` | `NoFalseStop` | FAIL | known-answer policy alternative documented in Reverse-channel transmitter interrupt |
| `StandaloneSfrCollision.cfg` | `EmbeddedOwner` | FAIL | pre-fix model fixed by `fix/dmr-sfr-hang-and-owner` |
| `StandaloneSfrEcho.cfg` | `DistinctCollisionRepeats` | FAIL | pre-fix model fixed by `fix/dmr-sfr-hang-and-owner` |
| `StandaloneSfrHang.cfg` | `HangUsesTerm` | FAIL | finding “SFR hang uses Idle instead of Terminator-with-LC” |
| `SuppSvc.cfg` | `AckAnswersRequest` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `SuppSvcBreak.cfg` | `AckAnswersRequest` | FAIL | known-answer; `Broken` is documented in the Supplementary services table |
| `SuppSvcEcho.cfg` | `AckAnswersRequest` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `SuppSvcEmergency.cfg` | `EmergencyReports` | FAIL | pre-fix model fixed by PR #1549 (`pr/dmr-emergency`) |
| `SuppSvcHeard.cfg` | `OneEmergencyAlert` | FAIL | pre-fix model fixed by PR #1549 (`pr/dmr-emergency`) |
| `SuppSvcReply.cfg` | `EveryReply` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `SuppSvcStall.cfg` | `NoQueuedHang` | FAIL | pre-fix model fixed by PR #1552 (`pr/dmr-data`) |
| `T3AccessBlocked.cfg` | `BlockedBackoff` | FAIL | C-confirmed; `fix/dmr-t3-blocked-backoff` `3a844b1d0` |
| `T3AccessBreak.cfg` | `Eligible` | FAIL | known-answer; `Break` is documented in the Tier III random access table |
| `T3AccessDeadline.cfg` | `FinishWindow` | FAIL | C-confirmed; `fix/dmr-t3-tc-window` `f239249fb` |
| `T3AccessDereg.cfg` | `DeregClearsArea` | FAIL | C-confirmed; `fix/dmr-t3-dereg-area` `de0d624a2` |
| `T3AccessHunt.cfg` | `HuntOnNoAnswer` | FAIL | C-confirmed; `fix/dmr-t3-reg-hunt` `9b70ff926`, `481ebbcf4` |
| `T3AccessReply.cfg` | `RightResponse` | FAIL | C-confirmed; `fix/dmr-t3-dereg-reply` `1d4d975bd` |
| `T3AccessRetry.cfg` | `RetryBackoff` | FAIL | pre-fix model fixed by PR #1557 (`pr/dmr-t3`) |
| `T3AccessUdtBreak.cfg` | `UdtAssemblyCoherent` | FAIL | known-answer documented in the Tier III supplementary services table |
| `T3CallsBreak.cfg` | `PrivateParties` | FAIL | known-answer documented in the Tier III call grants and return table |
| `T3CallsControl.cfg` | `AccessGrantMatches` | FAIL | pre-fix model fixed by `fix/dmr-t3-grant-match` |
| `T3CallsSuplBreak.cfg` | `AuthenticatedChanges` | FAIL | known-answer documented in the Tier III supplementary services table |
| `T3CallsSuplControl.cfg` | `StunBlocksUserTx` | FAIL | pre-fix model fixed by `fix/dmr-t3-grant-match` |
| `TextMsgControl.cfg` | `OpenIdentity` | FAIL | pre-fix model fixed by PR #1547 (`fix/dmr-inbox-open-identity`) |
| `TxEmbLcNoLock.cfg` | `NoTornLc` | FAIL | known-answer documented in Issue #898 |
| `WakeBreak.cfg` | `QualifiedStart` | FAIL | known-answer; `Break` is documented in Repeater wake-up |
| `WakeBudget.cfg` | `WakeBudget` | FAIL | pre-fix model fixed by PR #1558 (`pr/dmr-access`) |
| `WakeDrop.cfg` | `DropHandled` | FAIL | pre-fix model fixed by PR #1558 (`pr/dmr-access`) |
| `WakeMonitor.cfg` | `QualifiedStart` | FAIL | pre-fix model fixed by PR #1558 (`pr/dmr-access`) |
| `WakeTimer.cfg` | `SyncWindow` | FAIL | pre-fix model fixed by `fix/dmr-wake-sync-window` |
| `DataServiceControl.cfg` | `Addressing` | FAIL | pre-fix model fixed by `fix/dmr-data-all-call` (PR #1571) |

## DMR FEC and CRC codes (`lean/`, ETSI TS 102 361-1 V2.7.1 Annex B)

`DmrFec/Spec.lean` restates tables B.11 to B.18 and clauses B.3.6 to B.3.8. `DmrFec/Props.lean` proves, by evaluation
(`native_decide`, which trusts the Lean compiler):

| Property | Codes |
|---|---|
| The generator matrix is systematic | Golay (20,8), QR (16,7), Hamming (17,12), (13,9), (15,11), (16,11), (7,4) |
| Minimum distance is the one in the clause title (Golay: 8) | the same |
| Table B.18 equals the generator polynomial (B.10) on every message | RS (12,9) |

`run_fec.sh` prints the model's vectors and runs the C encoders on the same inputs:

| Code | Vectors | C function |
|---|---|---|
| Golay (20,8), QR (16,7), Hamming (13,9), (15,11), (17,12), (7,4) | every message | `dmrFecGolay2087Encode`, `dmrFecQr1676Encode`, `dmrFecHamming1393Encode`, `dmrFecHamming15113Encode`, `dmrCachHamming1712Encode`, `dmrCachTactEncode` |
| RS (12,9) parity | zero, 36 single-octet, 500 random | `dmr_rs129_parity` |
| CRC-8 (Short LC) | 500 random | `dmrShortLcCrc8` |
| CRC-CCITT | 500 random of 10 and 12 octets | `dmr_crc_ccitt` |
| RC Single Burst BPTC | all 16 commands; every received field through three bit errors | `dmrFecRcEncode`, `dmrFecRcDecode` |

The sections below extend these first comparisons to decoders, masks, the remaining CRCs, BPTC and interleaving,
and the rate 3/4 trellis.

**Check of the check (2026-12-06):** 10 single-constant mutants of the C (Hamming columns, Golay and QR generators, an
RS coefficient, the CRC-CCITT polynomial and inversion, the CRC-8 polynomial, the TACT and Hamming (17,12) polynomials)
each made `run_fec.sh` fail.

## DMR privacy (`lean/DmrFec/Privacy.lean`, `tla/Privacy.tla`)

TS 102 361-1 V2.7.1 defines a PI header as Data Type 0 with BPTC(196,96), CRC-CCITT and mask `6969` in clauses 6.2,
9.3.6, B.1.1, B.3.8 and B.3.12. It explicitly reserves the 80 privacy-information bits rather than defining their
layout. The `PI` bit in the voice EMB is the pre-emption and power-control indicator of clause 9.3.2, not a privacy
flag. The vectors therefore make only the framing and CRC claim against ETSI. The algorithm, key ID, MI, IV and AMBE
keystream layout are RadioFoundry's documented DMRA contract (`docs/spec/dmr-voice.md` 5.1). AES-256 is checked against
the FIPS 197 C.3 known answer, and its OFB construction follows NIST SP 800-38A 6.4.

| Vector | Count | C checked |
|---|---:|---|
| PI payload and complete DT 0 air burst | 2 | the private `dmr_call.c` PI builder, CRC/mask, BPTC, slot type and BS data sync |
| AES-256 block | 1 | `aes256Init`, `aes256Encrypt` |
| MI to superframe IV | 4 | `dmrAesMiNext`, `dmrAesIv` |
| OFB keystream, A-F | 24 | `dmrAesBurstKeystream` |
| Three AMBE frames around voice sync / EMB centers | 2 | `dmrAesApplyBurst`; all 49 parameter bits, with the 48 center bits unchanged |
| Basic-privacy voice paths | 2 | Motorola bit 48 stays clear; Anytone silence and parameter bits 24-43 all-zero stay clear, an adjacent frame changes |

The existing 128 EMB vectors cover both values of clause 9.3.2's PI bit for every color code and LCSS. Privacy does
not touch a burst's sync, EMB or slot type: its hook receives only the three 72-bit AMBE frames. The complete PI-burst
vector separately checks Data Type 0 and its center sync. `run_fec.sh` agrees on all privacy rows and 146,572 rows in
the combined lane. Seven mutants all fail: the PI mask, AES reduction polynomial, MI feedback, IV offset, OFB skip,
AMBE parameter bit 48 and Anytone zeroed-frame exception.

The TLA+ model covers LC privacy selection, PI key ID, PI loss, encrypted late entry, same-LC resume, data privacy and
both hotspot PI paths. A PI heard before late entry is attached only to an LC with the privacy service option. Late
entry needs two consecutive voice bursts before `rx_late_entry` opens the call. After a fade or sync loss,
`rx_resuming` retains the PI only for the same LC; a new pending PI supersedes it. `rx_voice`/`rx_play` then send AES
voice to the sink only after a PI header selects our key; a missing PI or another key ID is dropped. Motorola BP
encrypts packet data; Anytone BP and AES block it because they have no packet-data form. `hotspotSplit` / `hotspotSfr`
preserve a PI header;
the legacy simplex hotspot accepts and drops one as its documented non-privacy-capable behavior.

| Config | Result |
|---|---|
| `PrivacyControl.cfg` (current C) | violates `AllContentCovered`: basic privacy sends a talker-alias LC clear |
| `PrivacyFixed.cfg` (suppress alias and GPS on every encrypted channel) | holds, 300,057 generated / 24,990 distinct states |
| `PrivacyKnownAnswer.cfg` | violates `NoWrongAudio` by playing protected voice without a usable key |
| `PrivacyLateKnownAnswer.cfg` | violates `LateEntryPair` by opening on the first voice burst |
| `PrivacyResumeKnownAnswer.cfg` | violates `ResumeKeepsPi` by dropping the PI state when the same encrypted LC resumes |

The control counterexample is present in C. An uncommitted host probe drove `dmr_call.c` through the simulated modem
and decoded its transmitted embedded LCs:

```
basic: clear_alias_lc=2 clear_gps_lc=2
aes: clear_alias_lc=4 clear_gps_lc=0
```

Thus the owner rule "encrypted channel = all content" is not met: talker alias goes clear under basic privacy and AES,
and GPS goes clear under basic privacy. AES already suppresses GPS. Voice, packet data, LC addresses and control
signalling have different protocol roles; this model's policy property covers the requested voice, packet data,
talker-alias and GPS content only. It does not claim ETSI defines the proprietary privacy bytes, prove AMBE itself,
or establish RF interoperability.

## Decoders (`harness/fec_decoders.c`)

The minimum distances proved in Lean give each decoder a contract: correct every error up to t = (d-1)/2 bits, and
for an even d refuse every word with t+1 errors. Checked exhaustively on the C decoders: Golay(20,8) up to 4 errors,
QR(16,7) up to 3, the Hamming codes for 1, and RS(12,9) for every single bad octet and random double ones
(2.7 million cases, no failures).

```
cc -std=c11 -O2 -Icore -Ihal -Iinclude -I. -o build/formal/fec_decoders formal/harness/fec_decoders.c \
  core/dmr/fec/dmrFec.c core/dmr/fec/dmrCach.c core/dmr/call/dmr_lc.c && build/formal/fec_decoders
```

## Soft decoding and remaining LC/FEC helpers

The remaining Annex B entry points use the same Lean matrices, CRCs and field layouts as the encoders above.
`Embedded.lean` adds the CACH inverse, Short-LC packing and Hash ID. `Fields.lean` adds the A-F LCSS selector and
privacy field. `Rc.lean` composes the complete outbound RC field. The native-decided properties now include the
CACH interleave inverse on every TACT value and representative payload boundaries, the A-F LCSS sequence and the
BPTC component-code distance product 9.

`run_fec.sh` compares 5,270 new C rows: clean and corrupted reserved-bit BPTC decodes, EMB and slot type decodes,
every TACT word through one error, CACH deinterleave, valid and wrong-CRC Short LC, Hash ID, privacy fields, complete
RC fields and the LCSS selector. The complete lane agrees on 146,316 vectors.

`harness/soft_decoders.c` uses seed `0x36119696` and reports counts so a changed random stream is visible:

```
soft-bptc seed=36119696 clean=500/500 hard-correctable=2000/2000 invalid-refused=500/500 random-accepted=2000/4000
soft-comb seed=36119696 recovered=128/128 equal-kept=1 score-kept=1 different-separated=1
soft-decoders: checks=7134 failures=0
```

Thus an error-free soft BPTC input equals `dmrFecBptcDecodeR`; every sampled pattern the hard decoder corrects has
the same output; and `dmrSoftBptcDecode` with the CRC callback never reports a payload whose CRC fails. The combiner
recovers independently noisy copies, keeps equal or better chip payloads and separates different bursts.

Contract note, not a finding: `dmrSoftCombTake` checks the BPTC codeword and score, not the decoded control PDU's
CRC, so its output is unverified. Staging and combining run only after the chip reports a failed CRC. Callers must
keep that verdict false, and a downstream receiver may use the combined payload only if its applicable CRC passes.
The harness checks that gate with a BPTC-valid CSBK carrying a wrong CRC. TS 102 361-1 B.1.1 defines the BPTC code,
B.3.8 defines the CRC, and B.3.12 requires the receive mask before the CRC check; ETSI does not specify soft
combining.

`formal/mutate.sh formal/mutants/soft.tsv` kills all 15 mutants: soft interleave/sign/acceptance, combiner distance and
score, TACT, Short-LC CRC/hash, BPTC/EMB/slot decoders, privacy and RC fields, and LCSS selection.

## Embedded LC reassembly (`tla/EmbRx.tla`)

The burst layout comes from the spec. Bursts B-E carry the four fragments, with LCSS first, continuation,
continuation, last. A and F carry no fragment. The receiver is written from the C: `dmr_emb_rx_push` and its one
caller, the hotspot's network path in `core/hotspot/hotspotSplit.c`. It follows LCSS and a count, and A and F
pass it by. That makes this a robustness check of the implementation, not a spec conformance check. The spec defines
what goes out on air, not how a receiver joins the fragments.

The invariant: an LC is joined only from the four fragments of one superframe.

| Config | Receiver | Result |
|---|---|---|
| `EmbRx.cfg` | as written | violated: B of one superframe, then C, D, E of a later one |
| `EmbRxFixed.cfg` | reset after any lost burst | holds (300 states) |

```
cd formal/tla && java -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -config EmbRx.cfg EmbRx
```

A and F never reach the reassembler, so with today's code four lost frames are enough: C, D and E of one
superframe and B of the next. A reset when burst A arrives would still leave a six-frame loss (C through B)
uncaught. The voice index the host sends can't see that loss either, because the indexes still run in order.
A fix has to see the gap in arrival time.

`harness/emb_mix.c` runs the stitched trace on the C, 200,000 trials for each kind of LC change. The alias and GPS
rows are the ones that matter: the hotspot passes the host's talker alias and GPS through, so one call carries
different LCs in consecutive superframes.

| LC change between the superframes | Accepted | Accepted, equal to neither LC sent |
|---|---|---|
| Any two LCs | 20 | 5 |
| Same group, new source ID | 10,597 | 296 |
| Voice LC to alias header | 272 | 48 |
| Alias block 1 to block 2 | 1,226 | 52 |
| Voice LC to GPS | 264 | 46 |

In ordinary alias rotation, about 1 stitch in 4,000 yields a wrong LC, and the hotspot sends that LC on air in
burst A. A stitch needs four or more frames lost in a row on the host link inside one call. The assumption, not
checked here, is that the host already fills network gaps before they reach the serial link, so exposure is low.

## Mutation testing

Each mutant is one change to a disposable copy of the C. A mutant is killed when the Lean vectors
(`run_fec.sh`) or the decoder contracts (`fec_decoders`) fail. The unmutated baseline passes both.

| Mutant | Killed by |
|---|---|
| CS: sum mod 32 | vectors |
| Embedded LC: CS bits reversed | vectors |
| Embedded LC: 11 data bits in row 2 | vectors |
| Embedded LC: column parity row zero | vectors |
| Short LC: parity row drops row 2 | vectors |
| CRC-8 over 27 bits | vectors |
| CACH: TACT bit order reversed | vectors |
| Golay decoder accepts 4 errors | decoders |
| QR decoder accepts 3 errors | decoders |
| Embedded LC decoder skips the checksum | decoders (after adding the wrong-checksum case) |
| Embedded LC decoder tolerates 2 bad columns | survives |

The checksum mutant survived at first: no harness exercised the embedded LC decoder. `fec_decoders` now covers it.
Every 1- and 2-bit error is corrected or refused, never turned into another LC. A matrix that is valid row by row and
column by column but carries a wrong checksum is refused. That case kills the mutant.

The 2-bad-column survivor is a policy choice, not a fault. With up to two bit errors it still never returns a wrong
LC. It only accepts two errors in the parity row, which the code refuses today.

Slice 1 also killed 10 mutants (H15113, H1393, Golay and QR generators, RS, CRC-CCITT and its inversion, CRC-8,
TACT, H1712).

## Issue #898: alias text in the call's LC addressing (`tla/TxEmbLc.tla`)

#898 reports a call from a DM-32UV received with group address `56 45 37` and source `4B 41 00`. Those are
octets 3-8 of the radio's talker alias header LC, `VE7KA\0`. The model covers the transmit handoff on the HR_C7000
path, written from the C:

- `dmr_call.c` sets the embedded LC for each superframe (voice, alias, voice, ...).
- The driver copies it into `emb_lc` under `lock()`.
- The slot interrupt reads `emb_lc` when it arms burst A.
- `lock()` masks modem interrupts 29-32, the slot interrupts among them (`platform/hrc7000/irq.c`).

The LC is modeled as three parts, so a copy can be cut between octets.

| Config | Result |
|---|---|
| `TxEmbLc.cfg` (as written, locked) | holds: every burst A carries one whole LC, every header the voice LC |
| `TxEmbLcNoLock.cfg` (known answer, no lock) | violated: burst A armed mid-copy carries a torn LC |

A torn copy has exactly #898's signature. `memcpy` writes octet 0 first, so a tear while switching from an alias
LC back to the voice LC gives voice octets 0-2 (FLCO 0, a group call) and alias octets 3-8 as the addresses.

The lock was already there in the firmware #898 reports (fd9176b1), and the software handoff can't tear. So the
fault is outside this model. The best remaining suspect is the same tear one level down, at the chip:

- `arm` writes the 10 LC bytes into the chip's TX RAM one at a time (`write_tx_ram`).
- The chip encodes the embedded LC from that RAM.
- If the chip reads it while the bytes are being written, the result has the same layout. Neither the datasheet nor
  this model says when the chip reads TX RAM.

A bench test can settle it. Send long overs with an alias set, capture with the SDR, and look for LCs that are
neither the voice LC nor an alias LC at the alias-to-voice switches.

## CRC-9, CRC-32, RC CRC

`DmrFec/Crc.lean` adds these ETSI TS 102 361-1 V2.7.1 comparisons.

| Clause | Vectors | What is checked |
|---|---:|---|
| B.3.9 | 120 | `dmrDataCRC32`, three inputs at each length from 1 to 40 octets |
| B.3.9, B.3.12, 9.2.3/8/16 | 210 | Last data PDU at all three rates, 99 confirmed and 111 unconfirmed |
| B.3.9, 9.2.5 | 16 | Selective response data PDU with its CRC-32 |
| B.3.9, 9.2.12 | 25 | Last rate 1/2 data PDU from the defined short-data text builder |
| B.3.10, B.3.12 table B.21 | 384 raw, 384 masked | `dmrDataCRC9` at every serial number for each of the 10-, 16-, and 22-octet block sizes |
| B.3.13, B.3.12 table B.21, B.2.2.2 | 16 encode, 2,048 decode | Every command through `dmrFecRcInfo` and every 11-bit word through `dmrFecRcInfoDecode` |

CRC-32 fills each word high octet first and feeds the division low octet first (figures B.8AA and B.8B). Odd
raw-CRC test inputs complete the last word with a zero in its low octet. The remainder is not in PDU order yet.
Section 8.2.2.0 puts the four CRC octets after data and padding in the last block. Sections 9.2.3, 9.2.8, and
9.2.16 keep that layout at all rates, and 9.0 describes PDU order before interleaving. The B.3.9 sentence before
Figure B.8C says less significant octets appear first, and the figure's bit ranges run `b7..b0`, `b15..b8`,
`b23..b16`, `b31..b24`. The figure's confusing `3rd` through `0th` labels are not ascending wire indices.
Thus remainder `12345678` is serialized as `78 56 34 12`, not `12 34 56 78` or `34 12 78 56`.

B.3.12 leaves the message CRC unmasked. In confirmed blocks B.3.10 includes the serialized CRC-32 in the last
block's CRC-9, and table B.21 masks that CRC-9. The last-PDU vectors compare every payload octet against the real
builders, including the confirmed serial number and masked CRC-9. They span one to three blocks, zero and nonzero
padding, and odd and even payload lengths. For example, the one-octet `01` rate 1/2 unconfirmed payload has
remainder `4f576811` and last PDU `01000000000000001168574f` in both Lean and C. All 251 CRC trailer vectors
agree. These are PDU octets before FEC, not four contiguous octets in the modulated burst.

The Lean proof checks that undoing the CRC-9 inversion makes the codeword divisible by the generator for every
nine-bit message. The RC information-word comparison is separate from the Single Burst BPTC comparison below.
Flipping bit 0 of the Lean RC mask made 48 vectors disagree. `formal/mutate.sh formal/mutants/crc.tsv` killed all
11 C mutants, including both new trailer-order mutants.

## Reverse Channel Single Burst BPTC

`DmrFec/Rc.lean` models TS 102 361-1 V2.7.1 B.2.2.2, figure B.4A and tables B.5A/B.5B. It places the 11 RC bits in
a Hamming(16,11,4) row, places each bit's complement below it for odd column parity, and maps matrix index `i` to
interleave index `i × 17 mod 32`. TX(31), the first transmitted bit, is bit 31 of the resulting word.

| Lean property | Exhaustive scope | Result |
|---|---:|---:|
| Raw RC BPTC minimum distance | all 2,048 information words | 8 |
| Encode/decode round trip | all 16 CRC-valid commands | pass |
| Decoder correction contract | all error masks of weight 0–3 for all 16 commands | 87,824 / 87,824 pass |

| Vector kind | Count | C function | Agree | Disagree |
|---|---:|---|---:|---:|
| `rc_bptc_enc` | 16 | `dmrFecRcEncode` | 16 | 0 |
| `rc_bptc_dec` | 87,824 | `dmrFecRcDecode` | 87,824 | 0 |

The full gate agreed on 136,934 vectors, including 87,840 for this lane. Distance 8 supports correction through three
bits, and the C API accepts exactly that radius. `formal/mutate.sh formal/mutants/rc.tsv` killed 5 / 5 encoder and decoder
mutants: a Hamming parity bit, odd column parity, the interleave multiplier, the distance-three boundary, and command
15 coverage. These checks end at the 32-bit RC field. The surrounding EMB field, modem behavior, RF timing and
interoperability are not proved here.

## Rate 3/4 trellis

`DmrFec/Trellis.lean` models TS 102 361-1 V2.7.1 B.2.4, figures B.7/B.8 and tables B.6–B.10, with the dibit values
from table 10.3. `native_decide` checks all 64 state/tribit entries and proves that each of the 16 dibit pairs has
exactly one constellation point. The vectors compare all 196 transmitted bits for 500 seeded random 18-octet inputs,
all-zero, all-one, and the collision witness below. The unused low nibble of the last vector octet is zero.

The C checks exercise `fec_trellis_encode` and `fec_trellis_decode` at `FEC_TRELLIS_3_4` and the independent
`dmrDataBurstToFrame`/`dmrDataFrameToBurst` implementation. The hotspot places the information bits on either side of
the 68 center bits (figure 6.5). `bsOutboundRawSlot` delegates the 18-octet, host-CRC burst to that path and replaces
the MS sync with BS data sync. A separate host check with split duplex enabled matched all 503 BS bursts on those
196 bits, BS data sync, and slot type. The hotspot table comments miscite B.7/B.8/B.9 for interleave/FSM/constellation. The
tables are B.9/B.7/B.8 respectively, and their contents agree with the model.

| Decode input | Recovered on both paths | Wrong, detectable (metric > 0) | Wrong, another codeword (metric 0) |
|---|---:|---:|---:|
| Clean | 503 / 503 | 0 | 0 |
| One bit flipped in one dibit | 98,588 / 98,588 | 0 | 0 |
| Both bits flipped in one dibit | 3,402 / 49,294 | 45,892 | 0 |
| Two distinct dibits substituted (sampled) | 4,416 / 10,060 | 5,634 | 10 |
| Three distinct dibits substituted (sampled) | 2,609 / 10,060 | 7,447 | 4 |

Lean checks that a path split changes at least two bits and a reunion changes at least one more. Termination at
state zero guarantees a reunion. This gives minimum hard-bit distance at least 3 and minimum dibit distance at
least 2. The same witness attains both bounds. `000000000000000000000000000000000000` and
`400000000000000000000000000000000000` differ at transmit dibits 0 and 26 (zero-based), by two bits and one bit
respectively. One bit is always uniquely correctable, but one arbitrary dibit need not be. B.2.4 specifies the
code, not a receive decision rule.

For the all-zero input, substitute dibit 0 with `11`. The received word is
`e2222222222222222222222222222222222222222222222220`. It is one dibit from both answers but only one **bit** from
`400000000000000000000000000000000000`. Both C paths output that wrong payload. The shared decoder reports metric
1, which signals damage, not success. The hotspot discards its metric and returns `true` even though the received
word is not in the code. This is a block-level acceptance defect, not a violation of a B.2.4 decoder requirement.
The clean and corrupt last-block replays exercise the same rate 3/4 unconfirmed packet. The clean packet passes
reassembly and the corrupt one is rejected by `dmrDataRxBurst` at CRC-32.

Impact: given damaged hard dibits on the hotspot frame path, the hotspot can pass a wrong block onward without
flagging it. The replayed peer drops the packet instead of showing a wrong message. The one-dibit witness needs
a `+1` to `-3` symbol error, unlikely on a clean link. The table measures injected substitutions, not RF rates.

The gate compares both payloads on all 168,505 decoder inputs, checks single-bit recovery, and compares the
shared decoder's distance to Lean's minimum distance on the two- and three-dibit samples. The harness also
re-encodes the chosen path to check that its distance matches the returned metric. Recovery counts and first
wrong vectors are in `build/formal/trellis.txt`. `formal/mutate.sh formal/mutants/trellis.tsv` killed all nine
Rate 3/4 mutants, including the hotspot `DIBIT_LEVEL` distance switch, and all five frame-conversion mutants.

## Hotspot Rate 1/2 and Rate 1 frame conversion

`DmrFec/Trellis.lean` now composes the existing BPTC(196,96) model for Rate 1/2 and models the Rate 1 mapping in
TS 102 361-1 V2.7.1 B.2.5 table B.10B. `rate1_bit_order` checks every one of the 192 payload positions and the four
zero pad positions; `rate1_roundtrip` checks every single-bit basis vector. B.1.1 requires the 96 Rate 1/2 information
bits plus four zero reserved bits before its row/column codes. B.2.5 requires 192 Rate 1 bits with four zero pad bits
between the two 96-bit halves.

The `data12_frame`/`data1_frame` vectors call `dmrDataBurstToFrame`, extract all 196 information bits around the
68-bit center, and compare them with Lean. The `data12_decode`/`data1_decode` vectors build that exact information
field and call `dmrDataFrameToBurst`. Each direction covers 503 payloads per rate: zero, all ones, and 501 seeded
random values. All 2,012 new rows agree; the complete gate agrees on 148,328 vectors. The added mutants move the
Rate 1 pad boundary, move the decoder boundary, reject each public payload length, and shift the Rate 1/2 codeword.
The proof ends at the 196 information bits. Slot type and sync are already covered by `FEC-FIELDS`; RF timing and
interoperability are not proved.

## LC PDUs, talker alias, GPS Info

`DmrFec/Lc.lean` models TS 102 361-2 V2.5.1 §§5.4.3, 7.1.1.1–7.1.1.5, 7.2.1, 7.2.15–7.2.19 and Annex B.1.
The common header comes from TS 102 361-1 V2.7.1 figure 7.1 and §9.3.10.

| Vector kind | Passing | Coverage |
|---|---:|---|
| `lc_pack`, `lc_unpack` | 1,024 each | Both call types, random and boundary IDs, all standardized service option combinations |
| `lc_is_voice` | 256 | Every first octet; PF and R vary independently of all six FLCO bits |
| `ta_encode` | 452 | Every length from empty to capacity for 7-bit and ISO 8-bit, including the C encoder's ISO fallback selectors |
| `ta_push` | 1,583 | All four wire formats and every length, including multibyte text, reverse order and every single missing PDU |
| `gps_encode`, `gps_decode` | 640, 568 | All eight error codes, signed random points across the full range, wire extrema and out-of-range encoder inputs |

The voice model clears PF, FID and reserved bits for standardized PDUs. Privacy is undefined here, and the model sets
the broadcast bit only for group calls. The alias length counts code units, not Unicode scalar values. The receiver
can conclude that one alias is complete once it has its header and every required block opcode. The spec does not
prescribe buffering, preview text or how to associate blocks with different aliases. The harness compares the completed
text with the C display policy (printable ASCII, or one `?` per other scalar) and checks completeness after each push.
The model zero-fills unused payload bits and decodes a length-zero header. The C transmit API omits an empty alias
and sends only 7-bit or ISO 8-bit, mapping both Unicode selectors to ISO 8-bit. Unicode receive vectors are built
directly from the wire model.

For GPS, the plain-text spec's `225` and `224` mean 2²⁵ and 2²⁴, from the field widths in table 7.3. The coordinates
denote cell centers. The harness uses nearest-center quantization and rounds decoded centers to the nearest
`1e-7` degree, with half ties away from zero. The spec describes the representable range, not how to handle API inputs
outside it. The clamp vectors exercise the C API policy, including the asymmetry of the two's complement endpoints.

### Findings

Finding vectors keep the spec expectation. Run `LC_FINDINGS=1 formal/run_fec.sh` to compare them and get
`DISAGREE`. They are excluded from the passing baseline and mutation run.

| Finding | Wire vector (hex, PDUs separated by spaces) | Spec and display expectation | C result |
|---|---|---|---|
| Unicode completion counts scalars instead of code units (§§5.4.3, 7.2.18–7.2.19) | `04008c5d23e282ac26` (UTF-8) and `0400c6d83dde000404` (UTF-16BE) | All six UTF-8 or three UTF-16BE units are in the header. Complete, displayed as `]#?&` and `??`, respectively. | Incomplete for both. Without a padding unit or all four PDUs, C waits for six or three rendered characters. |
| In-band U+0000 is treated as padding (§§5.4.3, 7.2.18–7.2.19) | `04008e410042434445 050046000000000000` | Seven UTF-8 code units. Incomplete after the header, then complete with `A?BCDEF`. | Complete with `A` after the header, still `A` after block 1. |
| GPS rejects a valid coordinate pair (§§7.1.1.3, 7.2.15–7.2.17) | `080000000000000000` | Latitude 0°, longitude 0°, position error code 0 (less than 2 m). | Rejected as no fix, regardless of the position error field. |

Position error code 7 may indicate a failed fix under §7.2.15. The model still decodes its coordinate fields.
The same rejection at codes 0-6 is not explained by that note. On `origin/main`, 31 `ta_push_finding` trace rows and
eight `gps_decode_finding` vectors disagree. `fix/dmr-alias-code-units` has RED `eef96bb9f` and GREEN `3c72cd04b`;
`fix/dmr-gps-zero` has RED `5ff4379a7` and GREEN `23e440fe4`. With both production fixes overlaid, the finding run
has only three disagreements: two trace rows for the existing in-band-NUL padding policy and one GPS code-7 policy
vector. No passing kind changed.

The complete gate agrees on 146,572 vectors (5,547 for this lane). Changing Lean's GPS opcode from 8 to 9 makes 1,208
vectors disagree. `mutants/lc.tsv` checks ten mistakes across all seven C entry points, with no survivors.

## Call receive

[CallRx.tla](tla/CallRx.tla) models `dmr_call_poll`, `handle_event`, `rx_burst`, `rx_header_lc`, `rx_lc`,
`rx_late_entry`, `rx_embedded`, `rx_end`, `cc_known`, `ts_known`, `le_reset`, and the receive/reply timer helpers in
[dmr_call.c](../core/dmr/call/dmr_call.c). It follows one color code and timeslot, with ordered burst opportunities
60 ms apart. The modem reports a complete LC at F only if this
superframe's B–E fragments arrived. The core never calls `dmr_emb_rx_push` or `dmr_emb_lc_decode_bits` on this path.
The hotspot host path that calls the software reassembler is covered by `EmbRx.tla`.

TS 102 361-1 §§5.1.2 and 7.1.3 specify framing, including outbound data sync in place of the next A.
TS 102 361-2 §§5.2.1 and 5.2.2 cover group and individual voice addressing, late entry, and end of transmission.
Section 6.1 permits stopping on transmit timeout without a terminator. The local receive fade is 390 ms, first
observed at 420 ms on the model's 60 ms grid. It is not the repeater's call hangtime. The data trace uses a
base-station outbound data header followed by seven rate-1/2 blocks (TS 102 361-3 §5.3.1.1).

| Config | TLC result |
|---|---|
| `CallRx.cfg` | `NewOverIdentity` fails. Alpha's F arrives, Alpha's terminator and Bravo's header are lost, then Bravo's A arrives with Alpha still shown. |
| `CallRxData.cfg` | `DataEnds` fails. Data header replaces the next A, but Alpha stays open. |
| `CallRxDataFade.cfg` | `FadeBound` fails on the same trace at 420 ms after F. The sixth data block refreshes the voice timeout. |
| `CallRxGapFixed.cfg` | Pass, 10,901 distinct states. Reacquire after a missing slot that could have carried a new header. |
| `CallRxTimeoutFixed.cfg` | Pass, 8,229 distinct states. Same rule when the previous sender stops without a terminator. |
| `CallRxDataFixed.cfg` | Pass, 23 distinct states. Treat the outbound data sync as end of voice. |
| `CallRxControl.cfg` | Pass, 24 distinct states. No losses, stock receiver. |
| `CallRxHandoff.cfg` | Pass, 1,251 distinct states. Headerless source change at a superframe boundary on a continuous downlink. |
| `CallRxEarly.cfg` | Known-answer failure. Report the LC on B rather than F. With the header lost and only B's fragment received, `LateEntryEvidence` fails. |
| `CallRxTimersControl.cfg` | Pass, 19 distinct states. Fade closes at the configured boundary and a reply is active strictly before its group/private deadline. |
| `CallRxTimersKnownAnswer.cfg` | `FadeBound` fails at state 15 when `elapsed` uses `>` instead of `>=`. |
| `CallRxReplyKnownAnswer.cfg` | `ReplyTimer` fails when `before` keeps the reply active at its deadline. |

The fade, resume, and reply windows are RadioFoundry policy, not ETSI timer values. ETSI TS 102 361-2 §5.2.1.1
defines call hangtime but does not set these MS-local values. The fixed receive configs remain the reference behavior
for the landed lost-header/data-sync deviations; the timer control uses current C behavior.

### Call admission and digital monitor

The same model now follows `group_listened`, `own_echo`, `rx_accept`, and `rx_recheck`. It distinguishes the selected
group, an unlisted group, a private call to this MS, and a recent repeater copy sourced by this MS. Digital monitor
widens group and individual admission, then rechecks a call already identified as `RXC_OTHER`; it does not admit the
recent own echo. TS 102 361-2 §§5.2.1, 5.2.2 and 5.3.2 supply the group, individual and all-call addressing rules.
TS 102 361-1 V2.7.1 Annex A defines two mutually exclusive schemes. A system without partitioned addressing uses
`0xFFFFFF` to address every MS. A partitioned system uses `0xFFFFF0` through `0xFFFFFF` for the respective
partitions, and only one scheme may exist in a system. RadioFoundry implements the non-partitioned scheme:
`0xFFFFFF` addresses every MS, while `0xFFFFF0` through `0xFFFFFE` are ordinary IDs admitted only by the normal
group or individual match. Partitioned addressing is not implemented and is outside this model's scope.

| Config | TLC result |
|---|---|
| `CallRxFilterControl.cfg` | Pass, 64 distinct states. Current C follows the non-partitioned scheme. |
| `CallRxFilterAllBroken.cfg` | Known-answer `AddressedPlays` failure at state 34: rejecting `0xFFFFFF` violates non-partitioned All-ID admission. |
| `CallRxMonitorControl.cfg` | Pass, 56 distinct states. Widening the filter starts the current unlisted group call. |
| `CallRxFilterBroken.cfg` | Known-answer failure in 10 states: bypassing admission plays an unlisted group. |

The monitor rule is RadioFoundry policy; ETSI defines the addresses but not the UI control that widens reception.

The temporary `dmrCallTest` probes replayed both failures at the modem interface. After the lost terminator and
header, the stack played three frames of private call `9997031 → 9997041` with `9997030 → TG 91` still shown.
At Bravo's F it showed the correct private call and stopped playing it. With the data header and seven blocks in
place of more voice, the stack was still in `RX_VOICE` with no voice sink end at 480 ms after F.

A heard new header replaces the old identity even if the terminator was lost. A headerless handoff is not the
normal ETSI sequence for a new over. In a continuous outbound stream the new source is knowable at the next valid
voice LC, and the model checks replacement there, not during the preceding A–E. The gap variant models a
conservative policy and can also mute a call that is merely fading. Neither variant is a C change. The model does
not exercise chip reassembly, bit errors, delayed reports, or RF interoperability.

## Confirmed data receive

[`tla/CnfRx.tla`](tla/CnfRx.tla) models `confirmedHeader`, `confirmedBlock`, `confirmedFinish`, and the stall and
retry flags in `dmrData.c`, plus `dmrDataServiceRxBurst`, `dmrDataServiceTick`, `rxResult`, `handlePacket`,
`rxDuplicate`, and `peerFind` in `dmrDataService.c`. The checks come from TS 102 361-1 §§9.2, 9.3.23–9.3.25 and
table 8.3, and TS 102 361-3 §5.4. The model uses two-block, single-fragment IP packets with S clear and FSN `1000`.
It covers both a sender that steps N(S) and a sender that always uses zero. Data transmissions stay in order,
but responses can be lost or arrive late. CRC-32 and folded duplicate-signature collisions are outside the model.

| Config | TLC result | Temporary C probe |
|---|---|---|
| `CnfRxGiveUp.cfg` | `OnePacket` fails. A holds its first block. A's retry header and B's first header are lost. B's whole retry with F clear and N(S) 0 combines blocks from A and B. | SACK flags `0xfd`, then old block 0 and new block 1 in the buffer. CRC NACK `0x48`, no handoff. The same whole retry passes after the hold is cleared. |
| `CnfRxAge.cfg` | `AtMostOnce` fails. The ACK is lost, the duplicate window expires, and the retry changes `delivered` from `<<1>>` to `<<1, 1>>`. | An identical retry after 20,180 ms got ACK `0x08` and a second packet callback. |
| `CnfRxEvict.cfg` | `AtMostOnce` fails. Four intervening peers evict peer 1 before its retry, yielding `delivered = <<1, 2, 3, 4, 5, 1>>`. | An identical retry after 3,180 ms got ACK `0x08` and a second packet callback for the original peer. |
| `CnfRxGiveUpFull.cfg` | Pass, 149 distinct states. `ZeroFullOnly` NACKs instead of holding blocks for a modeled always-zero sender. | Model variant only. |
| `CnfRxAgeKeep.cfg` | Pass, 4 distinct states. `KeepPeer` keeps duplicate history without expiry. | Model variant only. |
| `CnfRxEvictKeep.cfg` | Pass, 8 distinct states. `KeepPeer` keeps one entry per modeled sender without eviction. | Model variant only. |
| `CnfRxClean.cfg` | Pass, 7 distinct states with losses off. | No-loss control. |
| `CnfRxBadSack.cfg` | `ExactSack` fails. `BreakSack` asks for both blocks when only block 2 is missing (one-based model positions). | Deliberate model break. |
| `CnfRx.cfg` | `Checked` fails when a first-try block has a CRC-9 mismatch but the packet CRC-32 passes. | Intentional receiver policy, not counted as a defect. |
| `CnfRxStrict.cfg` | Pass, 67,751 distinct states with strict CRC-9 admission in the general loss scenario. | Model variant only. |

The three finding probes fed rate 3/4 bursts through `dmrDataServiceRxBurst` and advanced the service clock in
`dmrDataServiceTest.c`. They did not edit receiver state. The age trace requires an ACK loss and a retry delayed
past 20 s. TS 102 361-3 Annex A.1 leaves the response wait to the designer and recommends a 60 s maximum for
the overall data transmission attempt. The age and eviction results show limits of the firmware's duplicate
history, not duplicate inbox entries or a measured frequency on air. The mixed-buffer trace shows a rejected
retry, not delivery of corrupt data.

`Checked` retains the strict expectation. On the first try the C can keep a CRC-9-bad block by arrival position
and accept the packet if CRC-32 passes. It counts the mismatch and still drops CRC-9-bad blocks during selective
retry. The passing switches are bounded model variants, not firmware fixes or a general conformance result.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir build/formal/tlc-CallRxControl -config CallRxControl.cfg CallRx
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir build/formal/tlc-CnfRxClean -config CnfRxClean.cfg CnfRx
```

## Text messages: send, receive and inbox

[`tla/TextMsg.tla`](tla/TextMsg.tla) models a two-block message in each form the conventional data service reads:
Defined Data (`DD_HEAD`), UDT (`UDT_HEAD`), and TMS carried after an unconfirmed data header. The packet shape and
reassembly rules come from TS 102 361-1 V2.7.1 §§8.2, 9.2.6 and 9.2.12–9.2.14. Unconfirmed delivery, confirmed
responses, stop-and-wait retries and short data come from TS 102 361-3 V1.3.1 §§5.3, 5.4 and 6. TMS's application
ACK and two-try limit come from [dmr-data.md §5.1](../docs/spec/dmr-data.md);
ETSI short data's response and limit come from §5.2 there. The inbox model follows `inboxStore`, `sms_inbox_*`,
`ui_svc_msg_*`, and the `message` screen.

| Invariant | Clause or project contract |
|---|---|
| `HeaderAndBlocks` | TS 102 361-1 §§8.2, 9.2.6, 9.2.12–9.2.14: the appropriate header precedes the blocks. |
| `DeliveredWhole` | TS 102 361-1 §8.2.2 and TS 102 361-3 §§5.3, 6.0: only a whole message with its message CRC accepted is delivered. |
| `AtMostOnce` | TS 102 361-1 §§9.3.23–9.3.24 for confirmed retries; `dmr-data.md` §§3 and 5 for the firmware's text duplicate suppression. |
| `ResponseAfterWhole` | TS 102 361-3 §§5.4.2.2, 6.4 and `dmr-data.md` §5.1: an ACK follows successful reassembly. |
| `CreditMatchesMessage` | TS 102 361-3 §§5.4.1.3, 5.4.2.1 and `dmr-data.md` §5.1: the response must match the active peer, message and TMS sequence. |
| `RetryLimit`, `TimeoutResolved` | TS 102 361-3 §5.4.2.1 and `dmr-data.md` §§5.1–5.2: expiry retries within the configured limit, then fails. |
| `OpenIdentity`, `ActionTargetsOpen` | [task flows §7](../docs/ux/task-flows.md#7-read-a-new-message): Reply and Delete are actions on the message the user opened. |

The firmware behavior is a separate switch. `StableOpen = FALSE` stores the opened inbox index, as the current UI
does. `TRUE` is only a candidate rule that keeps the opened identity stable.

| Config | Result |
|---|---|
| `TextMsgRadioControl.cfg` | Pass, 270 distinct states. Clean radio path, stock response matching, including a foreign ACK. |
| `TextMsgLoss.cfg` | Pass, 626 distinct states. Headers, blocks and ACKs may be lost; timeout retries at most twice. |
| `TextMsgDuplicate.cfg` | Pass, 1,794 distinct states. A duplicate block cannot produce a partial message; an ACK-lost whole retry is stored once. |
| `TextMsgReorder.cfg` | Pass, 682 distinct states. Arbitrary block order is rejected by the modeled message CRC and can be retried. |
| `TextMsgControl.cfg` | **Fails `OpenIdentity`, 13 distinct states.** Stock UI: open message 2, then message 3 arrives and index 0 names message 3. |
| `TextMsgUiFixed.cfg` | Pass, 355 distinct states. Candidate identity-stable UI rule. |

### Check of the check

Each invariant has a known-broken config. A failure is an invariant violation, not a TLC parse or type error.

| Mutant config | Deliberate fault | Rejected by | Distinct states before failure |
|---|---|---|---:|
| `TextMsgBrokenFraming.cfg` | Put block 1 before its header. | `HeaderAndBlocks` | 4 |
| `TextMsgBrokenAssembly.cfg` | Deliver reordered blocks despite the message CRC. | `DeliveredWhole` | 61 |
| `TextMsgBrokenDuplicate.cfg` | Store a whole retry again after its ACK was lost. | `AtMostOnce` | 421 |
| `TextMsgBrokenResponse.cfg` | ACK a reordered, incomplete message. | `ResponseAfterWhole` | 61 |
| `TextMsgBrokenAck.cfg` | Let another peer and sequence's ACK finish this send. | `CreditMatchesMessage` | 11 |
| `TextMsgBrokenRetry.cfg` | Start a third attempt with a limit of two. | `RetryLimit` | 254 |
| `TextMsgBrokenTimeout.cfg` | Stay waiting after the response timer expires. | `TimeoutResolved` | 41 |
| `TextMsgBrokenOpen.cfg` | Resolve an open message by its old newest-first index after an arrival. | `OpenIdentity` | 13 |
| `TextMsgBrokenAction.cfg` | Reply to or delete the message now at that index. | `ActionTargetsOpen` | 27 |

### Firmware finding

The control failure reproduces at the C UI/service boundary. A temporary `uiFlowTest` probe opened message
`9991234 / Opened`, injected `9995678 / Newer`, then used the open screen's actions. Reply sent `OK` to `9995678`,
not `9991234`. Delete removed `Newer` and left `Opened`. The same result occurred on the DM-1701, GD-77,
MD-9600-with-mic and 240×320 simulator profiles. The probe was removed; there is no core or host-test change in
this lane.

The cause is the index handoff. `msgs_select` puts the newest-first inbox index in the message frame. `message_index`
later passes that index to `ui_svc_msg_reply` and `ui_svc_msg_delete`. `inboxStore` makes every new arrival index 0,
so the frame's old index names a different message. This violates the Reply/Delete-on-the-open-message contract in
task flows §7. It is a UI defect, not an ETSI conformance fault; the ETSI clauses do not define inbox interaction.

The model is bounded to one two-block payload, two attempts, one foreign ACK and a three-message inbox. It abstracts
the already checked FEC and CRC values into pass/fail outcomes. It does not prove byte packing, long-message block
counts, RF timing, queue capacity, IP header compression or interoperability.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir build/formal/tlc-TextMsgRadioControl -config TextMsgRadioControl.cfg TextMsg
## Channel, zone and VFO state

[ChannelState.tla](tla/ChannelState.tla) models the state a user changes on two saved channels and the DMR/FM VFO:
channel and zone selection, VFO entry and exit, mode, color code, timeslot, a typed target, a contact with a timeslot
override, and digital monitor. Each action can occur while idle, receiving or transmitting. A contact's slot overrides
the saved channel, an explicit slot overrides the contact, and the VFO ignores a contact's slot override. Channel,
zone, mode and VFO retunes end a reception; target-only and monitor changes update its filters in place. User TX
freezes its RF parameters and voice LC destination until the over ends.

The source behavior is [dmr-voice.md §§1, 2, 2.1 and 2.2](../docs/spec/dmr-voice.md),
[Channels, Zones and the VFO](../docs/user/07-channels-zones-vfo.md), `radio_sm.c` (`load_channel`, `enter_vfo`,
`leave_vfo`, `dmr_load_channel`, `dmr_configure`, `dmr_set_manual`, `dmr_set_timeslot`, `dmr_cc_request`,
`mode_request`, `monitor_request`) and `dmr_call_configure`. TS 102 361-1 §§5.1.4, 7.1.1 and 9.3.1 supply the
logical-channel, voice-header and color-code fields. TS 102 361-2 §§5.2.1.1 and 7.1.1 define the group/unit voice
LC destination carried for an over. ETSI does not define this radio's channel/VFO UI lifetime rules; those invariants
cite the RadioFoundry spec sections in the model.

| Config | Invariant and TLC result |
|---|---|
| `ChannelStateFixed.cfg` | All six hold, 25,596 distinct states. Target/contact changes use the same TX guard as the other state changes. |
| `ChannelStateControl.cfg` | Current firmware violates `TxDestinationFrozen` after 56 distinct states: start TX to 101, then type 901; configured target becomes 901 while the on-air over remains 101. |
| `ChannelStateTxTarget.cfg` | `TxDestinationFrozen` mutant fails, 56 distinct states. |
| `ChannelStateCarry.cfg` | `NoCarry` fails, 47 distinct states: a manual target or monitor follows a channel/VFO switch. |
| `ChannelStateStale.cfg` | `SelectedState` fails, 2 distinct states: a switch leaves the old applied state. |
| `ChannelStateContactSlot.cfg` | `SelectedState` fails, 8 distinct states: a contact's slot override is ignored. |
| `ChannelStateMonitor.cfg` | `RxFilters` fails, 9 distinct states: monitor state does not reach the DMR filters. |
| `ChannelStateTxRetune.cfg` | `TxRfFrozen` fails, 56 distinct states: a CC/TS/mode or source retune is admitted during TX. |
| `ChannelStateRxRetune.cfg` | `RxRetuneEnds` fails, 56 distinct states: a reception survives a CC/TS/mode or source retune. |
| `ChannelStateModem.cfg` | Known-answer `ModemRouting` failure after 28 distinct states: monitor leaves the modem locked to the selected CC/TS. |

The control failure is a firmware bug. `RREQ_DMR_TARGET` and `RREQ_DMR_CONTACT` reach `dmr_set_manual` without the
`busy` guard used by channel, VFO, mode, CC and TS requests. `dmr_call` packs the voice LC once in `tx_start_voice`,
so an in-progress over cannot change destination. A temporary `radioCoreTest` probe started a call to 201, requested
target 3100 during TX, and observed `air=201 configured=3100 call=201 phase=4`; the host test passed 7,196 checks.
The probe was removed and no firmware change is included.

The model covers conventional FM/DMR selection state and a single user TX/RX. It does not cover one-shot/reply
targets, scan/dual watch, automatic data TX and its pending-timeslot rule, trunking, SFR, privacy, persistence,
malformed codeplugs, modem timing, or RF interoperability.

The model also follows `dmr_begin`, `dmr_reconfigure`, and `dmr_end` into `dmr_call_start`, `dmr_call_stop`,
`modem_config`, `modem_apply`, `modem_cc_filter`, and `lock_slot`. A normal repeater channel applies its selected
color code and slot; digital monitor applies any color code and both slots; leaving DMR stops the call engine.
`ModemRouting` holds in the control and fixed configs. This is configuration-state proof, not chip or RF evidence.

```sh
cd formal/tla
java -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -config ChannelStateControl.cfg ChannelState
```

## Channel access

[ChanAccess.tla](tla/ChanAccess.tla) models a conventional mobile station on one selected slot. In
[dmr_call.c](../core/dmr/call/dmr_call.c), it follows `rx_burst`/`cc_other`, `voice_channel_busy` and
`tx_access`, `tx_start_voice`/`rx_end`, shared voice/data admission, and
`tx_poll`/`tx_fill`/`tx_tail_hold`/`tx_finished`. In
[dmrDataService.c](../core/dmr/dmrDataService.c), it follows `canTransmit`, `dmrDataServiceIsBusy`,
`queueTx`, `ipTick`, and the listen-before-talk check in `dmrDataServiceTick`. The 180 ms voice
access wait is a positive `access_wait_ms` test setting, not an ETSI timer value.

TS 102 361-1 §§5.2.1.6 and 5.2.2.2.5–6 (Figures 5.34–35) distinguish own-color-code, all-activity,
and impolite access and specify denial or queueing. Configured impolite voice is legal and is not a
timeout exception. The model tests other traffic, not the same-call participation exception. Selecting
`IMPOLITE` at the modem after software has qualified a channel is not by itself a policy violation.
TS 102 361-3 §§5.3.0, 5.3.2 (Figure 5.4), and 5.4.0 require polite source IP access, a data qualification
limit, and impolite repeater-mode link responses. TS 102 361-2 §6.1 starts `T_TO` at PTT, permits
voice to finish the current superframe and one additional burst, and requires a release and fresh press
after voice timeout. It requires data to stop immediately at expiry. Annex A permits a zero (disabled) timer.

| Config | TLC result |
|---|---|
| `ChanAccess.cfg` | `PoliteVoice` fails. Same-CC packet on our repeater slot, no open voice call, PTT goes from access to TX. |
| `ChanAccessDataTot.cfg` | `DataAtTot` fails after four distinct states. A 64-burst autonomous list remains in TX at the configured data timeout. |
| `ChanAccessDataTotFixed.cfg` | Pass, 4 distinct states. Expiry aborts the list immediately. |
| `ChanAccessIp.cfg` | `IpAtLimit` fails. The request becomes a pending list at 8 s and is still pending at 11 s. |
| `ChanAccessTotTail.cfg` | `VoiceAtTot` fails. Release one slot opportunity before timeout, tail holds, voice takes the last permissible (terminator) opportunity. |
| `ChanAccessTotPermit.cfg` | `VoiceAtTot` fails. A 360 ms permit hold shifts the timeout, so voice takes the last permissible opportunity. |
| `ChanAccessReply.cfg` | `RepeaterReplyImpolite` fails. A solicited link ACK is still pending after the service poll because the last data activity has not aged out. |
| `ChanAccessCcFixed.cfg` | Pass, 1,410 distinct states. Include qualified same-CC data in voice admission. |
| `ChanAccessIpFixed.cfg` | Pass, 22 distinct states. Keep one IP deadline across both queues. |
| `ChanAccessTotTailFixed.cfg` | Pass, 252 distinct states. Enforce the timeout even once release has requested a normal stop. |
| `ChanAccessTotPermitFixed.cfg` | Pass, 253 distinct states. Count from PTT. Both timeout variants model an immediate abort at expiry. |
| `ChanAccessReplyFixed.cfg` | Pass, 3 distinct states. Skip RF qualification for solicited repeater link ACKs, while still requiring permission and a free local TX slot. |
| `ChanAccessControl.cfg` | Pass, 2,715 distinct states. Stock, no losses. Known voice activity of either CC and an idle channel, all three voice policies, bounded access with a busy result, and local voice/data exclusion. |
| `ChanAccessTotControl.cfg` | Pass, 259 distinct states. Stock, no losses. Immediate key-up with PTT held through timeout and denial until release and a fresh press. |
| `ChanAccessBreak.cfg` | Known-answer failure. Bypass voice listen-before-talk while polite to all. `PoliteVoice` fails on a different-CC call. |

The temporary `dmrCallTest` probe put a valid eight-burst packet header (CC 1, TS 1) on the simulated
repeater's busy slot. The data gate said busy, but polite-to-own-CC PTT started voice and sent a header.
With a 15 s timeout, the held-PTT control sent its terminator at 15,320 ms from PTT, the last permitted
opportunity in that replay.

The committed four-case test on `fix/dmr-tot-overrun` covers release tail, talk-permit delay, busy source tail, and
queued-ahead voice. Applying only its test diff to `origin/main` sends 6, 6, 18, and 6 extra voice bursts. At
`ab08369bc`, all four send no extra voice burst, terminate at the modeled boundary, and report timeout.

The temporary `dmrDataServiceTest` probes used the real service with a simulated transmit host. An older
pending list blocked an unconfirmed IP request from becoming a list until 8,020 ms. The new request was
still pending at 10 s and was handed off successfully at 12 s when the channel cleared. A real confirmed
RX packet queued a valid link ACK on a repeater channel. The ACK was still pending at the first (10 ms)
poll and handed off only after the simulated 180 ms activity hold cleared. That establishes the RF check
at the service boundary, not a missed response window on a particular repeater.

The committed `dmrCallTest` RED test starts a 64-burst list with a 1 s channel timeout. On `origin/main` the list
remains active and the modem is not aborted after 1.1 s:

```
FAIL dmrCallTest.c:1414: !dmr_call_data_busy()
FAIL dmrCallTest.c:1415: sim.tx_aborts == 1
# dmrCallTest: 8138 checks, 2 failures
```

Commit `580efb3fb` bounds the existing length-based list watchdog by the configured channel timeout. The same test
then passes with 8,138 checks, and `make -C tests/host -j8` passes on the local fix branch.

The model starts from qualified DMR activity, can lose one later burst of the same over, and does not
model RSSI, modem RF admission, repeater activation, or delayed observations. Successful data TX is a
progressing autonomous list of up to 64 bursts (3.84 s). `DataAtTot` separately checks immediate cutoff
at a shorter configured timeout. The model does not cover data stalls or a PTT-triggered data transmission.
The model switches are not firmware fixes. No hardware or interoperability tests were run.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir build/formal/tlc-ChanAccessControl -config ChanAccessControl.cfg ChanAccess
```

## Call transmit

[CallTx.tla](tla/CallTx.tla) models the conventional MS transmit path in
[dmr_call.c](../core/dmr/call/dmr_call.c). It follows `tx_start_voice` and its modem `tx_begin`,
`tx_fill`, `tx_put`, `tx_superframe_lc`, `tx_ptt_released`, `tx_tail_hold`, `tx_poll`, `tx_terminate`,
`tx_deny`, and `tx_finished`. The core normally queues up to four bursts ahead. The modem drains the FIFO
at one burst per 60 ms on the selected slot. [TxEmbLc.tla](tla/TxEmbLc.tla) covers the separate embedded LC handoff.

TS 102 361-1 §§5.1.2.1–5.1.2.3 and 7.1.3.0 specify the header, A–F voice sequence (voice sync only on A),
B–E embedded fragments, and data sync after F. TS 102 361-2 §§5.2.1.1, 5.2.1.3.3.6 and 5.2.2.1 specify the
group and individual voice LC and termination. The firmware sends three headers and one terminator when the
modem can drain. A voice-channel-user LC must match the call's header, including after a quick rekey. Alias
and GPS are separate PDUs in B–E, not call addressing, and occupy at most one in two superframes (§§5.4.1–5.4.3).
The source may hold dekey for up to three superframes. For TOT, §6.1 permits an immediate stop or a stop by
the end of the current on-air superframe plus one burst; the firmware chooses to send a terminator.

TS 102 361-1 §7.1.3.2 and Annex D.1 require an inbound MS voice superframe's burst F to carry the all-zero
Null embedded message. Privacy information permitted by §7.1.3.0 may replace it. The model distinguishes clear,
basic-privacy and AES overs, and records whether `tx_start_voice` gives the modem chip filler, Null, or a privacy
field before the modeled voice transmission.

| Config | TLC result |
|---|---|
| `CallTx.cfg` | `TermAfterF` fails. A repeater drop queues a terminator behind the partial superframe already in the FIFO. |
| `CallTxBurstF.cfg` | `InboundBurstFNull` fails at state 23. A clear MS over gives the modem chip filler instead of Null. |
| `CallTxBurstFFixed.cfg` | Pass, 250 distinct states. Clear and basic-privacy overs use Null; AES uses its privacy field. |
| `CallTxTotTail.cfg` | `TailBound` fails. After PTT release, expiry leaves `tot_hit` clear and a busy source starts another superframe. |
| `CallTxTotAhead.cfg` | `TotAirBound` fails. With PTT held, the next A is already queued when TOT expires, so a new A–F goes out. |
| `CallTxRotation.cfg` | `InbandRate` fails. `tx_sf` saturates at 255 and successive superframes carry the same inband PDU. |
| `CallTxDropFixed.cfg` | Pass, 160 distinct states. Finish through F before terminating on repeater drop. |
| `CallTxTotTailFixed.cfg` | Pass, 49 distinct states. Latch TOT even when PTT release already requested a stop. |
| `CallTxTotAheadFixed.cfg` | Pass, 1,011 distinct states. Keep queued voice only through the current on-air F at expiry. |
| `CallTxRotationFixed.cfg` | Pass, 3,108 distinct states. Wrap the counter at twice the inband rotation length. |
| `CallTxControl.cfg` | Pass, 5,581 distinct states. No losses, with dekey, tails, a starved source, and quick rekey. |
| `CallTxTot.cfg` | Pass, 48 distinct states. Held PTT, expiry after B with no next A in the FIFO. |
| `CallTxStall.cfg` | Pass, 116 distinct states. A hard modem stall aborts without a terminator. |
| `CallTxStaleLc.cfg` | Known answer. Skip the embedded LC reset on rekey. `SameCallLc` fails on the new over's B. |

The committed test on `fix/dmr-drop-terminator` primes the source FIFO and drops the repeater just after A while
local slot timing continues. Applying only its test diff to `origin/main` puts the terminator after eight voice
bursts. At `ae0f23396`, the call drains through F and puts the terminator after 12 voice bursts. The four-case
`fix/dmr-tot-overrun` test above covers the former temporary TOT probes.

Temporary probes still cover the other cases. With a two-PDU alias, GPS enabled, and a 180 s TOT, the decoded
embedded FLCOs at superframes 255–258 were `00 05 05 05` instead of returning to voice at 257. On quick rekey to a
private target, its headers, B–E and terminator agreed.

The fixed variants themselves change only the model; the local branches named above make the corresponding C
changes and pass the host suite. A hard mid-over stall is the documented watchdog abort, not a graceful end. The C
probe recorded one abort and zero terminators. Burst-F values are categories, not bit-level privacy encoding or
chip-register behavior. This model does not cover access or wake-up, PI headers, RC signaling, or RF behavior.

### Transmit late-entry LC

`CallTxLateEntryControl.cfg` follows the stock `dmr_call` transmit sequence through the GPS LC and the following
voice-LC superframe. The three voice headers and the terminator carry the call's group or individual
voice-channel-user LC. Each superframe uses
LCSS single with no LC in A, first/continuation/continuation/last for one complete LC in B-E, and single with no LC
in F (TS 102 361-1 §7.1.3). The embedded sequence is voice LC, alias header, voice LC, alias block 1, voice LC,
GPS, voice LC. Thus the alias/GPS rotation returns to the voice LC after every inband PDU and a receiver joining
late gets the call addressing in the next superframe (TS 102 361-2 §§5.2 and 5.4).

| Invariant | Check |
|---|---|
| `VoiceHeaderLc` | Every voice header carries the call's voice-channel-user LC. |
| `EmbeddedLcLayout` | A-F use the required LCSS sequence, one unchanged LC spans B-E, and A/F carry no LC. |
| `LateEntryVoiceReturn` | Every even-numbered superframe returns to the voice LC. |
| `LateEntryInbandRotation` | Odd-numbered superframes rotate through alias header, alias block 1, and GPS. |
| `TerminatorVoiceLc` | The terminator carries the same voice-channel-user LC. |

| Config | TLC result |
|---|---|
| `CallTxLateEntryControl.cfg` | Pass, 108 distinct states. All five invariants hold through the GPS LC and following voice LC. |
| `CallTxLateEntryBrokenHeader.cfg` | `VoiceHeaderLc` fails at state 7: the first header carries an alias LC. |
| `CallTxLateEntryBrokenLcss.cfg` | `EmbeddedLcLayout` fails at state 21: the first E says continuation instead of last. |
| `CallTxLateEntryBrokenReturn.cfg` | `LateEntryVoiceReturn` fails at state 39: superframe 2 B repeats alias block 1 instead of the voice LC. |
| `CallTxLateEntryBrokenRotation.cfg` | `LateEntryInbandRotation` fails at state 75: superframe 5 B carries alias block 1 where GPS is due. |
| `CallTxLateEntryBrokenTerm.cfg` | `TerminatorVoiceLc` fails at state 107: the terminator carries a GPS LC. |

The five failing configs are check-of-the-check model faults. The stock C path matches the passing model; this
exercise found no new firmware defect. `TxEmbLc.tla` remains the proof of the modem copy/arm handoff. This model
does not cover PI or RC signaling, modem internals, RF timing, or interoperability.

## Reverse-channel transmitter interrupt

[RcCease.tla](tla/RcCease.tla) follows `rc_heard`, `tx_fill`, `tx_terminate`, and `tx_finished` in
[dmr_call.c](../core/dmr/call/dmr_call.c). It orders a valid cease against the queued A-F voice bursts, the
terminator, held PTT, and a second call. The model checks that an accepted cease finishes at F, sends exactly one
matching terminator, cannot resume the same over while PTT remains held, and cannot carry its confirmation or stop
state into the next call.

TS 102 361-2 V2.5.1 §6.3.4 says a Cease Transmission Command shall be obeyed regardless of configuration. Section
6.3.5 requires the interrupting MS to send a standalone RC burst at least once, then wait for a Voice Terminator with
LC before retrying. Sections 5.2.1.1, 5.2.2.1, and 5.2.1.3.3.6 require EOT after the whole last superframe through F,
followed by its voice-channel-user Terminator with LC. TS 102 361-1 V2.7.1 §§5.1.2.3 and 6.4 define that terminating
burst and the RC field/burst. The model treats either a command or an interruptible request as a cease already chosen
for honoring; it does not model requester policy.

An RC arrives in one of two forms. A dedicated RC burst is checked by its Single Burst BPTC, CRC-7 and color code. One
embedded in voice burst F is checked by its 7-bit CRC alone, and an ordinary burst F's null fragment passes that CRC
once in 128. The model has three inputs: a dedicated cease (at most once per call, §6.3.5), an embedded cease the site
repeats (up to twice), and one burst F noise hit. `HonorsCease` requires a stop after one dedicated cease or two
embedded ones. `NoFalseStop` forbids a stop caused by noise alone.

| Config | Policy | TLC result |
|---|---|---|
| `RcCeaseControl.cfg` | C before #1559: any cease needs a second | Fails `HonorsCease`: one dedicated cease is ignored (7 states). |
| `RcCeaseFirst.cfg` | Obey any cease at once | Fails `NoFalseStop`: burst F noise stops the over (17 states). |
| `RcCeaseFixed.cfg` | #1559: dedicated at once, embedded on its second copy | Pass: 2,064 generated, 888 distinct states. All six invariants and eventual stop hold for two calls. |

A host regression probe (commit `0cf25c86a`) sent one CRC-valid `DMR_RC_CEASE`: the call stayed in the voice phase
and `rc_ceased` stayed zero. [RadioFoundry#1559](https://github.com/RadioFoundry/RadioFoundry/pull/1559) applies the
fixed policy: `rc_heard` reads `DMR_RC_EMBEDDED` and keeps `DMR_CALL_RC_CONFIRM_MS` for the embedded form only.
`test_tx_rc_cease` and `test_tx_rc_cease_embedded` check both cases.

```sh
cd formal/tla
for c in RcCeaseControl RcCeaseFirst RcCeaseFixed; do
  java -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
    -metadir ../../build/formal/tlc-$c -config $c.cfg RcCease
done
```

The bounded model uses one superframe per call and a two-burst FIFO lead. It proves the ordering and the acceptance
rule, not modem RC detection, RF timing, or interoperability.

## Supplementary services

[SuppSvc.tla](tla/SuppSvc.tla) follows `signalStart`, `signalTransmit`, `signalTick`, `signalTxDone`, `signalFinish`,
`signalRunning`, `handleRadioCheck`, `handleCSBK`, and the reply staging in `dmrDataServiceTick`. It uses logical
source and destination IDs from `dmrDataRadioCheckKind` and `dmrDataBuildCSBKAnswer`. The emergency paths are
`emergencyTick`, `emergencyTxDone`, `emergencyFinish`, and `dmrDataServiceEmergencyAlarmCancel`, plus
`start`, `dmr_emergency_tick`, `begin_call`, `dmr_emergency_heard`, `set_state`, and `stop`.

TS 102 361-1 V2.7.1 §§7.2.0–7.2.1 and 9.3.32 define CSBK framing and opcode interpretation within a feature set.
TS 102 361-2 V2.5.1 §§7.1.2 and 7.2 define other CSBK PDUs and information elements, including the emergency voice
option (§7.2.1, table 7.11). The supplied editions do not define these conventional call-alert, radio-check, or alarm
exchanges. TS 102 361-3 §5.4 is confirmed packet data, not a retry standard for these CSBKs. The behavioral checks
come from [dmr-data.md §4](../docs/spec/dmr-data.md#4-csbk-signaling) and
[dmr-emergency.md §§2–4](../docs/spec/dmr-emergency.md#2-the-emergency-alarm-csbk).

| Config | TLC result |
|---|---|
| `SuppSvc.cfg` | `AckAnswersRequest` fails. A answers two tries of alert 1. One ACK closes alert 1 and the other closes alert 2, which never reached A. |
| `SuppSvcStall.cfg` | `NoQueuedHang` fails. Switch to RX-only after the first unanswered try. The retry is still queued 10.5 s after its answer deadline. |
| `SuppSvcEcho.cfg` | `AckAnswersRequest` fails. A makes an independent request. The radio hears its own returned reply and credits it to its request to A. |
| `SuppSvcReply.cfg` | `EveryReply` fails. Requests 2–4 are addressed to us. With the first reply staged for TX and the second pending, the third is dropped. |
| `SuppSvcEmergency.cfg` | `EmergencyReports` fails. Alarm attempt 1 fails, attempts 2–3 succeed, and the service posts `EMERGENCY_SENT`. |
| `SuppSvcHeard.cfg` | `OneEmergencyAlert` fails. A's alarm, B's played emergency call, then A's repeat within 30 s yield three alerts instead of two. |
| `SuppSvcHoldoff.cfg` | Pass, 21,697 distinct states. Hold off starting a new request until the assumed response lifetime has elapsed. |
| `SuppSvcStallFixed.cfg` | Pass, 26,953 distinct states. Fail a retry still queued on RX-only after the modeled deadline. |
| `SuppSvcEchoFixed.cfg` | Pass, 61,945 distinct states. Require the canonical answer direction. Existing peers that reply with the swapped IDs would no longer be accepted. |
| `SuppSvcReplyFixed.cfg` | Pass, 11 distinct states. Keep two pending replies in addition to the one staged for TX. |
| `SuppSvcEmergencyFixed.cfg` | Pass, 307 distinct states. Keep any failed attempt in the final result. |
| `SuppSvcHeardFixed.cfg` | Pass, 17 distinct states. Use the last activity for each of the modeled sources. |
| `SuppSvcControl.cfg` | Pass, 7,073 distinct states. Timely replies, no losses, unmodified logic. |
| `SuppSvcBreak.cfg` | Known-answer failure. Drop the response destination check and A's ACK to B satisfies our request to A. |

The temporary `dmrDataServiceTest` probes reproduced all six cases at the C service boundary. The stale ACK posted
two successful alerts from the two answers to the first alert. The RX-only retry was still queued with no failure
event at 12 s and blocked a new request. Returned copies of the radio's real outgoing reply produced false success
for both an FID 0 radio check and a call alert without either peer reply. Three serialized, addressed requests
produced two replies after the channel cleared. A first alarm that timed out before TX plus two sent alarms produced
`EMERGENCY_SENT`, not `EMERGENCY_FAILED`. A's repeat after B's emergency voice raised a third alert and another tone.
Cancel followed by a late ordinary ACK left the emergency idle.

The request IDs are observers, not wire fields. The holdoff assumes a 4.5 s hotspot response lifetime, not an ETSI
bound or a measurement. Without a bound, two identical requests cannot be distinguished by an answer on the wire.
Reply coverage is for a bounded burst train on one slot with replies enabled and the channel clearing before the
reply timeout. It does not guarantee replies during indefinite contention. The emergency model permits an already
committed alarm to finish after cancel but queues no new alarm after it. It does not model Tier III, RF bit errors,
voice encoding, hot-mic/PTT takeover, or RF interoperability. The model switches do not change C.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir build/formal/tlc-CallTxControl -config CallTxControl.cfg CallTx

## Repeater wake-up

[Wake.tla](tla/Wake.tla) models BS-established timing from
[dmr_call.c](../core/dmr/call/dmr_call.c). It follows `tx_access`, `tx_wakeup`, `tx_poll`,
`tx_rewake`, `tx_finished`, and `dmr_call_data_tx`. The model includes queued modem completion
and the prompt poll requested by `dmr_call_set_wake`'s callback. A wake attempt can get on air
and go unreceived, end without a slot (immediate retry), or miss its completion event and take
the guard path. `wake_sent_ms` is represented by clearing the post-wake observation on each
attempt. A later BS idle can qualify the current attempt even if an earlier attempt activated
the BS. A 30 ms step represents one slot.

`rx_burst` and `repeater_up` use the 300 ms observation hold. Alternating CACH TC labels can
extend a previously observed BS during data TX without receive, but cannot acquire one from
nothing. AT reports inbound slot availability, not BS identity. Split-listening voice checks
for a loss of outbound at 240 ms while sending and 540 ms while waiting for its first slot.
The model checks fresh qualification, attempt limits, retry spacing, error on exhaustion,
ownership of wake state, and re-key during drain or after the observation expires. It assumes
the voice or data channel has cleared its separate access policy.

TS 102 361-1 §§5.2.2.2.1 and 5.2.2.2.3–5 require qualifying the BS and checking the wake
attempt limit. Annex F.1 caps `T_SyncWu` at 360 ms. Annex G.2.1 describes BS hibernation
and hangtime, and §9.3.8 defines AT. TS 102 361-2 §5.1.1.1 defines activation and the
BS response (idle on both slots). TS 102 361-3 §§5.3.0 and 5.4.0 apply activation to
unconfirmed and confirmed IP data when the BS is hibernating. The 240/540 ms drop rules
and one re-wake per key-up are firmware policy. TS 102 361-2 §6.1's transmit timeout is a
separate limit, covered by the channel access lane.

| Stock config | TLC counterexample | Variant and TLC result |
|---|---|---|
| `WakeTimer.cfg` | `SyncWindow`: wake sent, no BS burst decoded for 12 slots, still listening. | `WakeTimerFixed.cfg`: 360 ms window, pass (206,020 distinct states). |
| `WakeBudget.cfg` | `WakeBudget`: three wake/answer cycles each followed by a 300 ms receive gap during talk permit. The fourth wake is queued on one PTT. | `WakeBudgetFixed.cfg`: test the limit on every entry into wake, pass (3,232). |
| `WakeDrop.cfg` | `DropHandled`: after one successful re-wake, 240 ms of outbound silence leaves the restarted voice TX running. | `WakeDropFixed.cfg`: keep detecting misses after recovery. Drain and report failure after the second drop, pass (3,448). |
| `WakeMonitor.cfg` | `QualifiedStart`: monitor accepts CC 2 idle as BS evidence, then starts voice configured for CC 1. | `WakeMonitorFixed.cfg`: use own-CC evidence for wake and TX admission, independent of the RX filter, pass (1,157). |

`WakeControl.cfg` passes with no frame loss (7,756 distinct states). It includes sleeping
and already-seen BS starts, short PTT, rapid voice re-key, PTT behind data, and ordinary
hang expiry. `WakeBreak.cfg` bypasses the outbound check and violates `QualifiedStart`
on an unqualified start.

The committed `fix/dmr-wake-sync-window` test checks the first case below. Applying only its test diff to
`origin/main` fails because the second wake has not begun at 360 ms; `66644be62` passes it. Temporary
`dmrCallTest` probes used unmodified C with the host modem simulator for the other cases:

- On a silent channel, the first wake was still waiting at 360 ms. The retry was queued at
  600 ms after the first air completion. All three CSBKs went out and no payload did.
  The radio reported `NO_REPEATER`. Each unanswered attempt adds 240 ms to the ETSI window.
- With a long talk-permit hold, feed an idle after each wake and suppress the outbound
  for 300 ms three times. One held PTT sent four wake CSBKs on a budget of three, with
  no voice header or error yet. A user can get repeated permit/wake delays on a very marginal
  path. The default-budget trigger needs three such gaps timed inside consecutive holds.
- Drop the BS during split-listening TX, let one wake recover it, then drop it again with
  the modem still clocking slots. After 900 ms the radio still indicated TX with no error
  and had put 15 more voice bursts on air. If the BS is gone, peers hear no continuation.
  This needs two losses on one held PTT and a modem that retains TX timing.
- With digital monitor on, feed only CC 2 BS idles to a CC 1 channel. The stack reported
  the repeater up and skipped activation. The simulator accepted three voice headers or a
  data burst in separate runs. The intended repeater need not have been activated and cannot
  be assumed to have heard the call. This needs a decodable co-channel BS of another CC.

The variants themselves are model switches. `fix/dmr-wake-sync-window` is the corresponding local firmware patch.
The model covers split-listening voice and no-listen data, known CC on idle, and representative list/drain lengths.
It does not prove modem reacquisition timing, unknown-CC voice sync handling, or RF interoperability.

```sh
cd formal/tla
mkdir -p build/formal
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir build/formal/tlc-WakeControl -config WakeControl.cfg Wake

  -metadir build/formal/tlc-SuppSvcControl -config SuppSvcControl.cfg SuppSvc
```

## Tier III random access

`T3Access.tla` models one MS on one TSCC slot per 60 ms frame: `t3_ms.c` `start_access`, `permitted`, `ra_slot`,
`on_ack`, `finish`, `t3_ms_deregister` and the TRand_TC check in `t3_ms_slot`. Invariants quote TS 102 361-4
6.2.1.1.6 (backoff when inhibited), 6.2.1.1.7 (NRand_NR/NE, finish the Nwait+1 window after TRand_TC), 6.3.3.1 h
(hunt after a registration times out), 6.4.6 (de-registration: discard SYS_AREA on sending, only Reg_Accepted
answers it).

| Config | TLC result |
|---|---|
| `T3AccessBlocked.cfg` | `BlockedBackoff` fails after 3 distinct states. Barred by Mask, the MS keeps its slot and sends on the first permitted one. |
| `T3AccessDeadline.cfg` | `FinishWindow` fails after 170 distinct states. TRand_TC abandons the access inside the last try's answer window. |
| `T3AccessDereg.cfg` | `DeregClearsArea` fails after 7 distinct states. The registration area survives the de-registration request. |
| `T3AccessHunt.cfg` | `HuntOnNoAnswer` fails after 284 distinct states. After NRand_NR unanswered registrations the MS stays camped. |
| `T3AccessReply.cfg` | `RightResponse` fails after 8 distinct states. A late ACK to a cancelled status completes the de-registration. |
| `T3AccessRetry.cfg` | `RetryBackoff` fails. The retry lands one frame later than 1..Backoff after the window. |
| `T3AccessBlockedFixed.cfg` | Pass, 525 distinct states. Draw a backoff when inhibited. |
| `T3AccessDeadlineFixed.cfg` | Pass, 179 distinct states. Let the last window run out. |
| `T3AccessDeregFixed.cfg` | Pass, 16 distinct states. Clear the area when the request goes. |
| `T3AccessHuntFixed.cfg` | Pass, 530 distinct states. Hunt after an unanswered registration. |
| `T3AccessReplyFixed.cfg` | Pass, 16 distinct states. Credit only Reg_Accepted from REGI to a de-registration. |
| `T3AccessRetryFixed.cfg` | Pass, 25 distinct states. |
| `T3AccessControl.cfg` | Pass, 21 distinct states. Registration with authentication, C_MOVE, WACK then accept. |
| `T3AccessBreak.cfg` | Known answer. Send regardless of permission; `Eligible` fails. |

The committed `t3AccessTest` regressions were rerun against `origin/main` C. They failed separately: inhibited
access 4 times, the last answer window 5, de-registration area handling 3, registration hunting 2, and response
matching 1. At each fix branch tip, a forced rebuild of `run-t3access` passed: 10,326, 9,044, 8,729, 8,326, and
8,684 checks respectively. The existing test and fix share a commit on four branches; `fix/dmr-t3-reg-hunt` has
`9b70ff926` plus the TRand_TC follow-up `481ebbcf4`. The retry timing was not probed here: at most one frame.

## Tier III call grants and return

`T3Calls.tla` models one MS at complete-CSBK and timer boundaries. It follows `t3_ms.c` `t3_ms_wants_group`,
`is_allcall`, `is_broadcast`, `wants_grant`, `on_grant`, `follow`, `just_left`, `same_call`, `return_to_tscc`,
`ps_wake`, `ps_frame`, `ps_may_sleep`, `vote_end` and `t3_ms_end_call`. The scenarios cover a grant during the
MS's own access, private and emergency grants, broadcast/all-call receive-only behavior, late entry and the call just
left, a repeated or replacement grant on a payload channel, P_MAINT followed by P_CLEAR, remote disconnect,
payload timeout, a negotiated power-save wake frame and Vote Now sampling.

The properties use TS 102 361-4 6.6.1.5.1 and 6.6.2.2.1-.2 (the grant progresses the particular requested
service), 6.6.2.2.7 (applicable private and talkgroup grants), 6.6.2.3.2.4-.9 and D.1.1 (replacement grants,
disconnect, P_CLEAR, timers and return), 6.6.2.4.1 (late entry), 6.4.7.1-.2.1 (power-save wake frames) and 6.7.1.3
(no call set-up during VOTE_BLK). Clause 4.6.2.3 makes acceptance of the three All_MS identities manufacturer
specific; this model enables it. `Fix` only adds destination and service matching for a source-own grant while an
access is outstanding.

| Config | TLC result |
|---|---|
| `T3CallsControl.cfg` | `AccessGrantMatches` fails in two states. A group A request accepts a source-own group B grant, follows B and records the request as granted. |
| `T3CallsFixed.cfg` | Pass, 40 distinct states. Require a source-own grant during access to match the requested destination and service. |
| `T3CallsBreak.cfg` | Known answer. Treat another unit's private grant as applicable; `PrivateParties` fails in two states. |

A temporary `t3AccessTest.c` probe built and ran against unmodified C; it was removed after the run. Its finding
output was:

```text
PROBE wrong-own-grant: state=follow requested=5278505 followed=5310449 result=granted
```

The same scratch run checked the apparent queued-maintenance hazard. After one of four P_MAINT bursts, P_CLEAR
retuned to the TSCC, `tune` cleared the remaining queue, and no later payload burst was emitted, so it is not a
finding. The power-save model assumes a synchronized Common Slot Counter and the TSCC's required queuing to the
MS wake frame. The voting model assumes the TSCC obeys its VOTE_BLK quiet period. The model does not cover bit
errors, authentication, channel-plan lookup failures, modem retune time, call audio or RF interoperability. Its switches
do not patch firmware.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-T3CallsControl -config T3CallsControl.cfg T3Calls
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-T3CallsFixed -config T3CallsFixed.cfg T3Calls
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-T3CallsBreak -config T3CallsBreak.cfg T3Calls
```

## Tier III supplementary services

The supplementary scenarios extend `T3Calls.tla` with the implemented stun/revive/kill, DGNA, Ambient Listening,
status/poll and diversion paths in `t3_ms.c`; `T3Access.tla` now follows `udt_rx` when a second UDT header replaces
an incomplete first transfer. The control abstraction includes the queued answer and user-access scheduler ordering.

The properties use TS 102 361-4 6.4.9.0-.2.2 (stun/revive eligibility, responses and optional TSCC authentication),
6.4.10.0-.2 (authenticated permanent kill), 6.5.1.1-.3 (one header and its consecutive UDT blocks), 6.6.2.6.2-.5
(ALS invitation, matching grant and lifetime), 6.6.4 (UDT short data), 6.6.6.1-.2 (individual and talkgroup status,
including polling), 6.6.7 (diversion) and 6.6.8.1-.3.6 (atomic DGNA replacement and acknowledgement). Clause
6.6.2.6.3 explicitly does not prescribe whether the called MS indicates ALS to its user, so the model imposes no
display or alert rule.

| Config | TLC result |
|---|---|
| `T3CallsSuplControl.cfg` | `StunBlocksUserTx` fails. A status access already waiting when the stun arrives transmits after the stun acknowledgement. |
| `T3CallsSuplFixed.cfg` | Pass, 37 distinct states. Block the pending user access while stunned. |
| `T3CallsSuplBreak.cfg` | Known answer. Applying a stun after a bad TSCC challenge response violates `AuthenticatedChanges` in three states. |
| `T3AccessUdtControl.cfg` | Pass, 6 distinct states. A new header drops the incomplete prior owner before its blocks are accepted. |
| `T3AccessUdtFixed.cfg` | Pass, 6 distinct states. The strict owner-reset rule is already the C behavior on this trace. |
| `T3AccessUdtBreak.cfg` | Known answer. Retaining the first transfer's block across a second header violates `UdtAssemblyCoherent` in five states. |

### Finding: a pending user access continues after stun

The control trace starts an individual status request, receives an applicable unauthenticated stun from STUNI, sends
the required `C_ACKU(Message_Accepted)`, then sends the pending status `C_RAND` while `stunned` remains true.
Section 6.4.9.0 says a stunned MS may not request or receive user-initiated services. The engine rejects new requests
in `may_ask`, but `t3_ms_slot` continues an access already in `ax` because its scheduler does not test `stunned`.

`formal/probes/t3_stun_pending_access.c` runs the same ordering against the unmodified C. Its expected failing output is:

```text
PROBE stun-pending-access: stunned=1 stun_ack=1 user_status_after_stun=1
FAIL: stunned MS transmitted a pending user service request
```

The fixed switch is a model rule, not a firmware patch. The other control scenarios preserve the required ACK/NACK,
authenticate protected commands when K is configured, keep kill across a modeled reboot, replace DGNA only after a
complete valid transfer, bound ALS keying to the accepted caller and timer, and correlate diversion completion. The
checks end at complete PDU/UDT and scheduler events; they do not prove RF timing, UI indication, settings-flash
failure behavior or interoperability.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-T3CallsSuplControl -config T3CallsSuplControl.cfg T3Calls
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-T3CallsSuplFixed -config T3CallsSuplFixed.cfg T3Calls
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-T3AccessUdtControl -config T3AccessUdtControl.cfg T3Access
```

## Radio DMR glue

`RadioGlue.tla` extends the existing call, channel-access, packet-data and Tier III models across their
`radio_sm.c` boundary. The engines supply abstract tune, send, grant and timer actions. The glue model applies those
actions to the selected logical channel, call-stack data source and radio keying state. It follows the named high-value
glue paths for Tier III retune/follow/access and fallback, conventional and Tier III data admission, emergency,
stun/kill, ALS, polls and their protocol timers. The complete function list is under `RADIO-GLUE` in
`COVERAGE.md`.

The invariants require a committed burst list to stay on its assigned channel until completion, voice to key only
after an applicable payload grant, conventional data to wait for channel clearance, Tier III data and UDT to use the
matching granted bearer, kill to stop DMR, ALS to remain bound to its caller and timer, and an emergency cancel to
address the alarm accepted on the current system. The color-code selection also checks the implemented channel,
confirmed-TSCC, system precedence. Fallback timing is RadioFoundry policy, so that property checks the configured
timer gate rather than claiming an ETSI interval.

| Config | TLC result |
|---|---|
| `RadioGlueControl.cfg` | `StunBlocksPending` fails in three states. The current engine/glue composition transmits a user status request that was pending when stun arrived. |
| `RadioGlueFixed.cfg` | Pass, 65 distinct states. Cancel the pending user service when stun takes effect; all 15 glue scenarios hold. |
| `RadioGlueKnownAnswer.cfg` | Known answer. Retune before a committed list completes; `SendChannelStable` fails in three states. |

The control failure is the existing Tier III stun finding, now carried through the radio boundary. TS 102 361-4
6.4.9.0 says that after stun the MS “may not request nor receive any user initiated services” on that network.
`formal/probes/t3_stun_pending_access.c` still fails against the current C:

```text
PROBE stun-pending-access: stunned=1 stun_ack=1 user_status_after_stun=1
FAIL: stunned MS transmitted a pending user service request
```

No new deviation was found. UI state, settings serialization, target-selection policy, application payload handling,
SFR role lifecycle and AMBE tone content do not choose an ETSI air bit or state transition here and remain explicitly
low value or out of scope in `COVERAGE.md`. The model assumes the normalized engine actions proved by the neighboring
models; it does not re-prove PDU bits, modem retune latency, RF timing or interoperability.
## Tier III remaining core paths

`DmrFec/T3Rest.lean` restates the fixed channel plan in Annex C.1.1, the table 6.5 system-code partition,
SYS_AREA and Response_Check extraction, the 6.2.1.1.1 low-bit Mask rule, tables 6.2 and 6.3, TSCC authorization
from 6.3.2.2, and the 6.4.8 RC4 authentication response. It proves all 65,536 system codes split and join exactly
and checks the complete wait/backoff input domains. `run_fec.sh` compares 1,181 new rows against `t3_plan.c` and
`t3_sys.c`: fixed-plan edges, 1,144 system-code/area cases, authorization outcomes, Mask and timer edges, and three
authentication responses. All eight single-expression mutants are rejected.

`T3Remaining.tla` extends the existing Tier III state models at the remaining high-value seams. It follows learned,
table, fixed and per-slot channel lookup; hunt candidates and mass registration; authorization, Vote Now matching and
the implementation-selected signal-margin policy; packet-data grant/readiness/linger; UDT polling; and talkgroup-list
registration invalidation. Its service transitions name the C entry points that refine the already bit-exact Tier III
PDU layer, so construction wrappers are not modeled a second time.

| Config | TLC result |
|---|---|
| `T3RemainingControl.cfg` | Pass, 28 distinct states. Current C behavior across all nine scenarios. |
| `T3RemainingFixed.cfg` | Pass, 28 distinct states. No new deviation required a changed rule. |
| `T3RemainingKnownAnswer.cfg` | `VoteOnlyAfterMatch` fails in four states when a vote moves without hearing the announced site. |

The channel-plan proof starts at configured or received plan values; it does not prove codeplug frequency legality or
RF tuning. Clause 6.7.1.3 permits the MS to choose its comparison algorithm, so the vote proof checks the implemented
priority/margin rule and the required advertised-site match, not an ETSI signal threshold. The lifecycle model ends at
complete PDUs and payload-channel events. It does not prove modem retune time, application payload semantics, or RF
interoperability. No new C deviation was found.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-RadioGlueControl -config RadioGlueControl.cfg RadioGlue
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-RadioGlueFixed -config RadioGlueFixed.cfg RadioGlue
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-RadioGlueKnownAnswer -config RadioGlueKnownAnswer.cfg RadioGlue
  -metadir ../../build/formal/tlc-T3RemainingControl -config T3RemainingControl.cfg T3Remaining
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-T3RemainingFixed -config T3RemainingFixed.cfg T3Remaining
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-T3RemainingKnownAnswer -config T3RemainingKnownAnswer.cfg T3Remaining
```

## Hotspot network stream

[`HotspotNet.tla`](tla/HotspotNet.tla) follows `mmdvm_frame`, `dmr_data`, and the ACK/NAK dispatch, split
`ext_frame`, `net_burst`, `tx_net_frame`, `tx_sched`, `sched_find`, `sched_commit`, `sched_expire`,
`until_boundary`, `ts_of_counter`, `frame_emb`, and `tx_short_lc`, and the per-slot queues, silence,
and timeout terminators in `bsOutboundPush` and `bsOutboundNext`. For the single-frequency repeater (SFR),
it follows `alt_net_frame`, `sfrEngineNetBurst`, `sfrEngineOutboundSlot`, and `make_tx`. The SFR maps both
data commands to one outbound stream. In split mode the call state is independent per slot. CACH AT and Short
LC are deliberately shared and are not part of that isolation check.

The order and sync checks use ETSI TS 102 361-1 V2.7.1 §§5.1.1–5.1.2, 7.1.3.0, and 9.1.1 (table 9.2) and
TS 102 361-2 V2.5.1 §§5.2.1.1 and 5.2.2.1. One terminator means one end-of-transmission marker for this hotspot,
not the extra terminators permitted for BS reserved hangtime. For the embedded LC, either the host's complete
LC for that call or the voice header LC is valid. The existing mixed-fragment path is represented by the
`FixStitch` switch and is not a new finding. Header resets clear the split path's embedded assembly/cache and
both paths' terminator latch. The separate zero-control index check catches what the header does not reset.

All config names below have the `HotspotNet` prefix. The fixed configs check candidate rules in the model,
not patched firmware. Numbers are distinct states.

| C path | Stock config and first violation | Fixed config and result |
|---|---|---|
| Split buffer, SFR | `Order`, `SfrOrder`: `AirOrder`, A B D after C is lost | `OrderFixed` (160), `SfrOrderFixed` (80): drop an explicit repeat, fill missing positions before resuming or terminating |
| Split buffer, SFR | `Index`, `SfrIndex`: `FreshIndex`, old C supplies the index for the new call's first zero-control B | `IndexFixed` (44), `SfrIndexFixed` (22): reset on header and recognize first-fragment EMB as B at the boundary |
| Split buffer, SFR | `Handoff`, `SfrHandoff`: `HandoffClosed`, Bravo's header goes out before Alpha's terminator | `HandoffFixed` (90), `SfrHandoffFixed` (45): finish the old transmission before the new header |
| Split buffer, SFR | `StaleTerm`, `SfrStaleTerm`: `TermOwner`, Alpha's delayed terminator goes out between Bravo's B and C | `StaleTermFixed` (82), `SfrStaleTermFixed` (41): close on handoff and filter a late terminator for a different LC |
| Split buffer | `LateTerm`: `Termination`, timeout sends one terminator and a late host terminator sends another | `LateTermFixed` (70): finish at F and suppress the matching late terminator |
| Split buffer | `SplitTimeout`: `AirOrder`, timeout emits a local terminator partway through a silence superframe | `SplitTimeoutFixed` (68): finish at F before the local terminator |
| SFR | `SfrExpiry`: `Termination`, silence/outbound idle and unkey without a terminator | `SfrExpiryFixed` (34): send EOT on expiry at a superframe boundary |
| SFR | `SfrLc`: `WholeEmbedded`, Alpha's first A uses Bravo's LC already in `netLc` | `SfrLcFixed` (34): bind the LC with the queued voice stream |
| Split scheduled | `Sched`: `TimelyTerm`, same-counter retransmission deletes the pending terminator | `SchedFixed` (78): keep the pending terminator; exact-counter and slot-parity invariants also hold |
| Split buffer | `Full`: `TimelyTerm`, the full queue refuses Alpha's terminator but sets the repeat latch. A retry is ignored and Bravo's header takes the next available RF position. | `FullFixed` (118): record the terminator only after admission |

The temporary probes in `splitDuplexTest.c` and `hotspotSfrTest.c` exercised unmodified C through the host frame
entry points and the simulated air path. Both modes sent `ABBCDEFT`, `ABDEFT`, and `ABCDET` for a duplicate B,
missing C, and missing F. Both sent Bravo's zero-control B as D after Alpha's final C. On handoff the first
on-air terminator belonged to Bravo. An Alpha terminator delayed into Bravo's voice went out between B and C.
Split emitted a second, host-supplied terminator after its own timeout terminator. Without the late frame,
the timeout terminator followed silence burst C rather than F in the simulator. The full-buffer probe got
NAK 5, then two free entries and an ignored retry. Bravo's header went out without Alpha's terminator. For
scheduled TX, the first request got QUEUED, its resend got REPLACED, and a retry after commit got LATE.
A silence A went out at the requested terminator counter, with a local terminator 480 ms later.
SFR timed out and unkeyed after six voice bursts and no terminator. In the SFR overlap probe, Alpha's
header source ended in `11` but reassembling the four actual simulated B–E fields gave Bravo's whole LC,
source ending in `12`.

`Control` (96 states) and `SfrControl` (44) pass with no impairments. `NoStitch` (62) passes the impaired
embedded-LC check with the gap-reset switch on. The known-answer `CrossWire` breaks `SlotIsolation` on the
first TS2 voice frame by writing its network state into TS1. `StrictAck` fails on the first valid split
frame, and `StrictAckFixed` (96) passes if split success is ACKed. That is a policy difference, not a
firmware defect. MMDVM §§2.2, 2.8 and 6.2 specify silence or ACK on normal success, one ACK/NAK in SFR,
and a NAK on refusal. Scheduled TX instead has one vendor outcome per request (split-duplex §3.9).
The probe observed zero replies on a valid split header and one NAK 4 on a malformed one. SFR gave one
ACK and one NAK 4, respectively.

The scheduled extension uses ALIGN's even-counter TS1 / odd-counter TS2 convention from `ts_of_counter`. Only the
named slot advances at each 30 ms counter, and `ScheduledCounter` requires a queued burst to be committed at its
requested counter rather than shifted. `HotspotNetSched.cfg` retains the current-C terminator-replacement violation
in 51 states. `HotspotNetSchedFixed.cfg` holds through all 78 distinct states. `HotspotNetSchedKnown.cfg` deliberately
takes the next same-slot counter early and violates `ScheduledCounter` after 21 generated states.

The scripts exercise bounded, ordered modem handoffs under loss, duplication, and delay. Buffer mode uses one
60 ms opportunity per slot. Scheduled mode uses the 30 ms aligned counter and advances only its named TS1 or TS2;
both abstract the driver's lookahead and key-up. In the scheduled case the first modeled counter is already inside
the allowed window and one numbered opportunity at a time
is committed. The model does not cover arbitrary host reorderings, color codes, malformed RF, RF-priority
cut-in, actual driver FIFO timing, lease or duty limits, or interoperability. Ordinary simplex is not a
BS outbound and is not modeled.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir ../../build/formal/tlc-HotspotNetControl -config HotspotNetControl.cfg HotspotNet
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-HotspotNetSchedFixed -config HotspotNetSchedFixed.cfg HotspotNet
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-HotspotNetSchedKnown -config HotspotNetSchedKnown.cfg HotspotNet
```

## Split-duplex BS outbound

[`BsOutbound.tla`](tla/BsOutbound.tla) follows `bsOutboundPush`, `bsOutboundSetAt`,
`bsOutboundSetShortLc`, `bsOutboundNext`, and the split-hotspot scheduler, clock, role, `net_burst`, `tx_feed`, and
`tx_poll` handoff. A
modeled step is one 30 ms outbound opportunity. The model checks the continuous TS1/TS2 sequence and TC label from
TS 102 361-1 V2.7.1 §§5.1.1 and 9.3.9; the delayed, aligned inbound AT mapping from §§4.5, 6.3 and table 5.1;
and the four-CACH first/continuation/continuation/last Short LC sequence from §7.1.4. The activity value is a
snapshot supplied by the host, so a change after the first fragment is queued for the next complete Short LC rather
than spliced into the current one.

Idle opportunities contain the exact PR FILL from §7.3 and table D.2, with Data Type Idle. An open voice stream
continues with silence during a short host gap, closes with its header's LC after the loss timeout, and then returns to
Idle. A new network header clears the assembled embedded-LC cache, so a stale voice-A fragment cannot override that
header. These checks cover §5.1.2.3 and TS 102 361-2 V2.5.1 §§5.1.1.2, 5.1.1.3 and 5.2.1.1. The model also
checks activation and requested downlink stop across both the core and modem queues. The `align` case follows the
normalized decisions in `slot_clock`, `grid_phase`, `snap_start`/`snap_check`, `slew_start`/`slew_poll`,
`sched_first_us`, `role_begin`/`role_end`, and the alternate-role stop path. It requires a clock base before key-up,
maps even scheduled counters to TS1 and odd counters to TS2, unkeys at role end, and reacquires the base before a
later role keys. It does not model clock-register semantics or physical snap/slew latency.

| Config | TLC result |
|---|---|
| `BsOutboundAlignControl.cfg` | Pass, 9 distinct states. Both scheduled counters air on the selected slot after base acquisition and reacquisition. |
| `BsOutboundAlignKnown.cfg` | Known answer. Reversing scheduled-counter parity violates `AlignedSchedule` after 5 states. |
| `BsOutboundControl.cfg` | C behavior. `GracefulStopDropsNothing` fails after 7 states: the header, voice A, and terminator have left `bsOutbound`, but all three remain in the modem queue when unkey drops them. |
| `BsOutboundFixed.cfg` | Pass, 81 distinct states, depth 16. The abstract stop waits for the modem queue as well as `bsOutbound`; the epoch and split-clock alignment cases also hold. |
| `BsOutboundKnown.cfg` | Known answer. `TcLabelsFollowing` fails after 3 states when the first TS1 CACH is deliberately labeled TS2. |

The temporary host probe used the real split-hotspot entry points and simulated modem queue, then was removed. Just
before `DMR_START 00`, it reported `keyed=1 driver_q=2 air=0`; after the stop request it still reported
`keyed=1 driver_q=2 air=0`, and its final air record was `air=1 headers=1 terminators=0`. `tx_feed` had removed the
call tail from `bsOutbound`, so `bsOutboundBusy` became false. `tx_poll` then called `bs_key(false)`, whose driver
contract discards the still-buffered bursts. The requested graceful stop therefore can lose voice and the required
terminator, contrary to the continuous outbound and complete-superframe/terminator rules in TS 102 361-1
§§4.5 and 5.1.2.3 and TS 102 361-2 §§5.1.1.2 and 5.2.1.1. The fixed configuration is an abstract repair,
not a firmware patch.

`DmrFec/BsOutbound.lean` adds one vector for the 96 Idle information bits and 16 vectors for the complete CACH
composition over every AT, TC and LCSS value. It reuses the existing proved Hamming (7,4), CACH interleaver, and
Short LC definitions. `run_fec.sh` compares those 17 values with `BS_IDLE_INFO` and `dmrCachBuild`; all agree.

The model is a bounded scripted abstraction of the named C state transitions. It does not prove RF timing, modem
latency, arbitrary host command order, whether a host-provided Activity Update is truthful, or hardware queue
drain behavior beyond the documented destructive unkey contract.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-BsOutboundControl -config BsOutboundControl.cfg BsOutbound
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-BsOutboundFixed -config BsOutboundFixed.cfg BsOutbound
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-BsOutboundKnown -config BsOutboundKnown.cfg BsOutbound
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-BsOutboundAlignControl -config BsOutboundAlignControl.cfg BsOutbound
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-BsOutboundAlignKnown -config BsOutboundAlignKnown.cfg BsOutbound
```

## BS outbound, SFR runner, and slot-epoch completion

`DmrFec/BsOutbound.lean` now composes the already-proved BPTC, Golay, QR, RS, embedded-LC and CACH pieces into
complete 36-octet BS slots. The ten new slot vectors cover Idle, CSBK, a locally completed terminator, an unsupported
burst's Idle fallback, and voice A-F with the BS voice SYNC or EMB/LC middle. `DmrFec/Sfr.lean` checks every role,
framing and inbound-slot synchronization choice, both runner sync conversions, raw BS data/voice recovery, all four
CRC-CCITT masks, RS LC validation and LC-header/terminator recovery. `run_fec.sh` agrees on all 104 added rows and
146,420 rows overall. `mutants/bssfr.tsv` rejects changes to both BS SYNCs, their position, voice LCSS, SFR framing,
slot sync, raw BPTC/sync/CRC recovery and LC recovery.

The `epoch` case added to `BsOutbound.tla` follows `slotEpochSet`, nearest-slot rounding in `slotEpochLabel`, bounded
residual tracking and `slotEpochClear`. `BsOutboundEpochControl.cfg` passes in 11 states; the combined fixed model now
passes in 81 states. `BsOutboundEpochKnown.cfg` reverses TS1/TS2 and violates `EpochLabels` in three states. This proves
the integer state model, not oscillator accuracy, interrupt timestamp quality or the modem's physical slot boundary.

`StandaloneSfr.tla` already names the runner's three-slot repeat timing, placeholder gap fill, queue ownership and
framing. Its new echo case checks that a received burst distinct from every sent burst is not suppressed. The control
model violates `DistinctCollisionRepeats` in seven states. The fixed model compares complete payloads and passes all
44 states.

The counterexample is present in C. Both payloads below are valid outputs of `ambeFecEncode`; they differ but have the
same 32-bit FNV-1a value used by `is_echo`:

```
sent_hash=00a8ef93 received_hash=00a8ef93 distinct=1 echo=1
```

`formal/probes/sfr_echo_collision.c` reproduces the failure and exits nonzero on the current C. ETSI TS 102 361-1
V2.7.1 clause 5.1.4.2 says, “The BS re-transmits the outbound voice on the alternate TDMA channel.” The hash-only
comparison can instead discard a different valid inbound voice burst during the 500 ms echo window. The fixed model
is an abstract repair; firmware is unchanged.

The retained LOW VALUE names in this area are codeplug SFR encode/decode, the MMDVM same-frequency trigger, the
beacon-policy setter, the leaf `due` comparison, and the no-data-hold policy setter. Runner start/stop and role glue
were reclassified because they select sync/CC and logical on-air lifecycle. The retained names do not independently
choose an ETSI bit, slot, sync family, CC, receiver restart, or keyed-report verdict.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-BsOutboundEpochControl -config BsOutboundEpochControl.cfg BsOutbound
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-BsOutboundEpochKnown -config BsOutboundEpochKnown.cfg BsOutbound
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-StandaloneSfrEcho -config StandaloneSfrEcho.cfg StandaloneSfr
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-StandaloneSfrEchoFixed -config StandaloneSfrEchoFixed.cfg StandaloneSfr
```

## Hotspot RF uplink

[`HotspotUplink.tla`](tla/HotspotUplink.tla) starts with RF calls and switches only the firmware transducer: the
split-duplex `hotspotUplinkBurst` path, SFR on this branch, or SFR from `fix/dmr-hotspot-combined`. The split path
maps `hotspotUplinkReset`, `hotspotUplinkLcIsVoice`, `callOpen`, `callClose`, `hotspotUplinkLost`,
`hotspotUplinkData`, and split `rx_lost`/`rx_voice`/`rx_burst`/`rx_poll`. It covers a clean
call, a missed C, late entry, a new call before the old terminator, repeated and mismatched terminators, a lost call,
and voice whose LC never becomes known. The split tracker is independent per slot in the C; one arbitrary slot is
modeled because the two instances do not share call state.

The invariants use TS 102 361-1 V2.7.1 §§5.1.2.1–5.1.2.3 and 7.1.3.0, TS 102 361-2 V2.5.1
§§5.2.1.1 and 5.2.2.1, and the host contract in `mmdvm-protocol.md` §§2.8, 2.9 and 3.7. The 300 ms SFR and 500 ms
split loss timers are RadioFoundry protocol rules (`sfr.md` §2 and `split-duplex.md` §§4.2 and 7), not ETSI timing.

| Invariant | Requirement |
|---|---|
| `StreamFraming` | A header precedes voice, and a terminator or DMR_LOST closes one call before another header. |
| `VoiceOrder` | Voice reaches the host as A–F; silence occupies a missed position; a terminator follows F. |
| `EmbeddedMatchesCall` | Voice embedded LC belongs to the announced call. Talker alias and GPS rotation are outside this model. |
| `OneClosePerCall` | Every announced call has exactly one terminator or DMR_LOST, and an unannounced call has neither. |
| `TimeoutWindow` | A timed DMR_LOST is after the mode's limit and by the next 60 ms poll. |
| `DataHasAnchor` | A Rate 1/2, Rate 3/4, or Rate 1 block reaches the host only after a CRC-bearing burst opened the data stream, and not after the 400 ms local gap. |

TLC explored the complete scripted state spaces below. `-continue` was used for the failing trunk configuration so
all violations were retained, not only the first trace.

| Config | Result | Distinct states |
|---|---|---:|
| `HotspotUplinkSplit.cfg` | Pass, current split-duplex receive path | 136 |
| `HotspotUplinkTrunk.cfg` | Fails `StreamFraming`, `VoiceOrder`, `OneClosePerCall` | 130 |
| `HotspotUplinkTrunkClose.cfg` | Targeted `OneClosePerCall` failure | 54 |
| `HotspotUplinkCombined.cfg` | Pass, `fix/dmr-hotspot-combined` behavior | 136 |
| `HotspotUplinkData.cfg` | Pass, current data-anchor and gap behavior | 12 |

The trunk failures were reproduced through the unmodified C with a temporary `hotspotSfrTest.c` probe, then the
probe was removed. The host saw `H A B D E F T` when RF C was missed and `H F T` on late entry, rather than silence
fill. A call handoff produced `H1 A H2 A B C D E F T2`, with no close for call 1. A terminator carrying call 2's LC
after `H1 A B C D E F` went up as `T2`. Voice A/B whose LC never became known produced a lone DMR_LOST after the
300 ms SFR timeout. Repeated RF terminators produced only one `T1`; `sfrEngineRfBurst` already filters the extras.
The focused host suite passed 107 checks with the probe present.

The combined branch diff adds the missing silence fill and sequence state, binds output to the tracked call LC,
closes an announced call before a new header, and suppresses DMR_LOST for an unannounced call. No split-uplink code
changes in that branch.

Each invariant has a single known-broken configuration. A violation, not a parser or type error, killed every mutant.

| Mutant config | Broken behavior | Invariant rejected | Distinct states |
|---|---|---|---:|
| `HotspotUplinkMutantHeader.cfg` | Remove the header | `StreamFraming` | 16 |
| `HotspotUplinkMutantOrder.cfg` | Remove silence fill | `VoiceOrder` | 15 |
| `HotspotUplinkMutantEmbedded.cfg` | Use the other call's LC | `EmbeddedMatchesCall` | 17 |
| `HotspotUplinkMutantClose.cfg` | Emit a second close | `OneClosePerCall` | 18 |
| `HotspotUplinkMutantTimeout.cfg` | Fire DMR_LOST at 120 ms | `TimeoutWindow` | 16 |
| `HotspotUplinkMutantData.cfg` | Pass an unanchored Rate block | `DataHasAnchor` | 3 |

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock \
  -metadir ../../build/formal/tlc-HotspotUplinkSplit -config HotspotUplinkSplit.cfg HotspotUplink
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-HotspotUplinkData -config HotspotUplinkData.cfg HotspotUplink
```

## Standalone SFR repeater and user roles

[`StandaloneSfr.tla`](tla/StandaloneSfr.tla) follows the standalone path through `radio_sfr_user`,
`sfrEngineRfBurst`, `sfrEngineOutboundSlot`, the runner's 90 ms queue, late-entry gate, embedded-LC update at voice A,
and the CWID quiet-period gate. One model step is a 30 ms TDMA slot. It covers ordinary repeat, a call joined at
voice B, a clean terminator/header handover, two colliding inbound talkers, call hang, the user role's direct/repeated
copy de-duplication, repeater-only receive, standard and ERDM slot/sync/color-code wiring, and CWID after traffic.

The preservation checks use TS 102 361-1 V2.7.1 §§7.1.3.0, 9.1.1-9.1.3, 9.3.3 and G.2.2, and TS 102 361-2
V2.5.1 §§5.1.1.2-5.1.1.3. A repeated data burst keeps its data type and payload; the runner regenerates its output
color code and sync. A repeated voice burst keeps its payload and order, regenerates the LCSS sequence, and loads
one whole LC at voice A for the following B-E fragments. The model treats a repeated PI header as data type 0; it
does not model undocumented modem-internal QR encoding or RF errors. The bit encodings of CC, data type, EMB and
Full LC are already covered by the Lean/C field and LC comparisons above; this model checks which values the SFR
state machine carries from input to output.

| Config | Result | Distinct states |
|---|---|---:|
| `StandaloneSfrControl.cfg` | Pass: normal, late entry, clean handover, both user receive modes and CWID | 254 |
| `StandaloneSfrHang.cfg` | `HangUsesTerm` fails: Idle follows the repeated terminator | 18 |
| `StandaloneSfrHangFixed.cfg` | Pass: regenerate the call's terminator during call hang | 46 |
| `StandaloneSfrCollision.cfg` | `EmbeddedOwner` fails: Alpha voice A is sent with Bravo's LC | 12 |
| `StandaloneSfrCollisionFixed.cfg` | Pass: bind each queued voice burst to its LC owner | 48 |
| `StandaloneSfrMutant.cfg` | Known answer: repeat on the inbound slot; `SlotTiming` fails | 8 |

The call-hang counterexample is `H(alpha), A(alpha), T(alpha), Idle(alpha)`. TS 102 361-2 §5.1.1.3 says the BS
shall transmit call-hangtime Terminator-with-LC PDUs, then Idle only after `T_CallHt` expires; TS 102 361-1 G.2.2
defines the same states. The C repeats the received terminator once, then `sfrEngineOutboundSlot` returns
`SFR_TX_IDLE` for its configured hang interval.

The collision counterexample is `H(alpha), A(alpha), H(bravo)` before Alpha's queued A reaches the outbound slot.
The second header replaces the engine-wide `rfLc`; when Alpha's A is dequeued, `sfrEngineOutboundSlot` attaches
Bravo's LC. That crosses the voice payload and the LC which TS 102 361-1 §7.1.3.0 requires to stay within one voice
superframe, and breaks TS 102 361-2 §5.1.1.2's recovered-LC repeat. A clean `T(alpha), H(bravo)` handover passes.

[`probes/sfr_repeater_deviations.c`](probes/sfr_repeater_deviations.c) runs both traces against the unmodified C.
It intentionally exits 1:

```text
FAIL call_hang: after terminator got action=2 (IDLE=2), expected repeated Terminator-with-LC
FAIL collision_lc_owner: talker A voice-A uses LC source=4 destination=3; expected source=2 destination=1
sfr_repeater_deviations: 2 failed
```

```sh
cc -std=c11 -O2 -DCONFIG_SFR=1 -Icore -Ihal -I. \
  -o build/formal/sfr_repeater_deviations formal/probes/sfr_repeater_deviations.c core/dmr/sfr.c
build/formal/sfr_repeater_deviations

cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-StandaloneSfrControl -config StandaloneSfrControl.cfg StandaloneSfr
```

This is a bounded scripted state space, not an RF or modem proof. It proves the software queue's order and field
ownership for the modeled traces. It does not prove modem FIFO latency, raw EMB bits, CACH, RF switching, bit-error
behavior, or interoperability.

## CSBK and MBC field proofs

`DmrFec/Csbk.lean` models the common 80-bit CSBK/MBC information field from TS 102 361-1 V2.7.1
§§7.2/7.4 and the layouts used by Parts 2 and 4. Every field is a `BitVec` at its transmitted width.
`field_range` proves that every represented value is below that width's bound. `bv_decide` proves encode/decode
round trips for the common header, radio check, addressed supplementary-service messages, emergency alarm, Tier III
Aloha, Ahoy and Ack bodies, and the MBC CdefParms continuation. Reserved fields are inserted as zero rather than
accepted as API inputs.

The Lean executable builds the complete 12-octet wire value, including the masked CRC-CCITT, and compares these
known answers with the exported C builders:

| Vector kind | Count | C path |
|---|---:|---|
| `csbk_radio` | 72 | `dmrDataBuildRadioCheck` then `dmrDataBuildCSBK` (ETSI and FID 0x10 forms) |
| `csbk_radio_answer` | 70 | `dmrDataBuildCSBKAnswer` for every valid request above |
| `csbk_call_alert` | 36 | `dmrDataBuildCSBKAnswer` for the call-alert acknowledgement |
| `csbk_emergency` | 216 | `dmrDataBuildEmergencyAlarm` then `dmrDataBuildCSBK` |
| `csbk_bs_activation` | 5 | `dmr_csbk_bs_activation` |

The cases include zero and maximum 24-bit addresses, named edge values and 32 seeded address pairs. Answer vectors
exclude a zero checked-radio ID and equal IDs because the receive API rejects those invalid requests. The call-alert
request has no standalone C builder; the harness supplies the same ten input octets to the real shared answer builder.

`CsbkFields.tla` is the check of the field-range check. It walks the minimum and maximum of 22 widths used by these
CSBK/MBC layouts. `CsbkFields.cfg` preserves the real widths and holds in 44 distinct states. The known-answer
`CsbkFieldsMutant.cfg` shortens the eight-bit Ack reason to seven bits and violates `RoundTrip` at its maximum after
38 distinct states. `FieldRange` still holds, demonstrating why range alone does not prove lossless packing.

```sh
cd formal/tla
java -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -config CsbkFields.cfg CsbkFields
java -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -config CsbkFieldsMutant.cfg CsbkFields
```

Together with the Tier III vectors below, this checks 7,551 CSBK/MBC build, parse, round-trip, and supplementary
known-answer comparisons. The proof stops at the 12 PDU octets. BPTC/FEC, scheduling, RF behavior, and
manufacturer-specific supplementary-service bodies are outside it. No in-contract C disagreement was found.

## Tier III control PDUs and UDT CRC

`DmrFec/T3Pdu.lean` models TS 102 361-4 V1.12.1 §7.1.1–7.1.2, the relevant §7.2
information elements, and the opcodes in Annex B. It compares C build output, C
parsing of Lean-built wire bytes, and C build-to-parse round trips independently.

| Vector kinds | Count | Coverage |
|---|---:|---|
| `t3_csbk_build`, `t3_csbk_parse`, `t3_csbk_round` | 1,259 each | Aloha (table 7.19), Ahoy (7.22), all four Ack opcodes (7.23/27, 7.1.1.3.5/7.1.1.4.2), C_RAND (7.25), C_BCAST (7.20), all nine grant opcodes (7.9–7.15, 7.29) |
| `t3_cdef_build`, `t3_cdef_parse`, `t3_cdef_round`, `t3_cdef_hz` | 451 each, 40 Hz cases | CG_AP, BC_AP and MV_AP (7.16/21/18), type 0 CdefParms (7.103) and Annex C.1.1.4 |
| `t3_sys_build`, `t3_sys_parse`, `t3_sys_round` | 176, 190, 176 | C/P_SYS_Parms (7.33/34), separate NET and SITE boundaries for every MODEL (6.3.2.2.1.1), rejection of other SLCOs |
| `t3_crc_append`, `t3_crc_ok` | 136, 408 | Part 1 B.3.8/B.3.12. Checks cover unmasked and CSBK/MBC/data header masks, bit corruption and wrong masks |
| `t3_udth_build`, `t3_udth_parse`, `t3_udth_round` | 88, 90, 88 | C_UDTHD and C_UDTHU (7.24/28), plus rejection of damaged header CRCs |
| `t3_udt_pack`, `t3_udt_crc` | 138, 492 | Part 1 §8.2.2.5 and B.3.12. Every payload length from 1–46 octets, zero and nonzero padding, corruption in each block, and an unmasked CRC across data and padding |

The vectors use field boundaries and seeded random values, plus named Ack
reasons from §7.2.8, registration and de-registration (6.4.4/6.4.6), the 5+2 split
of Status (table 6.57), and General Site Parameters (7.80/101/102). Random raw
fields test packing, not the legality of every service or addressing combination.
CdefParms carries whole MHz plus a 13-bit count of **125 Hz** steps, not 125 kHz.
Build/parse tests use canonical fractions 0–7999. The Hz conversion also checks
the raw 13-bit maximum. The checks stop at PDU bytes and the 28-bit Short LC,
before FEC and without RF. Manufacturer-specific continuations, DGNA header
variants, and reserved CdefParms types are outside the comparison.

The current gate passed 137,333 vectors, including 7,152 Tier III comparisons.
Changing P_SYS_Parms SLCO from 3 to 4 in Lean yielded `DISAGREE: 176 vectors`.
After restoring it, `formal/mutate.sh formal/mutants/t3pdu.tsv` killed all 13
mutants.

**Finding, opt-in** (`T3_FINDINGS=1 formal/run_fec.sh`). In TS 102 361-4
§7.1.1.2.4 table 7.28, C_UDTHU octet 0 bit 5 is reserved and must be zero.
For C_UDTHU (opcode 27), format 4, destination `010203`, source `040506`, one
block, no pad, and only the shared header's `emergency` input set,
`t3_udth_build_finding` expects `0004010203040506001b62b5`. C emits
`2004010203040506001b5bb8`. The bit and the CRC both change. The API documents
emergency as outbound-only, so this shows a reserved-bit leak if a caller
supplies that flag on an inbound header. It does not show a bad transmission
from an in-contract caller.

## Compressed UDP/IPv4 header

`DmrFec/UdpIp.lean` models TS 102 361-3 V1.3.1 §§5.6 and 7.2, especially tables 7.14–7.21. The typed header contains
the 16-bit IPv4 identification, four-bit SAID and DAID, the defined two-bit opcode, and two ports. A port is either a
nonzero seven-bit SPID/DPID or a 16-bit explicit port. That type determines whether extended header 1 and extended
header 2 are present and keeps their ordering in the wire encoder.

`decode_encode` proves that decoding an encoded header returns the original header for every representable value.
The field lemmas bound the identification, address IDs, opcode, port IDs, and explicit ports at their transmitted
widths. `extended_iff_id_zero` proves the table 7.20/7.21 extension rule. `encoded_length` proves that the only header
sizes are 5, 7, and 9 octets.

| Vector kind | Count | C path and result |
|---|---:|---|
| `udpc_encode` | 256 | `dmrDataCompressUDPHeader`; every SAID and DAID value agrees |
| `udpc_round` | 6 | compressor, `fullUDPLength`, and `dmrDataGetUDP`; all four indexed/explicit layouts and IDs 1, 2, and 98 agree |
| `udpc_path` | 5 | `dmrDataEncodeIP` / `encodeUDP`; radio, peripheral, and group address IDs agree |
| `udpc_decode_observe` | 3 | `dmrDataGetUDP`; reserved and unconfigured IDs are accepted as described below |

Production transmit creates SAID 0 or 1, DAID 0, 1, or 2, port IDs 1, 2, or 98, and explicit ports. The observation
vectors also feed the receiver Lean encodings that transmit does not create. Unknown port IDs 3, 95, and 127 are
reported as `0x8000 | ID`. Any SAID other than 1 maps to the configured radio network. Any individual DAID other than
1 does the same. A group packet maps every DAID to the configured group network. These reserved or unconfigured
values have no ETSI-defined address or port linkage, so this is recorded implementation behavior, not a conformance
finding. The service reads DAID from the low nibble of octet 2, matching table 7.14.

Run both comparisons from the repository root. The feature must be built with `CONFIG_DMR_UDP_COMPRESS`, as it is in
the formal harness configuration.

```sh
(cd formal && ./run_fec.sh)
(cd formal/lean && lake build)
formal/mutate.sh formal/mutants/udpc.tsv
```

The unmodified C agrees with the Lean vectors. Moving SAID/DAID one bit in the compressor makes `run_fec.sh` report
`DISAGREE`, and the mutation runner kills the mutant. No in-contract C disagreement was found. The packet-data
extension below adds the full IPv4/UDP checksums and receive reconstruction. Configured manufacturer-specific network
and port tables remain implementation behavior.

## Data headers and response PDUs

`DmrFec/DataPdu.lean` models TS 102 361-1 V2.7.1 §§8.2.1 and 9.2.1, 9.2.4, 9.2.6, and
9.2.9–9.2.13. Its typed header has separate constructors for UDT, response, unconfirmed, confirmed, raw and
defined short data, and the proprietary second header. UDT encoding reuses `T3Pdu.udtHeader`; it is not a second
model of that layout. Native evaluation proves encode/decode round trips at every implemented DPF and every SAP,
including all nine class/type rows of table 8.3 at every three-bit status value. The fields include G/I, A, F,
SARQ, N(S), FSN, POC, BF, bit padding, DD/UDT format, response class/type/status, and both LLIDs.

The C comparison exercises every public builder and feeds every Lean-encoded header through `dmrDataRxBurst`.

| Vector kind | Count | C path |
|---|---:|---|
| `datah_u_build`, `datah_c_build` | 96, 768 | Unconfirmed and confirmed builders at rates 1/2, 3/4, and 1; every SAP, N(S), F, and group value used by the API |
| `datah_u_assemble`, `datah_c_assemble` | 3, 3 | One-block receive assembly at each rate |
| `datah_r_build` | 1,152 | Response builder; every table 8.3 class/type/status and SAP |
| `datah_dd_build`, `datah_udt_build`, `datah_p_build` | 4, 2, 128 | Defined short data, UDT location, and privacy/proprietary headers |
| `datah_parse` | 1,233 | Every typed edge header returned through the receive API |
| `datah_bad_*` | 4 | Reserved DPF, BF 65, POC 31 with one rate 1/2 block, and Rate 3/4 response data |

The reserved DPF is rejected at its header. A confirmed BF of 65 is accepted at the header and rejected on the
first block because the receiver supports at most 64 confirmed blocks. POC 31 with only one rate 1/2 block is
accepted at the header and rejected when the block ends. These are safe parser observations, not ETSI deviations:
BF and POC use their full seven- and five-bit fields, and the payload determines whether the combination is valid.

**Finding.** Clause 9.2.5 defines C_RDATA as one 96-bit PDU, and §8.2.2.3 requires the response data block's
Data Type to be the Rate 1/2 continuation. The counterexample is response header
`01400102030405060180cf25` followed by the valid 144-bit Rate 3/4 block
`ffffffffffffffffffffffffffff4354ba48`. The unmodified parser reports a complete response packet instead of an
error:

```
header=0 block=1 length=14 dataType=8
probe_exit=1
```

`formal/probes/response_rate34.c` is the failing scratch host test and contains its build command. This accepts six
extra response octets and lets the first eight act as selective-retry flags. It does not establish that an in-contract
radio sends such a block or that the packet changes state without a matching outstanding confirmed transmission.

The complete gate agrees on 140,996 vectors, 3,393 in this lane. `formal/mutate.sh
formal/mutants/datapdu.tsv` killed all seven header build/parser mutants. The checks end at PDU octets and receive
dispatch. They do not prove BPTC on these particular vectors, RF interoperability, scheduling, privacy cryptography,
or the already modeled confirmed-data and text-message state machines.

## Packet-data sizing, reconstruction and P_HEAD transport

`DataPdu.lean` now models the TS 102 361-1 §§8.2.2 and 9.3.21–9.3.22 block equations. Native evaluation checks every
payload length RadioFoundry accepts: 1–608 octets at rate 1/2 and rate 3/4, and 1–596 at rate 1, both with and without
an additional P_HEAD. For each of the 3,624 layouts, `pdata_counts` compares the C block size, unconfirmed burst count,
confirmed data size/count, two preamble CBF values, BF and POC. The P_HEAD is included in BF but not the user-data
block count.

`UdpIp.lean` adds the full 20-octet IPv4 and 8-octet UDP headers, one's-complement checksums, lengths, TTL and CAI
addresses from TS 102 361-3 §§5.6 and 7.2. Two `pdata_full_udp` rows and one `pdata_full_ip` row compare the complete
C-built datagram, then feed its bursts through `dmrDataRxBurst`, `dmrDataGetIP` and `dmrDataGetUDP`. The individual
and group rows check TTL 64 and 1, IPv4 identification 0–2, header/UDP checksums, source/destination ports, payload
length and reconstructed addresses. `pdata_compress_policy` covers the configured application-port choice.

The optional proprietary header is the ETSI bearer boundary. Part 3 §5.3 says a P_HEAD follows U_HEAD when required;
it does not define RadioFoundry's algorithm, key or keystream. `pdata_privacy_round` compares P_HEAD placement, BF,
header fields, receive parsing and the decrypt callback over one complete packet. `pdata_privacy_block` checks the
product policy which refuses a packet when the selected scheme has no data form. The cipher format remains out of
ETSI scope. The existing `CnfData`/`CnfRx` control, fixed and known-answer configurations continue to cover confirmed
send, response, retry, rejection and receive lifecycle; `pdata_terminator` adds 16 exact direct-mode terminator LCs.

| Vector kind | Count | C path |
|---|---:|---|
| `pdata_counts` | 3,624 | block sizes/counts, preambles, BF and POC, with/without P_HEAD |
| `pdata_full_udp`, `pdata_full_ip`, `pdata_compress_policy` | 4 | full headers/checksums, builders and receive reconstruction |
| `pdata_privacy_round`, `pdata_privacy_block` | 2 | P_HEAD transport, receive/decrypt handoff and block policy |
| `pdata_terminator` | 16 | confirmed-data direct-mode tail at every N(S) and both F values |
| `pdata_mixed_observe` | 1 | current-C counterexample below |

### Finding: unconfirmed receive accepts mixed data rates

TS 102 361-3 V1.3.1 §5.3.0, source text line 1064, says: “During the data transmission the FEC coding rate and
therefore the Data Type of all data blocks shall be the same.” `DataPdu.uniformDataType` accepts a uniform sequence
and rejects `[7, 8]`. The C receiver stores no first-block Data Type for an unconfirmed packet, so this counterexample
passes a valid packet CRC over 26 data octets split between a 12-octet rate-1/2 block and an 18-octet rate-3/4 block:

```
header=0 first=0 last=1 length=26 rates=7,8
probe_exit=1
```

[`probes/unconfirmed_mixed_rate.c`](probes/unconfirmed_mixed_rate.c) is the failing scratch host test and contains its
build command. `pdata_mixed_observe` records the same acceptance through the shared harness. This is a receive-side
format-rejection defect; it does not show that RadioFoundry transmits mixed rates.

The complete gate agrees on 149,963 vectors, including 3,647 in this extension. `formal/mutate.sh
formal/mutants/pdata.tsv` kills all ten sizing, IP/UDP, P_HEAD and terminator mutants. These checks stop at PDU octets
and service state: they do not establish RF interoperability, scheduling, proprietary cipher compatibility or product
application payload semantics.

## Data-service addressing, replies and API bearer

`DataPdu.lean` and the `pdata_service_*` rows compare the remaining high-value `dmrDataService.c` decisions at the
service boundary. They cover receive ownership, reply admission and the four-entry queue, transparent burst lists,
rate-1/2 short-data framing, unconfirmed UDP construction and completion, retry exhaustion, and emergency-alarm
admission and receive routing. The 24 rows are:

| Vector kind | Count | C path |
|---|---:|---|
| `pdata_service_for_us` | 6 | own echo, individual, talkgroup, receive-list and all-call addressing |
| `pdata_service_short`, `pdata_service_bursts` | 3 | service-built short data and transparent burst-list copy |
| `pdata_service_reply`, `pdata_service_queue_reply` | 6 | ACK/NACK/selective-ACK admission and reply queue state |
| `pdata_service_udp`, `pdata_service_udp_states` | 3 | configured preambles, decoded UDP fields, completion, timeout and give-up results |
| `pdata_service_emergency_tx`, `pdata_service_emergency_rx` | 6 | transmit admission, group/individual routing and supported FIDs |

Each UDP vector carries the service's configured preamble count and its initial IPv4 Identification. The C harness
checks the preamble value against `DMR_DATA_SMS_PREAMBLES` and resets the private identification counter before every
IPv4-producing vector, so vector order cannot change later rows. Two preamble CSBKs are not a finding: TS 102 361-2
§7.1.2.5 permits them to improve data delivery, and §7.2.7 defines their count. Identification increment policy is
also not fixed by TS 102 361-3 §7.2.2.5, which requires only that the transmitted 16-bit value be reconstructed.

`DataService.tla` checks addressing, required individual replies, the four-entry queue bound, and UDP request results.
`DataServiceFixed.cfg` completes all 243 reachable states at depth 16. The current-C control config reaches the
all-call counterexample in two states. `DataServiceKnownAnswer.cfg` also fails in two states, as required.

### Finding: conventional group data rejects the non-partitioned all-call

TS 102 361-1 Annex A says systems without partitioned addressing “shall use FFFFFF16 to address everybody on the
system.” With source `040506`, destination `FFFFFF`, group set, own ID `010203`, talkgroup 9 and no receive-list
membership, `isForUs` returns false:

```
group=1 dst=ffffff accepted=0 expected=1
probe_exit=1
```

[`probes/data_service_all_call.c`](probes/data_service_all_call.c) is the failing scratch host test. This proves the
service discards a valid non-partitioned all-call packet before application delivery; it does not prove an RF peer sent
one or that partitioned all-call ranges are supported.

### Finding: raw short-data API emits the unconfirmed IP header

TS 102 361-3 §6.2.1 assigns raw data the `R_HEAD` PDU with DPF `1110` (14). `dmrDataServiceSendShortData`, documented
as raw data, instead calls the general unconfirmed builder and emits `U_HEAD`, DPF 2. `serviceShortCurrent` and
`serviceShortRaw` distinguish the complete header and payload framing, and the C probe reports:

```
queued=1 bursts=2 dpf=2 expected=14
probe_exit=1
```

[`probes/data_service_raw_header.c`](probes/data_service_raw_header.c) is the failing scratch host test. The blocks and
CRC-32 are otherwise rate-1/2 unconfirmed framing; the counterexample is the service header, not payload corruption.

The complete gate agrees on 153,540 vectors, including 3,671 `pdata_*` rows. `formal/mutate.sh
formal/mutants/data_service.tsv` kills all ten addressing, reply, short-data, UDP and emergency mutants. The checks
stop at service state and built/decoded PDUs; they do not establish RF interoperability, scheduling or application
payload semantics.

## DMR modem event contract

[`ModemContract.tla`](tla/ModemContract.tla) models the common `hal_dmr_modem` behavior implemented by the
HR_C5000/6000 and HR_C7000 engines. It follows the normalized events and queue state, not undocumented chip
register behavior. One step is one 30 ms slot boundary where timing matters. The bounded script extends the original
event contract with the high-value modem-engine decisions reachable above that boundary:

- voice A and bad-EMB voice B, header, terminator, bad-block data and Idle receive classification, CRC verdict and
  payload length;
- capture of a sticky HR_C6000 LC at each reception, rejection of that stale value, and acceptance of a later LC;
- four alternating CACH observations to establish the slot map, two observations to follow a color code, and burst-F
  RC qualification;
- FIFO transmit order, full-queue rejection, in-place filling of a queued empty slot, header/voice underrun behavior,
  listen slots and data drain after `tx_end`;
- the two BS engines' separate per-slot FIFOs, alternating TS1/TS2 emission, stale tagged-burst drop, future tagged-
  burst wait, and Idle fill;
- run/configure/begin/listen/finish/restart/halt lifecycle, configured TX color code and per-burst sync override;
- software validation of reports received while keyed, including reconstructed known-call terminators but rejection
  of a bad unvalidated CSBK; and
- BS sync/CC selection, first-TS1 key-up, requested restart on TS2, and stop back to MS sync and receive.

| Invariant | Contract checked |
|---|---|
| `RxContract` | Each burst handled by the driver produces one event with its normalized kind and slot label. |
| `RcSingleFragment` | A burst-F RC event has LCSS 00, the single-fragment value. |
| `TapNoDuplicate`, `TapComplete` | A stale tap is not reported twice, and each different valid RC tap is reported once. |
| `TxContract` | Full queues reject without overwrite; header underrun repeats the voice LC header; voice underrun sends silence; data drains after `tx_end`; each slot tick precedes `TX_SLOT_STARTED`, which precedes air; a listen tick separates air bursts. |
| `LcFresh` | A chip page captured at reception start is not reported as that reception's LC; a later different LC is. |
| `TrackingContract` | Alternating TC establishes complementary slot labels, and a color code changes only after the required repeated observation. |
| `TxFieldContract` | The two chip send-type helpers select the same voice index, A-F LCSS sequence and non-voice Data Type. |
| `BsContract` | Both engines emit the same alternating per-slot FIFO trace, drop a stale tagged burst, wait for a future one, and fill every otherwise empty active slot with Idle. |
| `AirFieldContract` | Direct default/override and BS transmissions use the configured TX CC, selected sync family, and requested logical slot even after the receive filter changes. |
| `KeyedReportsValidated` | A report accepted while keyed has software-valid payload or is rebuilt from the known call state; a chip CRC flag alone is insufficient. |
| `PostTxReceiveContract` | Direct TX end enters receive hold so an immediate answer is taken before the later quiet-channel restart. |
| `BsLifecycleContract` | BS key-up begins with TS1, a requested restart selects TS2, and stop restores MS sync and receive state. |
| `EngineAgreement` | Both engines expose the same modeled receive, RC and TX contract. |

The RC qualification is from TS 102 361-1 V2.7.1 §§6.4.2, 7.1.3.0-7.1.3.1 and 9.3.3: outbound RC uses the
single-fragment LCSS value 00, PI 1, and the RC Single Burst BPTC. Section 5.1.5.1 places an embedded outbound RC in
the other logical channel's burst-F opportunity. The fixed model passes all invariants in 75 distinct states. The RC
known-answer config accepts burst F with LCSS 01 and violates `RcSingleFragment` after eight states. The air
known-answer trusts an invalid keyed chip report and violates `KeyedReportsValidated` after 64 states.

| Config | Result | Distinct states |
|---|---|---:|
| `ModemContract.cfg` | `TapComplete` fails: RC command 5 follows command 4 with the same FNV identity and is dropped | 11 |
| `ModemContractFixed.cfg` | Pass: complete tap records are the de-duplication identity and every expanded contract path holds | 75 |
| `ModemContractKnownAnswer.cfg` | Known answer: `RcSingleFragment` fails on LCSS 01 | 8 |
| `ModemContractAirKnown.cfg` | Known answer: `KeyedReportsValidated` fails when chip CRC state is trusted without software validation or reconstruction | 64 |

The control counterexample exists in the C, not only in the abstraction. Both engines reduce a receive-tap area to a
32-bit FNV-1a value before deciding whether it changed. These two different 12-byte hard-tap records are valid CC 2
RC fields followed by voice bits and both hash to `a5b8ab42`:

```text
cease:         2870d04f1f7ed2d3bac0cf6f
cease request: 2827b4e4877e5bcb63149a20
```

[`modem_rc_tap_collision.c`](probes/modem_rc_tap_collision.c) sends them in consecutive HR_C7000 listen slots. It
intentionally exits 1 on the unmodified driver:

```text
hash=a5b8ab42 first_rc=1 second_rc=0 rc_tap=1 changed=2
FAIL modem_rc_tap_collision: a new valid RC was dropped by the FNV de-duplication
```

The same 12-byte FNV identity check is present in the HR_C5000/6000 engine, so the model records the deviation for
both engines. The probe exercises the HR_C7000 hard-tap path only; it does not demonstrate an on-air collision, the
HR_C7000's 96-byte soft-tap area, or the HR_C5000/6000 bus path. The model's fixed switch compares the complete tap
record; production code is unchanged.

The normative line is TS 102 361-1 V2.7.1 clause 6.4.2: “The LCSS field shall be set to indicate a single fragment LC
packet.” Clause 9.3.3 assigns value `00` to single-fragment LC. This supports RC qualification, not the product's
choice of a 32-bit de-duplication identity; the hash-collision finding is an implementation-contract defect.

The C correspondence uses the existing host probes rather than a second copy under `formal/`. They exercise the same
public drivers and fake register/bus surfaces used by the model boundary:

```text
# hrc6000DmrTest: PASSED
hrc7000DmrTest: all passed
# hrc6000BsTest: 233 checks, PASSED
hrc7000BsTest: all 103 checks passed
```

The DMR probes cover decode tables, stale-LC entry, slot and color-code following, RC reports, empty-slot fill and TX
drain. They also assert the HR_C6000 TS2 sync bytes, both HR_C7000 MS/TS2 register patterns, configured TX CC while
the receive filter changes, listen-slot reports while keyed, post-TX answer hold, quiet-channel restart, and abort.
`hotspotSfrTest` corrupts a keyed terminator's RS bytes and checks that the known-call LC is rebuilt instead of trusting
the chip flag. The BS probes cover per-slot FIFO order, exact tagged-slot wait/drop, first TS1 emission, requested
restart slot, stop-to-receiver restart, stalled-clock unkey, and Idle fill. `splitDuplexTest` checks snap/slew, grid
phase, even-counter TS1, exact scheduled emission, role/retune restart, and unkey paths. TS
102 361-1 V2.7.1 clause 4.6.1 requires the activated BS physical channel to be continuous and says: “If no information
is available to transmit in outbound time slot 1 and/or outbound time slot 2, the BS shall transmit Idle messages to
fill out the bursts.” Clause 7.3 requires Data Type Idle and the predetermined PR fill; the bit-exact Idle payload is
already covered by `BS-OUT`.

```sh
cd formal/tla
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-ModemContractFixed -config ModemContractFixed.cfg ModemContract
java -XX:+UseParallelGC -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir ../../build/formal/tlc-ModemContractAirKnown -config ModemContractAirKnown.cfg ModemContract
```

This is a bounded contract proof, not modem silicon or RF timing proof. The host probes establish that the C follows
the modeled decisions on its fake chip surfaces. They do not prove interrupt latency, PA timing, register semantics,
bus failure recovery, event-ring overflow behavior, collision probability on live traffic, or interoperability. The
existing `TxEmbLc`, `SFR-ROLE`, `FEC-FIELDS` and `BS-OUT` models remain the proofs of the locked LC handoff, SFR role,
field coding and bit-exact BS burst construction; this model does not repeat them.

## Direct-mode TX slot phase

[`TxSlotPhase.tla`](tla/TxSlotPhase.tla) models the aligned direct-mode slot choice below the normalized modem
contract. TS 102 361-1 V2.7.1 clauses 4.2, 4.4.4, 5.1.4.2 and 5.1.4.6 establish alternating 30 ms slots, a shared
TDMA direct-mode reference, the SFR repeat on the alternate physical slot, and transmission in the selected logical
slot. The model checks both consequences: a reply on the other TS uses the other physical slot, while a reply on the
same TS reuses the heard station's slot.

One model tick is a 30 ms boundary. The heard TS2 station occupies every other interval and reports its burst at the
ending tick. `LAYER2_STATUS.b31` alternates each tick. An HR_C7000 burst armed at tick k is recorded on air from
k+1 to k+2, matching `tx_tick`. `hrc7000_dmr_tx_begin` chooses the received chip phase for the same TS and its
complement for the other TS; `tx_tick` arms only when b31 equals that choice. After an own transmission,
`RX_TYPE_INFO.b19` may be either phase. The fixed model captures b31 at the receive report so phase capture and arm
use one convention.

The HR_C6000 lane models the equivalent `take`/`tx_tick` path: `take` derives the ended slot from the report tick,
TS1/TS2 sync corrects `phase_ts`, and `tx_tick` selects the target TS from the next phase. It therefore passes both
reply-slot invariants in the stale and fixed HR_C7000 configurations.

| Config | Phase source and precondition | Result | Distinct states |
|---|---|---|---:|
| `TxSlotPhaseStale.cfg` | HR_C7000 b19 after own TX; other-TS reply | `ReplyOtherTsSlot` fails: the TS1 reply occupies the TS2 station's slot | 82 before the counterexample |
| `TxSlotPhaseFixed.cfg` | report-time b31 after own TX; same- and other-TS replies | Pass, including `ReplyEventuallyAirs` | 200 |
| `TxSlotPhaseFresh.cfg` | old b19 rule with no prior own TX; same- and other-TS replies | Pass, including `ReplyEventuallyAirs` | 40 |

The fresh control documents the 2026-10-16 bench condition. With no earlier own TX, b19 agreed with the report
phase, so the old rule passed even though the field was not reliable after an over.

The C correspondence is the focused `hrc7000DmrTest`. Commit `1561a76ec` adds the RED case over `origin/main`; its
checks at `tests/host/hrc7000DmrTest.c:1546,1550,1552` fail because the chosen phase arms the TS1 reply over the TS2
hang. `b03aa6c65` on `fix/dmr-key-in-call-hang` applies the b31 rule and passes; its test also fails on the
intermediate SLOTON-based fix `2fdb6e45a`. The formal model is tied to the b31 rule, not to that intermediate rule.

```text
1561a76ec over origin/main:
FAIL hrc7000DmrTest.c:1546: eng.tx_chip_slot == 0
FAIL hrc7000DmrTest.c:1550: REG(C7_LAYER2_TXRX_CTRL) != 0x80u
FAIL hrc7000DmrTest.c:1552: REG(C7_LAYER2_TXRX_CTRL) == 0x80u
hrc7000DmrTest: 3 failures

fix/dmr-key-in-call-hang b03aa6c65:
hrc7000DmrTest: all passed
```

```sh
cd formal/tla
java -cp /home/user/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock -workers 4 \
  -metadir /tmp/tlc-tx-slot -config TxSlotPhaseFixed.cfg TxSlotPhase
```

This proves the driver phase arithmetic over the measured register observations. It does not prove undocumented chip
register semantics, interrupt latency, PA ramping, RF isolation, or that b31 is reliable on hardware beyond the
reported trace.
