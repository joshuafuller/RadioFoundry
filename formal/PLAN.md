<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Formal work plan for the DMR code

Lean models are written from TS 102 361-1..4 and diffed bit for bit against the C (`run_fec.sh`). TLA+ models check
orderings and loss in the stateful code, each with a known-answer config that must fail. Every item gets mutants.
Ranked by value (how much traffic and how likely a fault is) over effort.

| # | Item | Tool | Spec | C | Value | Effort | Status |
|---|---|---|---|---|---|---|---|
| 1 | Golay, QR, Hamming codes, RS(12,9), CRC-8, CRC-CCITT | Lean | B.3.1-B.3.8 | `fec/dmrFec.c`, `dmrCach.c`, `call/dmr_lc.c` | high | low | done |
| 2 | Embedded LC BPTC, 5-bit CS, Short LC, CACH interleave, decoders | Lean + C | B.2.1, B.2.3, B.3.11, B.4.1 | same | high | low | done |
| 3 | Embedded LC reassembly under loss | TLA+ | 9.3.6 | `dmr_emb_rx_push`, hotspot | medium | low | done: stitching bug |
| 4 | Transmit embedded LC handoff (#898) | TLA+ | - | `dmr_call.c`, hrc7000 driver | high | low | done: software clean |
| 5 | BPTC(196,96) encode, interleave, decoder contract | Lean + C | B.1.1 | `dmrFecBptc*` | high: every header, CSBK, data block | low | done |
| 6 | CRC-9, CRC-32, RC 7-bit CRC, data type CRC masks at every call site | Lean + audit | B.3.9, B.3.10, B.3.12, B.3.13 | `dmrData.c`, `t3_*`, `dmrFec.c` | medium | low | done: CRC-32 order agrees in last PDUs at all three rates |
| 7 | Slot type and EMB fields (CC, DT, PI, LCSS) | Lean | 9.3.3, 9.3.6 | `dmrFec.c` | high | low | done |
| 8 | LC PDUs: FLCO, service options, addresses; talker alias; GPS Info | Lean | 361-2 7.1, 7.2 | `dmr_lc.c` | high, user visible | medium | done: alias length counted in characters, 361-2 7.2.19 says code units |
| 9 | Confirmed data: block serial numbers, CRC-9, retries, SARQ | TLA+ | 361-1 9.2, 361-3 | `dmrData.c`, `dmrDataService.c` | high | medium | done: sender reuses a failed packet's N(S) (C confirmed); receiver forgets a sender after 4 others (C confirmed, rare) |
| 19 | Text messages: short data, TMS responses, retries, reassembly and inbox actions | TLA+ | 361-1 8.2/9.2, 361-3 5.3/5.4/6 | `dmrData.c`, `dmrDataService.c`, message UI | high | medium | done: radio path holds; a new arrival retargets the open message's Reply/Delete (C confirmed) |
| 10 | Hotspot Rate 1/2, Rate 3/4, and Rate 1 frame conversion | Lean + C | B.1.1, B.2.4-B.2.5 | `core/fec/trellis.c`, `core/hotspot/dmrDataFrame.c` | high | medium | done: public encode/decode agree at all three rates; both trellis copies agree under errors, and hotspot accepts a detectable wrong Rate 3/4 block |
| 11 | Call receive: headers, late entry, hang time, terminators, talker change | TLA+ | 361-2 5, 6 | `dmr_call.c` | high | high | done: wrong caller after lost terminator+header; data keeps voice on screen (C confirmed) |
| 12 | Call transmit: headers, superframe boundary, PTT release, tail, TOT | TLA+ | 361-2 5 | `dmr_call.c` | medium | medium | done: TOT overruns, terminator after B on repeater drop, rotation counter wrap (C confirmed) |
| 15 | Channel access, polite/impolite, TOT | TLA+ | 361-2 6.1, 361-3 5.3-5.4 | `dmr_call.c`, `dmrDataService.c` | high | medium | done: polite-CC keys over same-CC data, TOT overrun, IP deadline (C confirmed) |
| 16 | Supplementary services, emergency | TLA+ | 361-2 7.2 | `dmrDataService.c`, `dmr_emergency.c` | high | medium | done: stale ACK, own reply as answer, dropped third reply, RX-only hang, emergency result and repeat alert (C confirmed) |
| 17 | Repeater wake-up | TLA+ | 361-1 5.1 | `dmr_call.c` | high | medium | done: 600 ms vs 360 ms window, attempt budget, second drop, foreign-CC monitor (C confirmed) |
| 18 | Hotspot network stream to air | TLA+ | 361-1 5.1, 9.1 | `mmdvm.c`, `hotspotSplit.c` | high | medium | done: voice order/index and terminator loss/duplicate; split scheduled counters preserve TS parity and exact slot; same-counter terminator replacement remains a modeled C deviation |
| 19 | Hotspot RF call/data to network | TLA+ | 361-1 5.1, 7.1.3, 9.1-9.2; 361-2 5.2 | `hotspotUplink.c`, `sfr.c`, `sfrRunner.c` | high | medium | done: split close/loss and data anchoring pass; SFR trunk breaks ordering, call closure and LC ownership; combined passes |
| 22 | Standalone SFR repeater and user roles | TLA+ + C | 361-1 7.1.3, 9.1, G.2.2; 361-2 5.1.1 | `sfr.c`, `sfrRunner.c`, `radio_sfr.c` | high | medium | done: 90 ms opposite-slot order, fields, late entry, handover, users and CWID pass; Idle call hang and collision LC cross-wire (C confirmed) |
| 18 | Hotspot network stream to air | TLA+ | 361-1 5.1, 9.1 | `mmdvm.c`, `hotspotSplit.c` | high | medium | done: voice order and index, terminator loss/duplicate, SFR embedded LC (8 of 10 C confirmed) |
| 19 | Hotspot RF call to network | TLA+ | 361-1 5.1, 7.1.3; 361-2 5.2 | `hotspotUplink.c`, `sfr.c`, `sfrRunner.c` | high | medium | done: split passes; SFR trunk breaks ordering, call closure and LC ownership; combined passes |
| 22 | Standalone SFR repeater and user roles | TLA+ + C | 361-1 7.1.3, 9.1, G.2.2; 361-2 5.1.1 | `sfr.c`, `sfrRunner.c`, `radio_sfr.c` | high | medium | done: 90 ms opposite-slot order, fields, late entry, handover, users and CWID pass; Idle call hang, collision LC cross-wire and hash-only echo suppression (C confirmed) |
| 23 | Tier III supplementary services: ALS, stun/revive/kill, DGNA, UDT, diversion, status/poll | TLA+ + C | 361-4 6.4.9-6.4.10, 6.5, 6.6.2.6, 6.6.4-6.6.8 | `t3_ms.c`, `radio_sm.c` | high | high | done: pending user access continues after stun (C confirmed); authentication, kill persistence, DGNA atomicity, ALS lifetime, responses and UDT ownership otherwise hold in scope |
| 20 | Channel, zone and VFO switching state | TLA+ | 361-1 5.1.4, 7.1.1, 9.3.1; 361-2 5.2.1.1, 7.1.1 | `radio_sm.c`, `dmr_call.c` | high | medium | done: target changes accepted during TX while the on-air LC keeps the old destination (C confirmed) |
| 21 | Reverse-channel transmitter interrupt | TLA+ | 361-1 5.1.2.3, 6.4, C.2; 361-2 6.3 | `dmr_call.c`, `dmrFecRc*` | high | low | done: one valid cease is ignored (C confirmed); fix keeps the second copy for burst F only (#1559) |
| 22 | Split-duplex BS outbound | TLA+ + Lean/C | 361-1 4.5, 5.1, 7.3/D.2; 361-2 5.1.1, 5.2.1.1, 7.1.3.2 | `bsOutbound.c`, `slotEpoch.c`, `dmrCach.c`, `hotspotSplit.c` | high | medium | done: complete raw slots and slot epochs agree; graceful stop drops the modem-queued call tail (C confirmed) |
| 22 | Privacy: PI header, AES/AMBE keystream, key/loss behavior, all-content policy | Lean + C + TLA+ | 361-1 6.2, 9.3.2, 9.3.6, B.1.1, B.3.8, B.3.12; FIPS 197; SP 800-38A | `dmrPrivacy.c`, `dmrAes.c`, `dmr_call.c`, `dmrData.c`, hotspot | high | medium | done: vectors agree; clear talker alias under BP/AES and clear GPS under BP (C confirmed) |
| 13 | CSBK and MBC PDUs, including Tier III | Lean + C + TLA+ | 361-1 7.2/7.4; 361-2 7; 361-4 7 | `dmrData.c`, `dmrDataService.c`, `dmr_lc.c`, `t3_pdu.c` | high | high | done: typed round trips and ranges; 7,551 vectors agree; field-width mutant rejected; reserved bit leaks in C_UDTHU only on out-of-contract input |
| 14 | Tier III MS registration, random access and calls | TLA+ | 361-4 6 | `t3_ms.c` | medium | high | done: access findings plus a source-own grant for the wrong requested call is accepted (C confirmed) |
| 22 | Data headers, responses and remaining air-input parsers | Lean + C | 361-1 8.2, 9.2 | `dmrData.c`, `dmrDataService.c` | high | medium | done: typed header round trips; 3,393 vectors agree; response parser accepts a Rate 3/4 C_RDATA block (C confirmed) |
| 23 | Remaining conventional call admission and radio DMR glue | TLA+ | 361-1 Annex A, 5.1.4; 361-2 5.2-5.3 | `dmr_call.c`, `radio_sm.c` | high | medium | done: non-partitioned filters, monitor and modem routing modeled; partitioned addressing is out of scope |

Order now: every item above is done. Coverage of the rest of the implemented DMR code is tracked in formal/COVERAGE.md (in progress): split-duplex BS outbound, privacy, SFR roles, then the modem driver contracts.
| 23 | DMR modem driver event contract | TLA+ + C | 361-1 4.5, 5.1, 6.4.2, 7.1.3, 7.3, 9.1-9.3 | `hal_dmr_modem.h`, HRC5000/6000 and HRC7000 engines | high | medium | done: receive classification, LC freshness, slot/CC/RC tracking, TX FIFO/fill/drain and BS per-slot emission hold in the fixed model and host probes; 32-bit tap hash drops a different valid RC (C confirmed on HRC7000) |
| 24 | Soft BPTC/combining and remaining LC/FEC helpers | Lean + C | 361-1 4.5, 6.4.2, 9.1.2-9.1.3, B.1.1, B.2.3, B.3.7-B.3.8, B.3.12, B.4.1 | `dmrSoftBptc.c`, `dmrSoftComb.c`, `dmrCach.c`, `dmrFec.c`, `dmr_lc.c` | high | low | done: all 27 functions covered; combiner output is unverified, callers keep the chip CRC verdict, and downstream CRC gates use (contract note, not a finding) |
| 25 | Radio DMR glue remaining paths | TLA+ | 361-1 5.1/5.2/8.2/9.2; 361-3 5-6; 361-4 6.3-6.6 | `radio_sm.c` retune, follow, access, data, emergency and timers | high | medium | done: 46 more functions covered; existing pending-access stun finding reproduced at the radio boundary; no new deviation |
Order now: every item above is done. Coverage of the rest of the implemented DMR code is tracked in formal/COVERAGE.md (in progress): packet data, BS/SFR/slot state, Tier III, hotspot, radio glue and modem engines.
| 23 | DMR modem driver event contract | TLA+ + C | 361-1 5.1, 6.4.2, 7.1.3, 9.3.3 | `hal_dmr_modem.h`, HRC5000/6000 and HRC7000 engines | high | medium | done: event/slot/queue contract holds in the fixed model; 32-bit tap hash drops a different valid RC (C confirmed on HRC7000) |
| 24 | Soft BPTC/combining and remaining LC/FEC helpers | Lean + C | 361-1 4.5, 6.4.2, 9.1.2-9.1.3, B.1.1, B.2.3, B.3.7-B.3.8, B.3.12, B.4.1 | `dmrSoftBptc.c`, `dmrSoftComb.c`, `dmrCach.c`, `dmrFec.c`, `dmr_lc.c` | high | low | done: all 27 functions covered; combiner output is unverified, callers keep the chip CRC verdict, and downstream CRC gates use (contract note, not a finding) |
| 25 | Conventional call remaining paths: Full-LC class, mixed privacy/late entry, call timers | Lean + C + TLA+ | 361-1 5.1.2, 7.1-7.1.3; 361-2 5.2, 7.1.1-7.2.1 | `dmr_lc.c`, `dmr_call.c` | high | low | done: 256 classifier vectors agree; late-entry pair, PI attach/resume and fade/reply timers hold; known answers fail |
| 25 | Tier III remaining core paths: plans, system/auth/backoff, hunt/vote, service/data lifecycle | Lean + C + TLA+ | 361-4 6.2-6.7, Annex C-D | `t3_plan.c`, `t3_sys.c`, `t3_ms.c` | high | medium | done: 1,181 new C vectors agree; eight mutants rejected; control and Fixed hold in 28 states; known-answer vote mutant fails; no new deviation |
| 25 | Packet-data remaining paths: sizing, P_HEAD, full IP/UDP and rejection | Lean + C + existing TLA+ | 361-1 8.2/9.2; 361-3 5.3-5.7 | `dmrData.c`, `dmrDataService.c` | high | medium | done: 3,647 vectors; mixed unconfirmed data rates are accepted (C confirmed) |
| 26 | Data-service addressing, replies, short data, UDP and emergency policy | Lean + C + TLA+ | 361-1 Annex A, 8.2/9.2; 361-2 5.3, 7.1.2.5/7.2.7; 361-3 5.3-6 | `dmrDataService.c` | high | low | done: 24 vectors; fixed model holds in 243 states; group all-call is rejected and raw short data uses U_HEAD (C confirmed) |

Order now: every item above is done. Coverage of the rest of the implemented DMR code is tracked in formal/COVERAGE.md (in progress): packet data, BS/SFR/slot state, Tier III, hotspot, radio glue and modem engines.

## What the firmware implements, by clause (audit 2026-12-07)

Found by symbol and clause-reference search in core/ and drivers/, not by running each feature. "Proved" means a Lean
diff or TLA+ model with mutants or a known-answer config.

| Spec clause | Implemented | Proved |
|---|---|---|
| 361-1 Annex B (FEC, CRCs, interleaves, trellis) | yes | yes (Lean/C vectors and decoder contracts, including public hotspot Rate 1/2 and Rate 1 frame conversion, Rate 3/4 trellis, CRC-gated soft BPTC, repeated-burst combining, CACH/Short LC, and RC Single Burst BPTC) |
| 361-1 9.1, 9.3 sync, EMB, slot type, CACH, IEs | yes | yes for the fields above |
| 361-1 7.1.3, 9.1 / 361-2 5.1.1 standalone SFR repeat | yes | TLA+ order, fields, late entry, handover, collision, user roles and CWID; two C-confirmed findings |
| 361-1 5.1 BS timing | yes (`bsOutbound`, `slotEpoch`, split hotspot) | yes for normalized slot behavior (TLA+ alternation, TC/AT alignment, continuous Idle/hang, terminator, scheduled counter/slot parity; graceful-stop finding); physical ALIGN snap/slew timing remains hardware evidence, not a formal claim |
| 361-1 7.1.3, 9.1 / 361-2 5.1.1 standalone SFR repeat | yes | TLA+ order, fields, late entry, gap fill, handover, collision, echo filtering, user roles and CWID; three C-confirmed findings |
| 361-1 5.1 BS timing | yes (`bsOutbound`, `slotEpoch`, split hotspot) | yes (complete-slot Lean/C vectors; TLA+ alternation, TC/AT alignment, slot epochs, continuous Idle/hang and terminator checks; graceful-stop finding) |
| 361-1 6.2, 9.3.2, 9.3.6, B.1.1/B.3.8/B.3.12 PI framing | yes (voice privacy, AES, hotspot) | yes for DT 0, BPTC, CRC/mask and EMB PI meaning; proprietary PI bytes, IV/OFB/AMBE contract proved against project docs and FIPS/NIST; all-content policy finding C confirmed |
| 361-1 7.1 LC structure | yes | yes, including exhaustive PF/R/FLCO voice classification |
| 361-1 7.2 CSBK, 7.4 MBC | yes (data, Tier III, hotspot) | yes (typed Lean round trips and ranges, C vectors, field-width control) |
| 361-1 7.3 / D.2 idle message | yes (`BS_IDLE_INFO`, `make_idle`) | yes (Lean/C exact-content vector and TLA+ outbound use) |
| 361-1 5.2 channel access, polite and impolite | yes (dmr_call: TX_ACCESS, access_wait_ms, CC filter) | TLA+ model, control and known-answer configs |
| 361-1 Annex A / 361-2 5.2-5.3 conventional call and packet-data addressing | yes (`dmr_call`, `dmrDataService`) | call admission models plus `DataService`; conventional packet data rejects the non-partitioned all-call (C confirmed) |
| 361-1 6.4 / C.2 reverse channel | yes (dmrFecRc*, dmr_call) | RC info and Single Burst BPTC |
| 361-1 8.2, 9.2 data headers, responses, block assembly | yes | typed Lean round trips, C build/parse vectors, CRC values and last-PDU order; Rate 3/4 response block accepted |
| 361-1 4.5, 5.1, 6.4.2, 7.1.3, 7.3, 9.1-9.3 modem handoff | yes (HRC5000/6000 and HRC7000 `hal_dmr_modem` and BS engines) | TLA+ receive classification, LC freshness, slot/CC/RC tracking, TX FIFO/fill/drain, BS per-slot/Idle emission and engine agreement; four host probes; one C-confirmed receive-tap hash collision |
| 361-1 8.2, 9.2 data headers, responses, block assembly | yes | CRC values and last-PDU order |
| 361-1 8.2, 9.2 data headers, responses, block assembly | yes | typed Lean round trips, exhaustive BF/POC sizing, C build/parse vectors, CRC values and last-PDU order; Rate 3/4 response and mixed-rate unconfirmed blocks accepted |
| 361-1 5.1, 6.4.2, 7.1.3, 9.3.3 modem handoff | yes (HRC5000/6000 and HRC7000 `hal_dmr_modem` engines) | TLA+ event, slot, queue and engine-agreement contract; one C-confirmed receive-tap hash collision |
| 361-1 G.2 / 361-2 5.1.1 BS downlink activation | yes (CSBK BS_Dwn_Act, radio_sm) | yes (Lean/C wire vectors; Wake model covers activation and qualification behavior) |
| 361-2 5.2 group and individual voice, late entry | yes | TLA+ receive and transmit models, including late-entry LC rotation, two-burst acquisition, privacy attach/resume and product fade/reply timers, with known answers |
| 361-2 5.3 call alert, radio check | yes (dmrDataService) | Lean/C wire vectors plus TLA+ request/reply behavior |
| 361-2 5.3 emergency | yes (CONFIG_DMR_EMERGENCY) | Lean/C wire and service admission/receive vectors plus TLA+ alarm result and repeat behavior |
| 361-2 5.3 remote monitor | not found | - |
| 361-2 5.4 talker alias, GPS | yes | yes (one finding) |
| 361-2 6.1 transmit timeout | yes (tot_hit in dmr_call) | TLA+ call-transmit and channel-access models, with known answers |
| 361-2 6.2 wide area timing | not found | - |
| 361-2 6.3 RC transmitter interrupt (cease) | yes | yes (TLA+; single-command C finding, fixed in #1559) |
| 361-3 5.3 unconfirmed data | yes | TLA+ loss/duplicate/reorder and service-state models plus Lean/C sizing, P_HEAD, UDP service and rejection vectors; mixed-rate acceptance finding |
| 361-3 5.4 confirmed data | yes | TLA+ sender/receive models with known answers plus exact direct-mode terminator vectors (findings) |
| 361-3 5.6 UDP/IPv4 header compression | yes | typed compressed-header round trip plus full IPv4/UDP lengths, checksums and receive reconstruction against C |
| 361-3 6 short data (defined, raw) | yes (DPF defined/raw short); status/precoded not found | TLA+ Defined Data text path, responses, retries and reassembly; the raw service API emits U_HEAD instead of R_HEAD (C confirmed) |
| 361-3 Annex C IPv6 over DMR | not found (IPv6 only in PPP) | - |
| 361-4 Tier III | yes (core/dmr/trunk, about 1,200 references) | partial (random access, call grants/return, power save/voting, supplementary services and UDT ownership; pending access after stun is C confirmed; PDU encoding is covered above) |
| 361-4 6.3-6.6 radio integration | yes (`radio_sm.c` Tier III tune/send/follow, packet data, ALS, stun/kill and emergency) | yes for the engine-to-radio glue (`RadioGlue.tla`); the existing pending-access stun deviation remains C confirmed |
| 361-4 Tier III | yes (core/dmr/trunk, about 1,200 references) | yes for every high-value core function: PDU fields, channel plans, system/auth/backoff, access, calls, hunt/vote and service/data lifecycle; product-only wrappers remain classified in `COVERAGE.md` |
