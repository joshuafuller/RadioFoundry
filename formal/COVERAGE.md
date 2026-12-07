<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# DMR formal coverage by function

This is the function-level map of the DMR behavior implemented in RadioFoundry. It covers protocol logic,
encode/decode paths, state machines, and protocol timers in `core/dmr`, the DMR paths in `core/hotspot`, the DMR
modem engines, and the DMR glue in `core/radio`. It excludes byte getters/setters, pure accessors, statistics,
printing, UI-only functions, and generic radio behavior that merely happens to run on a DMR channel.

The clause column names the requirement implemented by the function. `Product` means a RadioFoundry or host
protocol with no ETSI requirement. `Codec` means the AMBE bit coding is implemented code but is outside the supplied
ETSI DMR texts. A function is **covered** only when a formal model follows it by name, or `run_fec.sh` compares that
function's output. A proof of a neighboring function does not count. A `Partial, N covered` row credits exactly N
named functions; an `In progress` row credits none.

## Evidence keys

| Key | Existing evidence |
|---|---|
| `FEC-GEN` | `lean/DmrFec/Props.lean`: `golay_sys`, `qr_sys`, `h1712_sys`, `h1309_sys`, `h1511_sys`, `h1611_sys`, `h0704_sys`, the corresponding `*_d` theorems, and `rs_table_matches_poly`; `run_fec.sh` kinds `golay2008`, `qr1607`, `hamming1712`, `hamming1309`, `hamming1511`, `rs129` |
| `FEC-FIELDS` | `run_fec.sh` kinds `cs5`, `emblc`, `shortlc`, `cachil`, `bptc`, `emb`, `slottype`, `dtype`, and `lcss`; decoder contracts use the minimum-distance theorems above in `harness/fec_decoders.c` |
| `FEC-CRC` | `lean/DmrFec/Crc.lean`: `message_crc_octet_order`, `crc9_codeword_divisible`; `run_fec.sh` kinds `crc8slc`, `crcccitt`, `crc32*`, `crc9*`, and `rc_info*` |
| `FEC-RC` | `lean/DmrFec/Rc.lean`: `rc_bptc_distance`, `rc_roundtrip`, `rc_three_error_correction`; `run_fec.sh` kinds `rc_bptc_enc`, `rc_bptc_dec` |
| `FEC-SOFT` | `lean/DmrFec/Embedded.lean`, `Fields.lean`, `Props.lean`; `run_fec.sh` decoder/field vectors and fixed-seed `harness/soft_decoders.c`; 15 mutants in `mutants/soft.tsv` |
| `TRELLIS` | `lean/DmrFec/Trellis.lean`: `trellis_split_join`, `trellis_fsm`, `trellis_constellation_bijection`, `trellis_single_dibit_collision`, `trellis_collision_detectable`; `run_fec.sh` kinds `trellis34_*` |
| `HOT-FRAME` | `lean/DmrFec/Trellis.lean`: `rate1_bit_order`, `rate1_roundtrip`, and the BPTC composition; `run_fec.sh` kinds `data12_*` and `data1_*` compare both public hotspot conversion directions; the Rate 1/2 and Rate 1 mutants in `mutants/trellis.tsv` |
| `LC` | `lean/DmrFec/Lc.lean` executable examples; `run_fec.sh` kinds `lc_pack`, `lc_unpack`, `lc_is_voice`, `ta_encode`, `ta_push`, `gps_encode`, `gps_decode` |
| `CSBK` | `lean/DmrFec/Csbk.lean`: `common_roundtrip`, `radio_check_roundtrip`, `addressed_roundtrip`, `emergency_roundtrip`, `aloha_roundtrip`, `ahoy_roundtrip`, `ack_roundtrip`, `cdef_roundtrip`, `field_range`; `run_fec.sh` kinds `csbk_*` |
| `T3-PDU` | `lean/DmrFec/T3Pdu.lean` executable examples; `run_fec.sh` kinds `t3_csbk_*`, `t3_cdef_*`, `t3_sys_*`, `t3_crc_*`, `t3_udth_*`, `t3_udt_*` |
| `CALL-RX` | `tla/CallRx.tla` with `CallRxControl.cfg`, `CallRxHandoff.cfg`, timer/admission/monitor configs, and the named loss/fixed configs |
| `CALL-TX` | `tla/CallTx.tla` with `CallTxControl.cfg`, `CallTxTot.cfg`, and the named fault/fixed configs; late-entry configs use the same module |
| `TX-LC` | `tla/TxEmbLc.tla` with `TxEmbLc.cfg` and known-answer `TxEmbLcNoLock.cfg` |
| `ACCESS` | `tla/ChanAccess.tla` with `ChanAccessControl.cfg`, `ChanAccessTotControl.cfg`, and named fault/fixed configs |
| `WAKE` | `tla/Wake.tla` with `WakeControl.cfg` and named fault/fixed configs |
| `RC-CEASE` | `tla/RcCease.tla` with `RcCeaseControl.cfg`, `RcCeaseFirst.cfg`, `RcCeaseFixed.cfg` |
| `CNF-RX` | `tla/CnfRx.tla` with `CnfRxClean.cfg` and named loss/fixed configs |
| `CNF-TX` | `tla/CnfData.tla`/`CnfDataWrap.tla` with `CnfData.cfg`, `CnfDataFixed.cfg`, `CnfDataWrap.cfg` |
| `TEXT` | `tla/TextMsg.tla` with `TextMsgRadioControl.cfg`, loss/duplicate/reorder configs, and known-broken configs |
| `SUPP` | `tla/SuppSvc.tla` with `SuppSvcControl.cfg` and named fault/fixed configs |
| `T3-ACCESS` | `tla/T3Access.tla` with `T3AccessControl.cfg` and named fault/fixed configs |
| `T3-SUPL` | `tla/T3Calls.tla` with `T3CallsSuplControl.cfg`, `T3CallsSuplFixed.cfg`, `T3CallsSuplBreak.cfg`; `tla/T3Access.tla` with the `T3AccessUdt*` configs |
| `HOT-NET` | `tla/HotspotNet.tla` with `HotspotNetControl.cfg`, `HotspotNetSfrControl.cfg`, and named fault/fixed configs |
| `HOT-UP` | `tla/HotspotUplink.tla` with `HotspotUplinkSplit.cfg`, `HotspotUplinkTrunk.cfg`, `HotspotUplinkCombined.cfg`, and mutant configs |
| `CHANNEL` | `tla/ChannelState.tla` with `ChannelStateControl.cfg`, `ChannelStateFixed.cfg`, `ChannelStateModem.cfg`, and named mutant configs |
| `PRIVACY` | `lean/DmrFec/Privacy.lean`, the privacy kinds in `run_fec.sh`, and `tla/Privacy.tla` with its control/fixed/known-answer configs |
| `UDP-IP` | `lean/DmrFec/UdpIp.lean`; `run_fec.sh` kinds `udpc_encode`, `udpc_round`, `udpc_path`, and `udpc_decode_observe` |
| `DATA-PDU` | `lean/DmrFec/DataPdu.lean`; `run_fec.sh` kinds `datah_*` and the seven mutants in `mutants/datapdu.tsv` |
| `PACKET` | `lean/DmrFec/DataPdu.lean` packet layouts and `UdpIp.lean` full headers; `run_fec.sh` kinds `pdata_*`; ten mutants in `mutants/pdata.tsv`; existing `CnfData`/`CnfRx` lifecycle configs |
| `DATA-SVC` | `lean/DmrFec/DataPdu.lean` service boundary; `run_fec.sh` kinds `pdata_service_*`; `tla/DataService.tla` control/fixed/known-answer configs; ten mutants in `mutants/data_service.tsv`; two service probes |
| `BS-OUT` | `lean/DmrFec/BsOutbound.lean`, the `bs_*` vectors, and `tla/BsOutbound.tla` with its control/fixed/known-answer configs |
| `T3-CALLS` | `tla/T3Calls.tla` with call and supplementary-service control/fixed/known-answer configs |
| `T3-REST` | `lean/DmrFec/T3Rest.lean`, 1,181 `t3_rest_*` C vectors and eight mutants in `mutants/t3rest.tsv`; `tla/T3Remaining.tla` with control/fixed/known-answer configs |
| `SFR-ROLE` | `tla/StandaloneSfr.tla` with its control, hang, collision, and mutant configs |
| `BS-SFR-REST` | complete `bs_raw_*` and `sfr_*` Lean/C vectors; BS epoch and SFR echo control/fixed/known-answer TLA+ configs; `probes/sfr_echo_collision.c` |
| `MODEM` | `tla/ModemContract.tla` with its control/fixed/known-answer configs; `hrc6000DmrTest`, `hrc7000DmrTest`, `hrc6000BsTest`, `hrc7000BsTest`; and `probes/modem_rc_tap_collision.c` |
| `RADIO-GLUE` | `tla/RadioGlue.tla` with `RadioGlueControl.cfg`, `RadioGlueFixed.cfg`, `RadioGlueKnownAnswer.cfg`, and `probes/t3_stun_pending_access.c` |

## Summary

`Covered` counts only functions directly named by a model or compared by the harness. `Uncovered` is arithmetic, not a
claim that the function needs an ETSI proof: it also includes out-of-scope and low-value code. An area is `REMAINING`
if any uncovered high-value function in it decides an on-air bit or an ETSI state transition.

| Area | Functions | Covered | Uncovered | Status | Governing fact or artifacts |
|---|---:|---:|---:|---|---|
| AMBE air FEC and voice queues | 37 | 0 | 37 | OUT OF SCOPE | AMBE 49-to-72 FEC, vocoder queues, and concealment are DVSI/product behavior; 361-1 6.1 fixes the 216-bit socket and frame order, which the call/air models cover. |
| Link control, FEC, and soft decoding | 102 | 102 | 0 | PROVED | `FEC-GEN`, `FEC-FIELDS`, `FEC-CRC`, `FEC-RC`, `FEC-SOFT`, `LC`, and `CSBK`. |
| Conventional call, privacy, and emergency | 152 | 76 | 76 | PROVED | `LC`, `CALL-RX`, `CALL-TX`, `ACCESS`, `WAKE`, `RC-CEASE`, `SUPP`, `CHANNEL`, and `PRIVACY` cover every ETSI/on-air decision in the area; the remainder is proprietary cipher/key policy or product/UI/audio plumbing. |
| Packet data and application protocols | 280 | 108 | 172 | PROVED | `PACKET` and `DATA-SVC` close the remaining high-value bearer and service decisions. The rest is product application behavior or low-value glue under the dispositions below. |
| BS outbound, SFR, and slot epoch | 89 | 81 | 8 | PROVED | `HOT-NET`, `HOT-UP`, `BS-OUT`, `SFR-ROLE`, and `BS-SFR-REST`; eight product configuration/lifecycle names are LOW VALUE. |
| Tier III | 170 | 115 | 55 | PROVED | `T3-PDU`, `T3-ACCESS`, `T3-CALLS`, `T3-SUPL`, and `T3-REST` cover every high-value core function; the balance is manufacturer-specific or thin product/helper code classified below. |
| Hotspot and MMDVM | 166 | 40 | 126 | PROVED | `HOT-FRAME`, `TRELLIS`, `HOT-NET`, `HOT-UP`, and `BS-OUT` cover every high-value air-bit and ETSI-transition path. The remaining names are MMDVM/vendor protocol, physical clock actuation, or lifecycle/queue wrappers with no independent ETSI decision. |
| Radio DMR glue | 99 | 60 | 39 | PROVED | `CHANNEL`, `SFR-ROLE`, and `RADIO-GLUE`; the remaining 39 functions are product selection/lifecycle or low-value UI, persistence, formatting and application handoff. |
| Modem DMR engines | 236 | 101 | 135 | PROVED | `TX-LC`, `MODEM`, `FEC-FIELDS`, and `BS-OUT` cover every high-value air/state decision in the slot and BS engines; SFR role semantics are counted in their own area, and the remainder is hardware-only register/bus/RF work or low-value lifecycle, diagnostics, and accessors. |
| **Total** | **1,331** | **683** | **648** |  |  |

The total includes all 170 Tier III names in the function map. Local helpers are functions too; a public caller's proof
does not make them disappear from the denominator.

## Scope dispositions

These dispositions apply only to the named kinds. A mixed function-map row stays `REMAINING` when any member decides
an on-air bit or ETSI state transition.

| Status | Function groups | Reason |
|---|---|---|
| OUT OF SCOPE | MMDVM/hotspot host framing, commands, extensions, and host detection | The MMDVM serial protocol is not ETSI TS 102 361. The DMR bursts it carries are covered under hotspot, BS outbound, FEC, and call areas. |
| OUT OF SCOPE | Split ALIGN snap/slew, modem clock callbacks, RF keying, and driver FIFO timing | ETSI fixes the 30 ms slot relationship, which `HOT-NET`/`BS-OUT` model at the normalized slot boundary; RadioFoundry's vendor clock-discipline protocol and physical timing require hardware measurement. |
| OUT OF SCOPE | LRRP, ARS, zone share, Ethernet/IP gateway, and application queue semantics | These are application payloads or product services. Only their TS 102 361-3 bearer fields and state are in scope. |
| OUT OF SCOPE | AMBE codec FEC, vocoder queues, and concealment | The 49-to-72 AMBE format is a DVSI format. TS 102 361-1 6.1 specifies the DMR voice socket and ordering, not the codec FEC. |
| OUT OF SCOPE | Modem register/bus sequences, RF switching, and undocumented chip reports | These are hardware contracts. Formal DMR scope begins at the normalized `hal_dmr_modem` event contract in `MODEM`; any driver logic that chooses an air bit or ETSI transition remains in scope. |
| OUT OF SCOPE | TS 102 361-2 wide-area timing and TS 102 361-4 facilities absent from RadioFoundry | The scope is existing RadioFoundry code. No model is required for an unimplemented optional feature unless implemented code depends on it. |
| OUT OF SCOPE | Partitioned All-MS/All-talkgroup addressing | RadioFoundry implements the non-partitioned Annex A scheme; partitioned All-ID addressing is not selected or implemented. |
| OUT OF SCOPE | Proprietary privacy transforms, key/cipher lifecycle, and the clear Talker Alias/GPS policy | ETSI specifies PI transport and privacy indication, which `PRIVACY` covers. Cipher formats, key management, and the owner's clear-metadata policy are not ETSI requirements. |
| OUT OF SCOPE | Radio target selection, position sources, in-band tones, SFR role lifecycle, and application delivery | These choose product content or ownership before/after the DMR bearer. `CHANNEL`, `LC`, `PRIVACY`, `SFR-ROLE`, and `RADIO-GLUE` cover the resulting ETSI channel, fields and transitions. |
| LOW VALUE | UI/view updates, statistics/counters, printing/diagnostics, pure getters/setters, formatting, and configuration/persistence glue with no air-interface effect | These do not choose an on-air bit or an ETSI state transition. |
| LOW VALUE | Conventional-call audio concealment/dual-path repair, SFR copy selection, GPS display range, emergency-key lifecycle, and queue/accessor helpers | These are product audio/UI/control plumbing; the LC, PI, emergency indication, bearer order, and public state transitions they feed are covered separately. |
| LOW VALUE | Hotspot ISR queues, role/session lifecycle, host replies/status, and buffer bookkeeping | These transport or account for an already-classified burst; the named `HOT-NET`/`HOT-UP` transitions decide whether and where an ETSI burst is emitted. |
| OUT OF SCOPE | Tier III FID 0x08 absolute packet-data channel definition | `t3_fid08_pd_cdef_parse` is explicitly manufacturer-specific; ETSI defines the MBC envelope, already covered by `T3-PDU`, but not this FID body. |
| LOW VALUE | Tier III tune/send queue glue, screen diagnostics, BCD display formatting, PRNG/accessors, and thin API validation or PDU-construction wrappers | Their independently meaningful fields and transitions are covered by `T3-PDU`/`T3-REST`; the remaining functions add no separate ETSI choice. |

### Chip-decoded receive blocks

The HR_C7000 decodes received rate 3/4 and rate 1 data blocks itself; `rx_burst` copies the chip's 18 or 24
bytes from RX RAM (`drivers/modem/hrc7000/hrc7000_dmr.c`). `TRELLIS` and `HOT-FRAME` prove the CPU decoders, not
the chip's, so this path is OUT OF SCOPE for the formal models. On 2026-12-07 a DM-36 bench capture showed the RX RAM
copy ending every rate 3/4 block with the tribit `111` and rate 1 blocks corrupted, while rate 1/2 was exact; a HackRF
decode of the sender's transmissions is clean (Viterbi distance 0, CRCs pass): the DM-36 receives wrong bits at the burst
edges when the sender is about 330 Hz off (DMR receive runs with AFC off on this radio), and rate 3/4 and rate 1 have
too little margin. Moving the sender 330 Hz down delivered 2 of 3. A receiver issue, not an encoding fault.
Bead rf-cmh.40 tracks the fix (decode those rates on the CPU with the proved decoders); its failing host test is
recorded in Findings when it lands.

## Remaining high-value rows

| Area | Remaining high-value function groups | Governing clauses |
|---|---|---|
| Tier III | None. `T3-REST` closes the channel-plan, system/auth/backoff, hunt/vote, and service/data lifecycle groups; the remaining names have the dispositions above. | 361-4 6.2-6.7, Annex C-D |

## Function map

Within each row, every name is read as `file:function`. The count is the number of names in that row.

### AMBE air FEC and voice queues

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `core/dmr/ambe/ambeFec.c` | `golay23Parity`, `ambeGolay23Encode`, `ambeGolay24Encode`, `golaySearch`, `ambeGolay23Decode`, `ambeGolay24Decode`, `ambeC1Mask`, `ambeAirBitOfSeq`, `ambeInterleave`, `ambeDeinterleave`, `packBits`, `unpackBits`, `ambeFecEncode`, `ambeFecDecode`, `ambeBurstSplit`, `ambeBurstJoin`, `ambeFullBurstSplit`, `ambeFullBurstJoin` | 18 | 361-1 6.1 only defines the 216-bit vocoder socket and frame order; AMBE 49-to-72 coding is Codec | No |
| `core/dmr/ambe/ambeFec.c` | `fullBurstPos` | 1 | Implemented AMBE full-burst bit placement; Codec | No |
| `core/dmr/ambe/ambeVoice.c` | `ensure_streaming`, `rx_push`, `sink_begin`, `sink_frame`, `sink_lost`, `sink_end`, `source_begin`, `source_next`, `source_end`, `source_busy`, `decode`, `conceal`, `rx_block`, `tx_block`, `ambeVoiceAudioBlock`, `ambeVoiceInit`, `ambeVoiceStop`, `ambeVoiceStart` | 18 | 361-1 5.1.2, 6.1; concealment and queue policy are Product | No |

### Link control, FEC, and soft decoding

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `core/dmr/call/dmr_lc.c` | `dmr_lc_pack`, `dmr_lc_unpack` | 2 | 361-1 7.1, 9.3.10; 361-2 7.1/7.2 | Yes: `LC` |
| `core/dmr/call/dmr_lc.c` | `gf_mul`, `gf_pow`, `gf_inv`, `dmr_rs129_parity`, `dmr_lc_encode_full`, `dmr_lc_decode_full`, `dmr_crc_ccitt`, `dmr_crc16_append`, `dmr_csbk_bs_activation` | 9 | 361-1 B.3.6-B.3.8, B.3.12; 361-1 G.2 / 361-2 5.1.1 | Yes: `FEC-GEN`, `FEC-CRC`, `CSBK` |
| `core/dmr/call/dmr_lc.c` | `matrix_to_air`, `dmr_emb_lc_checksum`, `row_data_bits`, `dmr_emb_lc_encode_bits`, `dmr_emb_lc_encode`, `dmr_emb_lc_decode_bits`, `dmr_emb_rx_reset`, `dmr_emb_rx_push` | 8 | 361-1 B.2.1, B.3.11; reassembly is Product robustness | Yes: `FEC-FIELDS`; `dmr_emb_rx_push` also `EmbRx.cfg`/`EmbRxFixed.cfg` |
| `core/dmr/call/dmr_lc.c` | `dmr_emb_lcss` | 1 | 361-1 9.3.3, table 9.20 | Yes: `FEC-SOFT` kind `lcss_seq` |
| `core/dmr/call/dmr_lc.c` | `stream_bits`, `ta_char`, `ta_render`, `dmr_ta_push`, `dmr_ta_encode` | 5 | 361-2 5.4.3, 7.1.1.3-7.1.1.5, 7.2.18-7.2.19 | Yes: `LC` |
| `core/dmr/call/dmr_lc.c` | `gps_to_field`, `gps_from_field`, `dmr_gps_encode`, `dmr_gps_decode`, `dmr_gps_err_code`, `dmr_gps_err_m` | 6 | 361-2 7.1.1.3, 7.2.15-7.2.17 | Yes: `LC` |
| `core/dmr/fec/dmrCach.c` | `poly_parity`, `dmrCachTactEncode`, `dmrCachInterleave`, `h1712`, `dmrCachHamming1712Encode`, `dmrCachHamming1712Correct`, `crc8_bits`, `dmrShortLcCrc8`, `matrix_to_rows`, `dmrShortLcEncode` | 10 | 361-1 B.2.3, B.3.5, B.3.7, B.4.1 | Yes: `FEC-GEN`, `FEC-FIELDS`, `FEC-CRC` |
| `core/dmr/fec/dmrCach.c` | `dmrCachTactDecode`, `dmrCachDeinterleave`, `dmrShortLcHash`, `rows_to_matrix`, `dmrShortLcDecode`, `dmrShortLcPack`, `dmrShortLcUnpack` | 7 | 361-1 4.5, 7.1.4, B.2.3, B.4.1 | Yes: `FEC-SOFT` kinds `cach_tact_dec`, `cach_deil`, `slc_hash`, `shortlc_dec`, `shortlc_bad` |
| `core/dmr/fec/dmrFec.c` | `burstBit`, `burstSetBit`, `infoToBurstBit`, `hammingEncode`, `hammingErrorBit`, `hammingCorrect`, `dmrFecHamming15113Encode`, `dmrFecHamming1393Encode`, `dmrFecHamming15113Correct`, `dmrFecHamming1393Correct` | 10 | 361-1 B.1.1, B.3.2-B.3.5 | Yes: `FEC-GEN` and decoder contracts |
| `core/dmr/fec/dmrFec.c` | `matrixIndex`, `interleave`, `payloadToMatrix`, `getRow`, `putRow`, `getColumn`, `putColumn`, `dmrFecBptcEncode`, `dmrFecBptcEncodeR`, `dmrFecBptcDecodeRows`, `dmrFecBptcDecode` | 11 | 361-1 B.1.1 | Yes: `FEC-FIELDS` and decoder contracts |
| `core/dmr/fec/dmrFec.c` | `dmrFecBptcDecodeR` | 1 | 361-1 B.1.1 reserved-bit variant | Yes: `FEC-SOFT` kind `bptc_dec_r` and soft/hard sweeps |
| `core/dmr/fec/dmrFec.c` | `golay23Parity`, `popcount32`, `dmrFecGolay2087Encode`, `dmrFecGolay2087Decode`, `qr17Parity`, `dmrFecQr1676Encode`, `dmrFecQr1676Decode` | 7 | 361-1 B.3.1, B.3.2 | Yes: `FEC-GEN` |
| `core/dmr/fec/dmrFec.c` | `dmrFecEmbEncode`, `dmrFecSlotTypeEncode` | 2 | 361-1 9.1.2, 9.1.3 | Yes: `FEC-FIELDS` |
| `core/dmr/fec/dmrFec.c` | `dmrFecEmbDecode`, `dmrFecSlotTypeDecode` | 2 | 361-1 9.1.2, 9.1.3 | Yes: `FEC-SOFT` kinds `emb_dec`, `slot_dec` |
| `core/dmr/fec/dmrFec.c` | `rcCrc7`, `dmrFecRcInfo`, `dmrFecRcInfoDecode`, `dmrFecRcEncode`, `dmrFecRcDecode` | 5 | 361-1 6.4, 9.1.5, B.2.2.2, B.3.13 | Yes: `FEC-CRC`, `FEC-RC` |
| `core/dmr/fec/dmrFec.c` | `dmrFecPrivacyField`, `dmrFecRcField`, `dmrFecRcFromField` | 3 | 361-1 6.4.2, 9.1.2; late-entry privacy field is implemented code | Yes: `FEC-SOFT` kinds `privacy_field`, `rc_field`, `rc_field_dec` |
| `core/dmr/fec/dmrSoftBptc.c` | `log2q`, `siso`, `hard`, `tryHard` | 4 | 361-1 B.1.1 code; soft decision policy is Product | Yes: `FEC-SOFT` fixed-seed sweeps |
| `core/dmr/fec/dmrSoftBptc.c` | `dmrSoftBptcDecode` | 1 | 361-1 B.1.1 soft-decision product-code decode | Yes: `FEC-SOFT` fixed-seed sweeps |
| `core/dmr/fec/dmrSoftComb.c` | `hardBurst`, `hardDistance`, `score`, `dmrSoftCombInit`, `dmrSoftCombTake`, `dmrSoftHoldSet` | 6 | 361-1 B.1.1/B.2.4 code; combining/hold policy is Product | Yes: `FEC-SOFT`; output is unverified, callers keep the chip CRC verdict, and downstream CRC gates use |
| `core/dmr/fec/dmrSoftComb.c` | `dmrSoftCombStage`, `join` | 2 | 361-1 B.1.1/B.2.4 soft-burst combining | Yes: `FEC-SOFT` fixed-seed two-copy sweeps |

### Conventional call, privacy, and emergency

`CALL-RX` uses the non-partitioned scheme in TS 102 361-1 V2.7.1 Annex A: `0xFFFFFF` addresses every MS, and
`0xFFFFF0` through `0xFFFFFE` remain ordinary configured IDs. Partitioned addressing is not implemented and is out
of scope.

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `core/dmr/call/dmr_call.c` | `on_event`, `rx_end`, `rx_lc`, `rx_late_entry`, `rx_embedded`, `rx_header_lc`, `cc_other`, `rx_burst`, `tx_terminate`, `tx_deny`, `repeater_up`, `voice_channel_busy`, `tx_put`, `tx_superframe_lc`, `tx_tail_hold`, `tx_fill`, `tx_start_voice`, `tx_wakeup`, `tx_rewake`, `tx_access`, `data_end`, `tx_start_data`, `tx_ptt_pressed`, `tx_ptt_released`, `tx_finished`, `tx_poll`, `rc_heard`, `handle_event`, `dmr_call_configure`, `dmr_call_ptt`, `dmr_call_poll`, `dmr_call_channel_clear`, `dmr_call_data_tx` | 33 | 361-1 5.1.2, 5.2, 6.4, 7.1.3; 361-2 5.1, 5.2, 6.1, 6.3 | Yes: `CALL-RX`, `CALL-TX`, `ACCESS`, `WAKE`, `RC-CEASE`, `CHANNEL` |
| `core/dmr/call/dmr_call.c` | `group_listened`, `own_echo`, `rx_accept`, `rx_recheck`, `modem_config`, `modem_apply`, `dmr_call_start`, `dmr_call_stop` | 8 | 361-1 Annex A, 5.1.4; 361-2 5.2-5.3; monitor/start-stop policy is Product | Yes: `CALL-RX`, `CHANNEL` |
| `core/dmr/call/dmr_call.c` | `dmo_timing`, `rx_resuming`, `crypt_advance`, `crypt_rx`, `rx_play`, `frames_bad`, `dual_drain`, `dual_flush`, `dual_take`, `dual_other`, `rx_voice`, `rx_pi_header`, `tx_pi_header`, `tx_data_fill`, `view_update`, `sink_lost`, `source_end` | 17 | Same call clauses; PI header 361-1 7.1.2; dual-path and display policy are Product | Partial, 8 covered: `dmo_timing` by `WAKE`; `rx_resuming`, `crypt_advance`, `crypt_rx`, `rx_play`, `rx_voice`, `rx_pi_header`, `tx_pi_header` by `PRIVACY`. LOW VALUE: the rest is dual-path audio repair, prebuilt-burst queueing, UI, or sink/source plumbing. |
| `core/dmr/call/dmr_call.c` | `lock_slot`, `modem_cc_filter` | 2 | 361-1 5.1.4 logical-channel selection; monitor filter policy is Product | Yes: `CHANNEL` |
| `core/dmr/call/dmr_call.c` | `reply_running`, `effective_target`, `set_reply`, `sfr_user`, `sfr_both`, `sfr_dualpath_rx`, `cc_known`, `ts_known`, `tx_sync`, `transmitting`, `tx_waiting`, `evq_reset`, `le_reset`, `dual_pop`, `pi_mi`, `tx_inflight`, `dmr_call_set_wake`, `data_receiving`, `dmr_call_set_tx_listen`, `dmr_call_set_tx_gps`, `dmr_call_reply_cancel` | 21 | Same call clauses; state predicates, late-entry queues, PI state, and modem controls | Partial, 7 covered: `reply_running`, `effective_target`, `set_reply`, `cc_known`, `ts_known`, `le_reset` by `CALL-RX`; `tx_inflight` by `CALL-TX`. LOW VALUE: the rest is product SFR routing, enum predicates, parsing/accessors, or setters around covered transitions. |
| `core/dmr/call/dmr_call.c` | `elapsed`, `before`, `same_target`, `fade_ms`, `reply_window_s`, `sfr_direct`, `dmr_call_init`, `dmr_call_short_lc`, `dmr_call_tick_at` | 9 | Same call clauses; protocol timers, target matching, SFR choice, Short LC input, and state-machine tick | Partial, 4 covered: `elapsed`, `before`, `fade_ms`, `reply_window_s` by `CALL-RX` and its timer known answers. LOW VALUE: the rest is equality, product SFR selection, initialization, or diagnostic access. |
| `core/dmr/call/dmr_lc.c` | `dmr_lc_is_voice` | 1 | 361-1 7.1/9.3.11 Full-LC layout; 361-2 7.1.1.1-7.1.1.2 voice FLCOs | Yes: `LC` kind `lc_is_voice`, all 256 first octets |
| `core/dmr/call/dmr_lc.c` | `gps_cos`, `gps_sqrt`, `gps_bearing`, `gps_float`, `dmr_gps_range` | 5 | 361-2 7.2.15-7.2.17 GPS decode and range/bearing calculation | LOW VALUE: UI range/bearing math does not encode a GPS LC or select an ETSI state. |
| `core/dmr/dmrAes.c` | `xtime`, `aes256Init`, `aes256Encrypt`, `dmrAesMiNext`, `dmrAesIv`, `dmrAesBurstKeystream`, `dmrAesApplyBurst`, `txLateEntry`, `dmrAesStateInit`, `dmrAesSetTx`, `dmrAesTxKey`, `use_key`, `dmrAesSeqInit`, `dmrAesSeqStart`, `dmrAesSeqAdvance`, `dmrAesSeqSettle`, `dmrAesSeqSeed`, `dmrAesSeqReserve`, `dmrAesNewMi`, `dmrAesFindKey`, `dmrAesCallHook` | 21 | 361-1 7.1.2 defines PI transport; AES/MI/keystream behavior is implemented code outside the supplied ETSI algorithm definitions | Partial, 6 covered by `PRIVACY`: `aes256Init`, `aes256Encrypt`, `dmrAesMiNext`, `dmrAesIv`, `dmrAesBurstKeystream`, `dmrAesApplyBurst`. OUT OF SCOPE: the remaining proprietary AES key/sequence policy is not defined by the supplied ETSI texts. |
| `core/dmr/dmrAes.c` | `dmrAesWipe`, `dmrAesSeqReserved`, `dmrAesSeqDropPending`, `dmrAesClearKeys`, `dmrAesSetKey` | 5 | PI/key lifecycle supporting 361-1 7.1.2; cipher/key policy is implemented code | OUT OF SCOPE: proprietary key storage and lifecycle are not defined by the supplied ETSI texts. |
| `core/dmr/dmrPrivacy.c` | `dmrPrivacyServiceOptions`, `dmrPrivacyFID`, `dmrPrivacyLCIsPrivate`, `golay23`, `c1Scramble`, `dmrPrivacyAmbeEncode`, `dmrPrivacyAmbeExtract`, `frameIsClearForAnytone`, `motorolaVoiceFrame`, `anytoneVoiceFrame`, `motorolaData`, `dmrPrivacyDataCrypt`, `dmrPrivacyApplyBurst`, `dmrPrivacyCallHook`, `dataCrypt`, `dmrPrivacyDataConfig`, `dmrPrivacyKeyIsValid` | 17 | 361-2 7.2.1 privacy indication; proprietary basic-privacy transforms are implemented code | Partial, 1 covered: `dmrPrivacyApplyBurst` by `PRIVACY`. OUT OF SCOPE: the remaining proprietary basic-privacy formats and key policy are not defined by ETSI. |
| `core/dmr/dmrPrivacy.c` | `parity`, `bitsToWord`, `wordToBits`, `interleaveIndex` | 4 | Implemented basic-privacy transform helpers outside the supplied ETSI algorithm definitions | OUT OF SCOPE: proprietary basic-privacy transform helpers are not defined by ETSI. |
| `core/dmr/dmr_emergency.c` | `set_state`, `stop`, `begin_call`, `start`, `dmr_emergency_tick`, `dmr_emergency_heard` | 6 | 361-2 7.2.1 emergency voice option; alarm exchange is Product | Yes: `SUPP` |
| `core/dmr/dmr_emergency.c` | `dmr_emergency_start`, `dmr_emergency_cancel`, `dmr_emergency_dismiss` | 3 | Product emergency-key/hot-mic lifecycle | LOW VALUE: local key/cancel/dismiss controls do not change the emergency service-option bit or alarm PDU. |

### Packet data and application protocols

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `core/dmr/dmrData.c` | `dmrDataIdAddress`, `dmrDataPeripheralAddress`, `dmrDataIpIsId` | 3 | 361-3 5.1.1, 7.2 | Yes: `UDP-IP`, `PACKET` |
| `core/dmr/dmrData.c` | `dmrDataCRC32`, `crc16`, `addCRC16`, `checkCRC16`, `dmrDataCheckCRC16` | 5 | 361-1 B.3.8, B.3.9, B.3.12 | Yes: `FEC-CRC`, `T3-PDU` |
| `core/dmr/dmrData.c` | `txEncrypts`, `dmrDataSetPrivacy`, `isPrivacyHeader`, `parsePrivacyHeader`, `dmrDataPrivacyEncrypted`, `dmrDataPrivacyAllows`, `txPrivacy`, `rxDecrypt`, `dmrDataPrivacyBursts` | 9 | 361-1 9.2.9 P_HEAD transport; cipher policy is implemented code | Yes for P_HEAD placement/count/receive handoff: `PACKET`; cipher semantics are OUT OF SCOPE |
| `core/dmr/dmrData.c` | `dmrDataBuildCSBK`, `dmrDataRadioCheckKind`, `dmrDataBuildRadioCheck`, `dmrDataRadioCheckDst`, `dmrDataBuildCSBKAnswer` | 5 | 361-1 7.2, B.3.12; conventional supplementary exchange is Product | Yes: `CSBK`, `SUPP` |
| `core/dmr/dmrData.c` | `crc9Mask`, `dmrDataBuildPacket`, `dmrDataBuildResponse`, `dmrDataBuildResponseAck`, `dmrDataBuildConfirmed`, `dmrDataCRC9` | 6 | 361-1 8.2, 9.2, B.3.9-B.3.12 | Yes: `FEC-CRC` |
| `core/dmr/dmrData.c` | `dmrDataBlockLength`, `blocksFor`, `fullUDPLength`, `dmrDataBuildPreambles`, `dmrDataPacketBursts`, `dmrDataBuildUDTLocation`, `dmrDataConfirmedBlockData`, `dmrDataConfirmedBlocks` | 8 | 361-1 8.2, 9.2; 361-3 5.3-5.4; 361-4 6.5 | Yes: `PACKET`, `UDP-IP`, `DATA-PDU` |
| `core/dmr/dmrData.c` | `onesComplementSum`, `ipHeader`, `ipTtl`, `udpcPortId`, `isAppPort`, `dmrDataUdpCompress`, `dmrDataCompressUDPHeader`, `addressIds`, `encodeUDP`, `dmrDataEncodeIP` | 10 | 361-3 5.6, 7.1-7.2 | Yes: `UDP-IP`, `PACKET` |
| `core/dmr/dmrData.c` | `dmrDataNextIpId`, `dmrDataBuildIP`, `dmrDataBuildUDP` | 3 | 361-3 5.3-5.6 | Yes: `PACKET` |
| `core/dmr/dmrData.c` | `dmrDataBuildEtsiText` | 1 | 361-1 9.2.12; 361-3 6 | Yes: `run_fec.sh` kind `crc32_text` |
| `core/dmr/dmrData.c` | `crcCCITT`, `tmsText`, `tmsUdp`, `dmrDataBuildTMS`, `dmrDataTMSUDP`, `tmsAck`, `dmrDataBuildTMSAck`, `dmrDataTMSAckUDP`, `dmrDataLatin1ToUtf16BE`, `dmrDataIPTextUDP`, `dmrDataBuildIPText`, `decodeUTF16`, `decodeUTF8`, `decode7bit`, `dmrDataDecodeEtsiText`, `dmrDataDecodeUdtText`, `dmrDataDecodeIPText` | 17 | 361-1 9.2.12-9.2.14; 361-3 5.7, 6; TMS is Product | LOW VALUE / OUT OF SCOPE: application text codecs do not choose bearer framing or state; bounded decode is local trust-boundary handling |
| `core/dmr/dmrData.c` | `confirmedHeader`, `confirmedFinish`, `confirmedBlock`, `dmrDataRxRetryFlags`, `dmrDataRxConfirmedEnd`, `dmrDataRxBurst` | 6 | 361-1 8.2.2.2, 9.2; 361-3 5.4 | Yes: `CNF-RX` |
| `core/dmr/dmrData.c` | `dmrDataRxReset`, `cnfAll`, `dmrDataRxConfirmedActive`, `parseHeader`, `compressedPort`, `isWellKnownPort`, `dmrDataGetIP`, `dmrDataGetUDP`, `dmrDataDecodeTMS` | 9 | 361-1 8.2, 9.2; 361-3 5.3-5.7 | Partial, 8 covered by `CNF-RX`, `UDP-IP`, `DATA-PDU`, `PACKET`; `dmrDataDecodeTMS` is Product |
| `core/dmr/dmrData.c` | `latin1`, `textPut` | 2 | 361-1 9.2.12-9.2.14; 361-3 6 text conversion and bounded output | LOW VALUE: bounded display conversion does not choose bearer framing or state |
| `core/dmr/dmrData.c` | `dmrDataBuildARSRegistration`, `dmrDataBuildARSDeregistration`, `dmrDataDecodeARS`, `dmrDataDecodeARSResponse` | 4 | Product ARS over DMR packet data | OUT OF SCOPE: ARS is a product application payload; its decoders reject truncated fields before access |
| `core/dmr/dmrDataService.c` | `canTransmit`, `dmrDataServiceIsBusy`, `queueTx`, `peerFind`, `nsSet`, `rxDuplicate`, `ipFinish`, `ipTick`, `ipResponse`, `signalTransmit`, `signalFinish`, `signalStart`, `signalTick`, `signalTxDone`, `dmrDataBuildEmergencyAlarm`, `emergencyFinish`, `dmrDataServiceEmergencyAlarmCancel`, `emergencyTick`, `emergencyTxDone`, `dmrDataServiceTick`, `rxResult`, `inboxStore`, `handlePacket`, `signalRunning`, `handleRadioCheck`, `handleCSBK`, `dmrDataServiceRxBurst` | 27 | 361-3 5.3-5.4, 6; 361-1 7.2/9.2; remaining service policy is Product | Yes: `ACCESS`, `CNF-RX`, `CNF-TX`, `SUPP`; `inboxStore` also `TEXT` |
| `core/dmr/dmrDataService.c` | `queueReply`, `sendUDP`, `dmrDataServiceSendUDP`, `udpTick`, `udpTxDone`, `dmrDataServiceSendBursts`, `dmrDataServiceSendShortData`, `terminatorLC`, `ipTransmit`, `ipStart`, `ipDelivered`, `ipStartOwn`, `ipSend`, `dmrDataServiceSendIPDelivery`, `ipPacketBursts`, `dmrDataServiceSendIPChain`, `ipRetry`, `ipTxDone`, `smsEnd`, `smsFinish`, `smsTransmit`, `dmrDataServiceSendSMS`, `dmrDataServiceSendSMSFormat`, `smsTick`, `smsTxDone`, `dmrDataServiceEmergencyAlarm`, `arsSend`, `arsTick`, `lrrpReceived`, `lrrpSend`, `lrrpFindTrigger`, `lrrpHandleRequest`, `lrrpTick`, `takeMailbox`, `txGiveUp`, `dmrDataServiceTxDone`, `isForUs`, `queueReplyEntry`, `handleEmergencyAlarm` | 39 | Same data clauses; ARS/LRRP and mailbox policy are Product | Partial, 17 covered: `terminatorLC`, `ipTransmit`, `ipStart`, `ipRetry`, `ipTxDone` by `PACKET`/`CNF-TX`; `queueReply`, `sendUDP`, `dmrDataServiceSendUDP`, `udpTick`, `udpTxDone`, `dmrDataServiceSendBursts`, `dmrDataServiceSendShortData`, `dmrDataServiceEmergencyAlarm`, `txGiveUp`, `isForUs`, `queueReplyEntry`, `handleEmergencyAlarm` by `DATA-SVC` |
| `core/dmr/dmrDataService.c` | `widenPreambles`, `ipCnfPreambles`, `udpPort`, `dmrDataServiceIpWantConfirmed`, `nsFor`, `ipSource`, `dmrDataServiceSendIP`, `ipTries`, `smsConfirmed`, `smsFormatBuilt`, `arsContext`, `havePosition`, `dmrDataServicePowerOff`, `dmrDataServicePowerOffCanceled`, `groupIsOurs` | 15 | 361-3 5.3-5.7; retry, confirmation, and service-state policy | LOW VALUE / OUT OF SCOPE: configuration, API and application-selection glue; bearer outputs are covered at their builders and state machines |
| `core/dmr/dmrLrrp.c` | `readUintvar`, `skipUfloatvar`, `putUintvar`, `lrrpDecodeRequest`, `finishDocument`, `putRequestId`, `e7Of`, `putPosition`, `lrrpBuildImmediateResponse`, `lrrpBuildTriggeredStartResponse`, `lrrpBuildTriggeredReport`, `lrrpBuildTriggeredStopResponse` | 12 | Product LRRP application protocol | OUT OF SCOPE: LRRP is a product payload; its cursor helpers bound reads to the supplied document length |
| `core/dmr/dmrLrrp.c` | `lrrpDistanceMeters`, `minutesOf`, `lrrpPositionFromE7` | 3 | Product LRRP location and time conversion | OUT OF SCOPE: product payload conversion, no ETSI bearer decision |
| `core/dmr/dmrAirQueue.c` | `alloc`, `airqPutBatch`, `airqCancel`, `finish`, `gather`, `airqTick` | 6 | Product queue ownership, expiry, chain, and retry policy | OUT OF SCOPE: product queue ownership and expiry policy |
| `core/dmr/dmrAirQueue.c` | `nextOf`, `reset`, `airqInit`, `updateDepth`, `airqPut` | 5 | Product queue chain and lifecycle state | OUT OF SCOPE: product queue lifecycle, no ETSI state transition |
| `core/dmr/ipGateway.c` | `checksum`, `pseudoHeaderSum`, `sendIPv4`, `handleARP`, `handleDHCP`, `handleICMP`, `ipGatewayAirLength`, `mayAnswerWithError`, `sendUnreachable`, `fitsAir`, `ipGatewayEthernetIn`, `buildUDP`, `literalDestination`, `deliver`, `ipGatewayDeliverIP`, `ipGatewayDeliverUDP`, `ipGatewayDeliverRaw`, `ipGatewayUdpFromAir`, `deliverLocal`, `ipGatewaySendLocal`, `ipGatewaySendLocalFrom`, `ipGatewayUdpSend` | 22 | 361-3 5.1.1 addressing at the air edge; Ethernet/IP gateway behavior is Product | OUT OF SCOPE: Ethernet, DHCP, ICMP and gateway routing are product behavior; the air bearer is covered by `PACKET` |
| `core/dmr/ipGateway.c` | `putOption`, `putRoute`, `putRoutes`, `setMulticastMac`, `ipGatewaySerialOut`, `ipGatewayDeliverMonitor` | 6 | Product DHCP/routing and gateway delivery behavior | OUT OF SCOPE: product DHCP/routing and monitor output |
| `core/dmr/ipGateway.c` | `broadcastIP`, `idRadioIP`, `ipGatewayHostIP`, `ipGatewayRadioIP`, `isRadioAddress`, `isPeripheralAddress`, `isOffNet` | 7 | 361-3 5.1.1/7.2 address mapping and classification | LOW VALUE: gateway-local classification; CAI address construction on air is covered by `PACKET` |
| `core/dmr/zoneShare.c` | `zsWriterBegin`, `zsWriterContact`, `zsWriterChannel`, `zsWriterModes`, `zsWriterSystem`, `zsWriterEntry`, `zsWriterTags`, `zsWriterTag`, `zsWriterEnd`, `zsParse`, `zsContactAt`, `zsChannelAt`, `zsSystemAt`, `zsEntryAt`, `zsTagAt`, `zsFragmentCount`, `zsFragmentHeader`, `zsBuildFragment`, `zsBuildRequest`, `zsBuildRefusal`, `zsParseMessage`, `zsAssemble` | 22 | Product zone-share serialization, fragmentation, and untrusted parser | OUT OF SCOPE: product payload; parser cursors and assembly sizes are bounded before field access |
| `core/dmr/zoneShare.c` | `putName`, `zsToneValid`, `nameSize`, `zsHeaderSize`, `zsContactSize`, `zsSystemSize`, `zsEntrySize`, `zsTagSize`, `zsChannelSize`, `getName`, `readContact`, `readChannel`, `readSystem`, `readEntry`, `readTag`, `parseModes`, `zsAssemblyReset` | 17 | Product zone-share wire sizing, field parsing, and assembly lifecycle | OUT OF SCOPE: product payload sizing/parsing with explicit buffer and record bounds |
| `core/dmr/zoneShareSvc.c` | `sendDone`, `zone_share_send`, `zone_share_request`, `rateAllows`, `dmrDataServiceZoneShareRx`, `zone_share_tick`, `zone_share_offer`, `zone_share_offer_take`, `zone_share_offer_done` | 9 | Product zone-share service state machine | OUT OF SCOPE: product application lifecycle; DMR UDP bearer is covered by `PACKET` |
| `core/dmr/zoneShareSvc.c` | `udp`, `zone_share_init` | 2 | Product zone-share transport selection and service lifecycle | OUT OF SCOPE: product transport selection and initialization |

### BS outbound, SFR, and slot epoch

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `core/dmr/bsOutbound.c` | `bsOutboundPush`, `bsOutboundNext`, `bsOutboundRawSlot` | 3 | 361-1 4.5, 5.1.1-5.1.2, 7.1.3, 7.3, 9.1 | Yes: `HOT-NET` |
| `core/dmr/bsOutbound.c` | `bsOutboundInit`, `bsOutboundReset`, `bsOutboundDrop`, `bsOutboundSetAt`, `bsOutboundAtMask`, `bsOutboundSetShortLc`, `slc_row`, `make_idle`, `raw_voice`, `raw_data` | 10 | 361-1 4.5, 7.1.3-7.1.4, 7.3/D.2, 9.1 | Yes: `BS-OUT`, `BS-SFR-REST` |
| `core/dmr/bsOutbound.c` | `slot_clear`, `next_s`, `put_sync` | 3 | 361-1 5.1.1, 7.1.3, 7.3/D.2 slot state and synchronization-bit placement | Yes: `BS-OUT`, `BS-SFR-REST` |
| `core/dmr/sfr.c` | `sfrEngineRfBurst`, `sfrEngineNetBurst`, `sfrEngineOutboundSlot`, `sfrUplinkBurst` | 4 | 361-1 5.1.2, 7.1.3, 7.3; 361-2 5.2 | Yes: `HOT-NET`, `HOT-UP` |
| `core/dmr/sfr.c` | `sfrChannelDecode`, `sfrChannelEncode`, `sfrResolveFraming`, `sfrConfigBuild`, `sfrOutboundSync`, `sfrInboundSyncAccepted`, `sfrDedupVoice`, `sfrLateEntryVoice`, `sfrUserRxColorCode`, `sfrEngineInit`, `sfrEngineRfLc`, `sfrEngineNetAbort`, `sfrEngineFlush`, `sfrEngineEndHang`, `sfrEngineSpace`, `sfrUplinkReset`, `sfrUplinkLost`, `sfrDataBurstCrcOk`, `sfrRawClassify`, `sfrRawAmbe`, `sfrLcBurstGuess` | 21 | 361-1 5.1, 7.1, 7.3, 9.1-9.3; SFR policy is Product | Partial, 19 covered: `BS-SFR-REST`, `SFR-ROLE`, `HOT-NET`, `HOT-UP`; `sfrChannelDecode`/`Encode` are LOW VALUE codeplug persistence |
| `core/dmr/sfr.c` | `queuePush`, `queueHas`, `queueDropNet`, `isLcBurst`, `isVoiceCallBurst`, `sfrLcKnown`, `gfMul`, `rs129Ok`, `crc16Ok`, `rawMiddle`, `bitErrors`, `bptcExtract` | 12 | 361-1 5.1, 7.1, 9.1-9.3; inbound validation and queue policy | Yes: `BS-SFR-REST`, `SFR-ROLE`, `HOT-NET` |
| `core/dmr/sfr.c` | `sfrHangMs`, `sfrMmdvmTrigger` | 2 | 361-1 5.1 call hang timing; Product host-trigger policy | Partial, 1 covered: `sfrHangMs` by `BS-SFR-REST`; `sfrMmdvmTrigger` is LOW VALUE mode activation |
| `core/dmr/sfrRunner.c` | `make_tx` | 1 | 361-1 5.1.2, 7.3 | Yes: `HOT-NET` |
| `core/dmr/sfrRunner.c` | `remember_sent`, `remember_queued`, `is_echo`, `sfrRunnerStart`, `sfrRunnerSetBeacon`, `queue_burst`, `fill_gaps`, `next_slot`, `try_key`, `sfrRunnerPoll`, `to_sfr_burst`, `rx_voice_fec`, `rx_burst`, `sfrRunnerEvent`, `sfrRunnerNetBurst` | 15 | 361-1 5.1, 7.3, 9.1; echo, beacon, and queue policy are Product | Partial, 13 covered: `BS-SFR-REST`, `SFR-ROLE`, `HOT-NET`; `sfrRunnerStart` and `SetBeacon` are LOW VALUE lifecycle/configuration |
| `core/dmr/sfrRunner.c` | `hash_payload`, `aired`, `has_placeholder`, `is_lc_type`, `has_crc` | 5 | 361-1 5.1/9.1 burst validation and deduplication policy | Yes: `BS-SFR-REST`, `SFR-ROLE` |
| `core/dmr/sfrRunner.c` | `to_sfr_sync`, `to_family`, `sfrRunnerStop`, `due`, `sfrRunnerSetNoDataHold`, `sfrRunnerNetAbort` | 6 | 361-1 5.1/7.1/9.1 framing conversion, timer, and runner lifecycle | Partial, 3 covered: sync conversion by `BS-SFR-REST`, abort by `HOT-NET`; stop, beacon deadline and the policy setter are LOW VALUE |
| `core/dmr/slotEpoch.c` | `slotEpochSet`, `slotEpochValid`, `slotEpochLabel`, `slotEpochTrack` | 4 | 361-1 5.1.1 slot alignment; split-duplex tracking policy is Product | Yes: `BS-SFR-REST` |
| `core/dmr/slotEpoch.c` | `div_round` | 1 | 361-1 5.1.1 slot-boundary rounding | Yes: `BS-SFR-REST` |
| `core/dmr/slotEpoch.c` | `slotEpochInit`, `slotEpochClear` | 2 | 361-1 5.1.1 slot-epoch lifecycle | Yes: `BS-SFR-REST` |

### Tier III

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `core/dmr/trunk/t3_pdu.c` | `put`, `get`, `flag`, `t3_crc_append`, `t3_crc_ok`, `t3_ack_class`, `is_grant`, `is_ack`, `t3_csbk_parse`, `t3_csbk_build`, `t3_cdef_hz`, `cdef_parse`, `t3_cdef_parse`, `t3_cdef_build`, `t3_sysparms_parse`, `t3_sysparms_build`, `t3_udt_build`, `t3_udt_parse`, `t3_udt_pack`, `t3_udt_crc_ok` | 20 | 361-4 7.1-7.2, Annex B/C; 361-1 B.3.8/B.3.12 | Yes: `T3-PDU`, `CSBK` |
| `core/dmr/trunk/t3_pdu.c` | `t3_fid08_pd_cdef_parse` | 1 | Manufacturer FID 0x08 absolute packet-data grant | OUT OF SCOPE: the FID body is not defined by ETSI |
| `core/dmr/trunk/t3_pdu.c` | `hz_split` | 1 | 361-4 Annex C channel-definition frequency split | Yes: `T3-PDU` CDEF build/round trips |
| `core/dmr/trunk/t3_plan.c` | `t3_sep_hz`, `t3_fixed_lookup`, `t3_learn_add`, `t3_plan_lookup` | 4 | 361-4 Annex C.1.1 | Yes: `T3-REST` |
| `core/dmr/trunk/t3_plan.c` | `t3_learn_clear` | 1 | 361-4 Annex C.1.1 learned-channel-plan lifecycle | Yes: `T3-REST` |
| `core/dmr/trunk/t3_sys.c` | `t3_net_bits`, `t3_site_bits`, `t3_syscode_split`, `t3_syscode_join`, `t3_sys_area`, `t3_response_check`, `t3_authorize`, `t3_mask_match`, `t3_nwait_frames`, `t3_backoff_frames`, `t3_auth_response` | 11 | 361-4 6.2-6.4, tables 6.2-6.5, 6.17 | Yes: `T3-REST` |
| `core/dmr/trunk/t3_ms.c` | `set_reg`, `start_access`, `permitted`, `build_rand`, `ra_window`, `ra_slot`, `registered`, `on_ack`, `on_ahoy`, `confirm`, `on_move`, `on_tscc`, `t3_ms_slot`, `t3_ms_sent`, `t3_ms_poll`, `t3_ms_deregister` | 16 | 361-4 6.2.1, 6.3.3, 6.4.4, 6.4.6 | Yes: `T3-ACCESS` |
| `core/dmr/trunk/t3_ms.c` | `wants_grant`, `follow`, `on_grant`, `ps_wake`, `ps_frame`, `ps_may_sleep`, `t3_ms_asleep`, `return_to_tscc`, `on_payload`, `deliver`, `t3_ms_activity`, `t3_ms_call_burst`, `t3_ms_request`, `t3_ms_end_call`, `t3_ms_can_talk` | 15 | 361-4 6.4.7, 6.6.2-6.6.3 | Partial, 14 covered by `T3-CALLS`/`T3-REST`; `t3_ms_asleep` is a LOW VALUE accessor |
| `core/dmr/trunk/t3_ms.c` | `row_lookup`, `chan_lookup`, `hunt_candidate`, `hunt_next`, `on_mass_reg`, `enter_hunt`, `t3_ms_start`, `t3_ms_stop`, `t3_ms_wants_group`, `t3_ms_is_dgna`, `just_left`, `same_call`, `supl_sender`, `reg_area`, `area_denied`, `reg_list`, `resume_call`, `finish`, `answer`, `on_status`, `on_dial_ask`, `cli_heard`, `on_upload`, `on_supl_ask`, `on_poll`, `on_divert_ask`, `on_ip_ask`, `on_reg_list`, `challenge_tscc`, `on_tscc_auth`, `authorized`, `heard_other`, `heard_fid`, `adj_note`, `vote_better`, `vote_end`, `maybe_vote`, `on_vote`, `t3_ms_level`, `for_call`, `cc_ok`, `dgna_done`, `diverted`, `supl_heard`, `udt_done`, `udt_rx`, `t3_ms_rx`, `t3_ms_slc`, `t3_ms_set_stunned`, `t3_ms_set_killed`, `t3_ms_status`, `t3_ms_sdata`, `t3_ms_pdata`, `t3_ms_pdata_ip`, `t3_ms_sdata_poll`, `t3_ms_request_als`, `t3_ms_als_tx`, `t3_ms_als_over`, `t3_ms_interrupt`, `t3_ms_divert`, `t3_ms_divert_clear`, `t3_ms_data_ready`, `t3_ms_cancel`, `t3_ms_data_done`, `t3_ms_data_heard`, `t3_ms_groups_changed` | 66 | 361-4 6.3-6.6, Annex D | Partial, 44 covered by `T3-CALLS`/`T3-SUPL`/`T3-REST`; remaining thin dispatch, diagnostics, and API wrappers are LOW VALUE after their PDU/state decisions |
| `core/dmr/trunk/t3_ms.c` | `tune`, `send`, `send_udt`, `hunt_count`, `is_allcall`, `is_broadcast`, `is_voice`, `is_call`, `talk_group`, `reg_list_blocks`, `udt_blocks`, `answer_info`, `queue_udt`, `udt_chars`, `t3_dial_gw`, `t3_bcd_text`, `dial_bad`, `t3_dial_pack`, `weak`, `addr24`, `t3_ms_at_tc`, `may_ask`, `respond_call`, `t3_ms_answer_call`, `t3_ms_reject_call`, `t3_ms_other_fid`, `t3_ms_other`, `t3_ms_reg_refused` | 28 | 361-4 6.3-6.6, Annex D; message construction, classification, and service response | Partial, 3 covered: `is_allcall`, `is_broadcast`, `may_ask`; remaining helpers are LOW VALUE after `T3-PDU`/`T3-REST` |
| `core/dmr/trunk/t3_ms.c` | `since`, `before`, `or_default`, `may_send`, `my_id`, `is_me`, `rnd` | 7 | 361-4 6.2-6.6 protocol timers, identity matching, and random-access choice | Partial, 1 covered: `may_send` by `T3-REST`; remaining leaf helpers are LOW VALUE |

### Hotspot and MMDVM

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `core/hotspot/dmrDataFrame.c` | `pointDistance`, `trellisEncode`, `trellisDecode` | 3 | 361-1 B.2.4 | Yes: `TRELLIS` |
| `core/hotspot/dmrDataFrame.c` | `infoBitPosition`, `getInfoBit`, `setInfoBit`, `rate1Encode`, `rate1Decode`, `dmrDataFrameToBurst`, `dmrDataBurstToFrame` | 7 | 361-1 B.1.1, B.2.4, B.2.5 | Yes: `HOT-FRAME` compares the public encode and decode paths at Rate 1/2 and Rate 1; `TRELLIS` supplies Rate 3/4 |
| `core/hotspot/mmdvm.c` | `ack`, `nak`, `dmr_data`, `mmdvm_frame` | 4 | MMDVM host protocol; air payload clauses 361-1 5.1/9.1 | Yes: `HOT-NET` |
| `core/hotspot/mmdvm.c` | `mmdvm_framer_reset`, `mmdvm_framer_byte`, `mmdvm_send`, `get_version`, `get_status`, `set_config`, `set_freq`, `set_mode`, `send_cwid`, `mmdvm_poll` | 10 | Product MMDVM framing/configuration | OUT OF SCOPE: the MMDVM serial protocol is not ETSI; carried DMR bursts are covered by `HOT-NET`, `HOT-UP`, and `HOT-FRAME` |
| `core/hotspot/mmdvm.c` | `mmdvm_init`, `mmdvm_ext_refresh`, `mmdvm_end`, `mmdvm_trial_begin`, `host_like`, `mmdvm_last_frame_ms` | 6 | Product MMDVM extension, trial, host-detection, and inactivity state | OUT OF SCOPE: host/session detection has no ETSI air-interface meaning |
| `core/hotspot/hotspotUplink.c` | `hotspotUplinkBurst` | 1 | 361-1 5.1.2/7.1.3; 361-2 5.2 | Yes: `HOT-UP` |
| `core/hotspot/hotspotUplink.c` | `hotspotUplinkRxPush`, `hotspotUplinkRxPop`, `hotspotUplinkLcIsVoice`, `hotspotUplinkVoiceSeq`, `callClose`, `callOpen`, `hotspotUplinkLost`, `hotspotUplinkData` | 8 | Same air clauses; host loss/close policy is Product | Partial, 5 covered by `HOT-UP`: `hotspotUplinkLcIsVoice`, `callClose`, `callOpen`, `hotspotUplinkLost`, `hotspotUplinkData`; the ISR queue and chip-event sequence adapter are LOW VALUE transport policy |
| `core/hotspot/hotspotUplink.c` | `hotspotUplinkRxReset`, `hotspotUplinkReset` | 2 | Product uplink receive/call lifecycle | Partial, 1 covered: `hotspotUplinkReset` is `HOT-UP`'s initial state; `hotspotUplinkRxReset` is LOW VALUE queue lifecycle |
| `core/hotspot/hotspotData.c` | `headerBlocks`, `hotspotDataQueue`, `hotspotDataTick`, `syncMatches`, `hotspotNetFrameControl` | 5 | 361-1 9.1.1, 9.3; host queue policy is Product | LOW VALUE: host batching and queue policy; `DATA-PDU` and `HOT-NET` cover the carried ETSI PDU and air transition |
| `core/hotspot/hotspot.c` | `note_call`, `frame_to_voice`, `voice_to_frame`, `superframe_start`, `reset_tx`, `reset_uplink`, `push_lc`, `hotspot_net_frame`, `hotspot_net_abort`, `hotspot_net_idle`, `hotspotDataTxStart`, `hotspotDataTxDone`, `end_transmission`, `drop_call`, `feed`, `hotspot_modem_event`, `rf_burst`, `handle_event`, `hotspot_poll`, `hotspot_space` | 20 | 361-1 5.1/7.1/9.1; MMDVM lifecycle is Product | LOW VALUE: orchestration around the directly modeled `HOT-NET`/`HOT-UP` transitions, with no independent air field or ETSI state |
| `core/hotspot/hotspot.c` | `send_frame_cmd`, `send_frame`, `send_lost`, `send_lc_frame_cmd`, `send_lc_frame`, `send_voice_cmd`, `send_voice`, `hotspot_up_voice`, `hotspot_up_lc`, `hotspot_up_data`, `hotspot_up_lost`, `ring_push`, `ring_pop`, `ring_has_terminator`, `queue_item`, `is_data_with_crc` | 16 | 361-1 5.1/7.1/9.1; framing, uplink, and queue state | OUT OF SCOPE / LOW VALUE: MMDVM serialization and local ring bookkeeping; `HOT-UP` covers the close, order, LC owner, and data-anchor decisions |
| `core/hotspot/hotspot.c` | `hotspot_alt_net_frame`, `reset_all`, `hotspot_alt_takeover`, `hotspot_start`, `hotspot_stop`, `hotspot_cwid` | 6 | Product alternate-modem ownership and hotspot lifecycle | LOW VALUE: alternate-modem ownership and session lifecycle do not choose ETSI burst contents |
| `core/hotspot/hotspotSplit.c` | `sched_commit`, `net_burst`, `tx_net_frame`, `tx_sched`, `ext_frame`, `alt_net_frame` | 6 | 361-1 5.1.1-5.1.2, 7.1.3, 9.1 | Yes: `HOT-NET` |
| `core/hotspot/hotspotSplit.c` | `slot_clock`, `grid_phase`, `ts_of_counter`, `phase_now`, `snap_start`, `snap_check`, `align_lost`, `slew_poll`, `slew_start`, `tx_unkey`, `tx_stop_clock`, `tx_start_clock`, `tx_feed`, `sched_expire`, `sched_first_us`, `sched_clear`, `frame_emb`, `tx_short_lc`, `rx_lost`, `rx_voice`, `rx_meta`, `rx_burst`, `rx_poll`, `role_end`, `role_begin` | 25 | 361-1 5.1.1 timing, 7.1.3-7.1.4; split scheduler/control protocol is Product | Partial, 9 covered: `tx_feed` by `BS-OUT`; `ts_of_counter`, `sched_expire`, `frame_emb`, `tx_short_lc`, `rx_lost`, `rx_voice`, `rx_burst`, `rx_poll` by `HOT-NET`/`HOT-UP`. Clock actuation is OUT OF SCOPE; key/role lifecycle and schedule bookkeeping are LOW VALUE |
| `core/hotspot/hotspotSplit.c` | `ack`, `nak`, `reply`, `roles_offered`, `caps`, `align_flags_now`, `flags_now`, `inbound_busy`, `sched_find`, `until_boundary`, `up_cmd`, `rx_reset`, `data_with_crc`, `info_block`, `status_block`, `set_role`, `align`, `split_command`, `ext_owns`, `ext_end`, `ext_version_suffix`, `ext_status_flags`, `ext_space`, `alt_active`, `alt_event_arg`, `alt_transmitting`, `alt_stopped` | 27 | 361-1 5.1.1/9.1; split control protocol and scheduler state | Partial, 2 covered: `sched_find` and `until_boundary` by `HOT-NET`; the remaining vendor command/status/role helpers are OUT OF SCOPE or LOW VALUE |
| `core/hotspot/hotspotSfr.c` | `up_burst`, `alt_net_frame` | 2 | 361-1 5.1.2/7.1.3; 361-2 5.2 | Yes: `HOT-UP`, `HOT-NET` |
| `core/hotspot/hotspotSfr.c` | `build_config`, `up_command`, `up_lost`, `start_runner`, `turn_on`, `turn_off`, `alt_poll`, `alt_event`, `alt_net_abort`, `ext_config_changed` | 10 | SFR/MMDVM lifecycle is Product | LOW VALUE: runner and alternate-modem lifecycle; `HOT-NET`/`HOT-UP` cover the emitted burst transitions |
| `core/hotspot/hotspotSfr.c` | `alt_active`, `alt_transmitting`, `alt_stopped`, `ext_vendor`, `ext_status_extra`, `ext_version_suffix`, `ext_status_flags`, `ext_space` | 8 | Product alternate-modem and extension state | OUT OF SCOPE / LOW VALUE: vendor status and host extension state are not ETSI air behavior |

### Radio DMR glue

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `core/radio/radio_sfr.c` | `radio_sfr_user` | 1 | SFR user role; carried bursts use 361-1 5.1 | Yes: `SFR-ROLE` |
| `core/radio/radio_sfr.c` | `radio_sfr_start`, `radio_sfr_channel`, `on_event`, `radio_sfr_stop`, `radio_sfr_poll` | 5 | SFR runner ownership and view lifecycle are Product | OUT OF SCOPE: they select/observe the product role; `SFR-ROLE` proves the resulting air state |
| `core/radio/radio_sm.c` | `load_channel`, `enter_vfo`, `leave_vfo`, `dmr_load_channel`, `dmr_configure`, `dmr_set_manual`, `dmr_set_timeslot`, `dmr_cc_request`, `mode_request`, `monitor_request` | 10 | 361-1 5.1.4/7.1.1/9.3.1; 361-2 5.2.1.1/7.1.1; UI lifetime is Product | Yes: `CHANNEL` |
| `core/radio/radio_sm.c` | `t3_rx_sleep`, `t3_retune`, `t3_tune`, `t3_send`, `t3_tap`, `t3_monitor`, `t3_begin`, `t3_start`, `t3_leave`, `t3_off`, `t3_channel`, `t3_to_fallback`, `t3_fallback_tick`, `t3_request`, `t3_ptt_down`, `t3_ptt_up`, `t3_als_tick`, `t3_tick` | 18 | 361-4 6.3, 6.4.7, 6.6.2-6.6.3 | Yes: `RADIO-GLUE` |
| `core/radio/radio_sm.c` | `dmr_reconfigure`, `dmr_begin`, `dmr_end` | 3 | 361-1 5.1.4 logical-channel selection; call-engine lifecycle is Product | Yes: `CHANNEL` |
| `core/radio/radio_sm.c` | `dmr_tx_phase`, `dmr_follow`, `dmr_ptt_down`, `data_next`, `data_done`, `data_rx`, `data_deny`, `data_can_send`, `data_send`, `data_t3_start`, `data_t3_fail`, `data_t3_sms`, `data_t3_tick`, `data_tx_start`, `data_channel_clear`, `data_in_rx_group`, `data_tick`, `emergency_tick`, `t3_send_next`, `t3_send_done`, `t3_poll`, `t3_keep_stun`, `t3_keep_kill`, `t3_emergency_tick` | 24 | 361-1 5.1/8.2/9.2; 361-3 5-6; 361-4 6.4-6.6 | Yes: `RADIO-GLUE` |
| `core/radio/radio_sm.c` | `sfr_repeats_now`, `sfr_rpt_begin`, `sfr_rpt_end`, `sfr_rpt_wait`, `dmr_reconfigure_sfr`, `dmr_gps_tx`, `one_shot_start`, `one_shot_end`, `one_shot_follow`, `sig_air_dmr`, `data_position`, `dmr_privacy_request` | 12 | Product SFR ownership, target/position/privacy selection and AMBE tone content | OUT OF SCOPE: `SFR-ROLE`, `LC`, `PRIVACY`, and `RADIO-GLUE` prove the resulting bearer state and fields |
| `core/radio/radio_sm.c` | `split_dmr`, `dmr_publish`, `data_init`, `emergency_init`, `t3_publish`, `t3_sd_inbox` | 6 | Configuration, view and application handoff with no air-interface decision | LOW VALUE |
| `core/radio/radio_sm.c` | `t3_chan_cc`, `t3_send_refused`, `t3_poll_tick`, `t3_stop` | 4 | 361-4 6.3-6.6 channel, send-result and timer decisions | Yes: `RADIO-GLUE` |
| `core/radio/radio_sm.c` | `own_position`, `same_dmr_target`, `data_own_position`, `t3_base_talk_id`, `t3_talk_id`, `t3_dial`, `sfr_rpt_tick` | 7 | Product position/target selection and SFR role lifecycle | OUT OF SCOPE: ETSI begins at the selected address/content and DMR bearer |
| `core/radio/radio_sm.c` | `dmr_deny_reason`, `copy_call`, `data_kv_load`, `data_save_settings`, `t3_count8`, `t3_stun_word`, `t3_deny`, `t3_why_now`, `t3_kv_retry` | 9 | UI reason mapping, view/statistics and persistence/configuration glue | LOW VALUE |

### Modem DMR engines

| File | Functions | Count | Clause | Coverage |
|---|---|---:|---|---|
| `drivers/modem/hrc7000/hrc7000_dmr.c` | `arm`, `tx_tick`, `hrc7000_dmr_set_embedded_lc` | 3 | 361-1 5.1.2/7.1.3 embedded-LC handoff | Yes: `TX-LC` |
| `drivers/modem/hrc7000/hrc7000_dmr.c` | `hrc7000_dmr_decode`, `hrc7000_dmr_send_type`, `hrc7000_dmr_emb_checksum`, `ev_commit`, `chip_rx_restart`, `rx_hold`, `resync_arm`, `rx_resync`, `tx_finish`, `write_tx_ram`, `set_send_sync`, `listen_ctl`, `rc_tap_read`, `track_tc`, `tc_locked`, `aligned_arm`, `lock_tick`, `cach_on_air`, `chip_slot_ts`, `slot_ts`, `rx_tick`, `soft_stage`, `rx_burst`, `push_tick`, `hrc7000_dmr_isr_sys`, `hrc7000_dmr_isr_timeslot`, `hrc7000_dmr_isr_rftx`, `hrc7000_dmr_run`, `hrc7000_dmr_halt`, `hrc7000_dmr_poll`, `hrc7000_dmr_configure`, `hrc7000_dmr_rx_restart`, `hrc7000_dmr_rx_lock_slot`, `hrc7000_dmr_tx_begin`, `hrc7000_dmr_tx_listen`, `hrc7000_dmr_tx_queue`, `hrc7000_dmr_tx_fill`, `hrc7000_dmr_tx_end`, `hrc7000_dmr_tx_abort`, `hrc7000_dmr_set_burst_f` | 40 | 361-1 4.5, 5.1, 6.4, 7.1, 9.1-9.3 | Partial, 20 covered by `MODEM`: decode/send type, TX finish/listen/FIFO/fill/end, RC tap, TC/slot tracking, receive tick/burst/event and burst-F state. The other 20 are OUT OF SCOPE chip register/RF/ISR timing or LOW VALUE lifecycle and diagnostics. |
| `drivers/modem/hrc7000/hrc7000_dmr.c` | `hrc7000_dmr_payload_len`, `ev_simple`, `l2_rx`, `clear_requests`, `set_cc`, `rf_off`, `tap_hash`, `tx_ticking`, `hrc7000_dmr_init`, `hrc7000_dmr_pop` | 10 | 361-1 4.5, 5.1, 7.1, 9.1-9.3; receive classification and engine state | Partial, 4 covered by `MODEM`: `hrc7000_dmr_payload_len`, `tap_hash`, `tx_ticking`, `hrc7000_dmr_pop`. The rest is OUT OF SCOPE register/RF control or LOW VALUE event/lifecycle plumbing. |
| `drivers/modem/hrc7000/hrc7000_dmr.c` | `tick_arg`, `emb_drop` | 2 | 361-1 5.1.1/7.1.3 embedded-LC event timing and drop handling | Partial, 1 covered: `emb_drop` by `MODEM` LC freshness; `tick_arg` is LOW VALUE event metadata. |
| `drivers/modem/hrc_common/hrc6000_dmr.c` | `hrc6000_dmr_chip_rx_restart`, `hrc6000_dmr_set_cc`, `hrc6000_dmr_set_sync`, `hrc6000_dmr_voice`, `hrc6000_dmr_access_reg`, `hrc6000_dmr_decode`, `hrc6000_dmr_reg50`, `isr_done`, `ev_commit`, `push`, `push_tick`, `slc_read`, `txq_flush`, `rx_ctl`, `rmo`, `cach_on_air`, `rx_mode`, `carrier_reset`, `mode_reset`, `set_ctl`, `forget_slots`, `do_restart`, `tx_hold`, `pa_drop`, `write_page2`, `setup_burst`, `tx_finish`, `tx_slot`, `tx_end_check`, `rc_tap_read`, `tx_tick`, `track_tc`, `cc_follow`, `cc_tick_follow`, `rx_evidence`, `note_report`, `voice_sum`, `seq_by_count`, `held_drop`, `lc_src`, `lc_note`, `lc_read`, `lc_fresh`, `lc_in_reception`, `capture_early`, `capture_if_fresh`, `lc_look_again`, `slot_voice_taken`, `slot_lc_busy`, `slot_lc_live`, `slot_lc_open`, `slot_lc_forget`, `lc_is_voice`, `lc_slot_ok`, `lc_slot_set`, `lc_resume_look`, `lc_post_access`, `rc_report`, `soft_stage`, `rx_report`, `tr_begin`, `tr_tick`, `sys_service`, `hrc6000_dmr_isr_tick_port`, `hrc6000_dmr_isr_timeslot`, `hrc6000_dmr_isr_sys`, `hrc6000_dmr_isr_rftx`, `hrc6000_dmr_poll`, `hunt_restart`, `hunt_switch`, `hunt` | 71 | 361-1 4.5, 5.1, 6.4, 7.1, 9.1-9.3 | Partial, 41 covered by `MODEM`: decode/type/event, TX FIFO/setup/drain, RC tap/report, TC/CC tracking, voice sequencing, every LC freshness/slot helper, RX report, voice-read state and timeslot event. The other 30 are OUT OF SCOPE register/bus/RF/chip-report timing or LOW VALUE access, hunt policy and diagnostics. |
| `drivers/modem/hrc_common/hrc6000_dmr.c` | `hrc6000_dmr_enter`, `hrc6000_dmr_payload_len`, `ev_begin`, `cc_any`, `tr_slot_ok`, `tr_slot_other`, `take`, `tr_end`, `frames_good`, `tick_log`, `tick_port_read`, `hrc6000_dmr_reads_voice`, `hrc6000_dmr_init`, `hrc6000_dmr_run`, `hrc6000_dmr_halt`, `hrc6000_dmr_pop`, `hunt_dwell_restart`, `hrc6000_dmr_configure`, `hrc6000_dmr_rx_restart`, `hrc6000_dmr_rx_lock_slot`, `hrc6000_dmr_tx_begin`, `hrc6000_dmr_tx_queue`, `hrc6000_dmr_tx_listen`, `hrc6000_dmr_tx_fill`, `hrc6000_dmr_tx_end`, `hrc6000_dmr_tx_abort`, `hrc6000_dmr_set_embedded_lc`, `hrc6000_dmr_set_cc_filter`, `hrc6000_dmr_tx_last_out` | 29 | 361-1 4.5, 5.1, 7.1, 9.1-9.3; receive/transmit engine lifecycle | Partial, 17 covered by `MODEM`/`TX-LC`: payload/event take/pop, slot qualification, receive end, RX slot lock, TX begin/FIFO/listen/fill/end/abort, embedded LC and CC filter. The other 12 are OUT OF SCOPE chip/bus entry or LOW VALUE lifecycle, AMBE-quality and diagnostics. |
| `drivers/modem/hrc7000/hrc7000_bs.c` | `ts_of`, `txrx_send`, `pa_off`, `hrc7000_bs_start`, `hrc7000_bs_key`, `queue`, `hrc7000_bs_queue`, `hrc7000_bs_queue_at`, `hrc7000_bs_restart`, `hrc7000_bs_release`, `hrc7000_bs_stop`, `write_slot`, `setup`, `boundary`, `hrc7000_bs_isr_timeslot`, `hrc7000_bs_isr_sys`, `hrc7000_bs_isr_rftx`, `hrc7000_bs_poll` | 18 | 361-1 4.5, 5.1.1, 7.1.4, 7.3/D.2, 9.1 | Partial, 8 covered by `MODEM`: `ts_of`, all three queue paths, `write_slot`, `setup`, `boundary`, and the timeslot ISR. The other 10 are OUT OF SCOPE register/RF/clock restart and PA watchdog behavior. |
| `drivers/modem/hrc_common/hrc6000_bs.c` | `raw_mode`, `variant_regs`, `hrc6000_bs_start`, `prime`, `key_pa`, `hrc6000_bs_key`, `queue`, `hrc6000_bs_queue`, `hrc6000_bs_queue_at`, `hrc6000_bs_restart`, `hrc6000_bs_stop`, `hrc6000_bs_slot_clock`, `write_page2`, `setup`, `hrc6000_bs_isr_timeslot`, `hrc6000_bs_isr_sys`, `hrc6000_bs_isr_rftx`, `hrc6000_bs_poll` | 18 | 361-1 4.5, 5.1.1, 7.1.4, 7.3/D.2, 9.1 | Partial, 6 covered by `MODEM`: `prime`, all three queue paths, `setup`, and the timeslot ISR. The other 12 are OUT OF SCOPE register/RF/clock restart and PA watchdog behavior or LOW VALUE mode/accessors. |
| `drivers/modem/hrc6000/sfr_glue/hrcSfr.c` | `sessionStart`, `sessionEnd`, `writeBurst`, `engineInit`, `resync`, `relock`, `writeIdle`, `apply`, `hrcSfrChannelChanged`, `testCallTick`, `hrcSfrTick`, `hrcSfrTimeslotStart`, `hrcSfrTimeslot`, `hrcSfrTxInterrupt`, `hrcSfrRxInterrupt`, `capture`, `captureBurst`, `rxAmbeRecent`, `queueHeard`, `hrcSfrRxBurst`, `txVoiceRemember`, `txVoiceIsOurs`, `infoHash`, `txDataRemember`, `txDataIsOurs`, `capturePending`, `capturePendingStatus`, `hrcSfrUplinkPop`, `hrcSfrRxLc`, `hrcSfrUserVoiceAccept`, `hrcSfrUserRxColorCode`, `hrcSfrUserTxColorCode`, `hrcSfrHotspotConfig`, `hrcSfrHotspotSet`, `hrcSfrHotspotNetBurst`, `hrcSfrHotspotNetAbort`, `hrcSfrRfBusy`, `hrcSfrSpace` | 38 | 361-1 5.1, 7.1, 7.3/D.2, 9.1-9.3; SFR ownership and echo policy are Product | OUT OF SCOPE here: `SFR-ROLE` proves the normalized repeater/user semantics in the BS/SFR area; these functions adapt that contract to undocumented chip interrupts, registers and buses. Hashes, status and capacity accessors are LOW VALUE. |
| `drivers/modem/hrc6000/sfr_glue/hrcSfr.c` | `setMcuCrc`, `rfSwitch`, `ambeHash`, `hrcSfrSendRejected` | 4 | 361-1 5.1/9.1; SFR framing, RF switching, and rejection state | OUT OF SCOPE: no board build links `hrcSfr.c` (retired glue; `sfrRunner.c` is the live path, whose hash echo check is a recorded finding). |
| `drivers/modem/hrc6000/sfr_glue/hrcSfr.c` | `slotCtl`, `ccWrite` | 2 | 361-1 4.5/5.1 slot and color-code modem control | OUT OF SCOPE chip register writes; `MODEM` proves the normalized slot/CC state they implement. |
| `drivers/modem/hrc7000/hrc7000_cach.c` | `hrc7000_dmr_short_lc` | 1 | 361-1 4.5, 7.1.4, B.2.3 | Yes: `FEC-FIELDS` bit-exact Short LC/CACH model and `hrc7000DmrTest` host probe. |

## Findings

The test locations are from each finding's red test commit, so they remain stable even when later changes move the
current file. Every finding has a failing host test.

| Finding | Clause or governing rule | Counterexample artifact | Failing host test | Fix branch and commits |
|---|---|---|---|---|
| Tier III grant match | 361-4 6.6.1.5.1, 6.6.2.2.x | [`T3CallsControl.cfg`](tla/T3CallsControl.cfg) | `tests/host/t3AccessTest.c:779` at `fc7c8dfc4`; 1 failure in 8,690 checks | `fix/dmr-t3-grant-match`: test `fc7c8dfc4`, fix `2a165b617` |
| Tier III stun blocks pending user TX | 361-4 6.4.9.0 | [`T3CallsSuplControl.cfg`](tla/T3CallsSuplControl.cfg), [`RadioGlueControl.cfg`](tla/RadioGlueControl.cfg), [`t3_stun_pending_access.c`](probes/t3_stun_pending_access.c) | `tests/host/t3AccessTest.c:1325,1327` at `a898300ea` | `fix/dmr-t3-grant-match`: test `a898300ea`, fix `aa4a10ba8` |
| SFR embedded LC owner | 361-1 7.1.3.0; 361-2 5.1.1.2 | [`StandaloneSfrCollision.cfg`](tla/StandaloneSfrCollision.cfg), [`sfr_repeater_deviations.c`](probes/sfr_repeater_deviations.c) | `tests/host/sfrTest.c:264` at `063882e2a` (`testEngineEmbeddedOwner`) | `fix/dmr-sfr-hang-and-owner`: test `063882e2a`, fix `f05834e84` |
| SFR hang uses Idle instead of Terminator-with-LC | 361-2 5.1.1.3; 361-1 G.2.2 | [`StandaloneSfrHang.cfg`](tla/StandaloneSfrHang.cfg), [`sfr_repeater_deviations.c`](probes/sfr_repeater_deviations.c) | `tests/host/hotspotSfrTest.c:434` at `971317b90` (fails before the fix) | `fix/dmr-sfr-hang-terminator` (PR #1577): test `971317b90`, fix `3d8741187`; owner chose the ETSI behavior 2026-12-07 |
| Data response at Rate 3/4 accepted | 361-1 8.2.2.3, 9.2.5 | [`response_rate34.c`](probes/response_rate34.c), `DATA-PDU` bad-response vector | `tests/host/dmrDataTest.c:560` at `b5ca0a68f` | `fix/dmr-response-rate`: test `b5ca0a68f`, fix `8b8aacfba` |
| Blocks of one unconfirmed packet changed coding rate and were accepted | 361-3 5.3.0 | [`unconfirmed_mixed_rate.c`](probes/unconfirmed_mixed_rate.c), `PACKET` mixed-rate vector | `tests/host/dmrDataTest.c:571` fails before the fix (`fix/dmr-response-rate` 084a2bc0e) | `fix/dmr-response-rate` ce670d0c9 |
| Distinct voice burst with the echo's FNV hash is discarded | 361-1 5.1.4.2 | [`sfr_echo_collision.c`](probes/sfr_echo_collision.c) | `tests/host/sfrTest.c:350` fails before the fix (`fix/dmr-sfr-hang-and-owner` 330f6d665) | `fix/dmr-sfr-hang-and-owner` 7d32fccb4 |
| Split-duplex graceful stop drops modem-queued tail | 361-1 4.5, 5.1.2.3; 361-2 5.1.1.2, 5.2.1.1 | [`BsOutboundControl.cfg`](tla/BsOutboundControl.cfg) | `tests/host/splitDuplexTest.c:893-894` at `f6a562634` | `fix/dmr-split-graceful-stop` (PR #1565): test `f6a562634`, fix `98a08f849`; conflicts with open PR #1553 in `splitDuplexTest.c` |
| Receive-tap hash collision drops a new RC | 361-1 5.1.5.1, 6.4.2 | [`ModemContract.cfg`](tla/ModemContract.cfg), [`modem_rc_tap_collision.c`](probes/modem_rc_tap_collision.c) | `tests/host/hrc7000DmrTest.c:1512` at `a910862b3`; `tests/host/hrc6000DmrTest.c:759` at `c000f06bf` | `fix/dmr-rc-tap-identity` (PR #1566): tests `a910862b3`, `c000f06bf`; fixes `d7d859569`, `7f2f781d1` |
| RC cease on one embedded copy | 361-1 Annex C.2 reverse-channel rules | [`RcCeaseControl.cfg`](tla/RcCeaseControl.cfg) | `tests/host/dmrCallTest.c` `test_tx_rc_cease_embedded` on `fix/dmr-rc-cease-once` | PR #1559: test and final policy at `19353ad54` (initial test `0cf25c86a`, fix `5745af1c5`) |
| Received voice not ended by a data SYNC burst | 361-1 5.1.2.3 | [`CallRxData.cfg`](tla/CallRxData.cfg) | `tests/host/dmrCallTest.c:1859` at `6e97dea80` | `fix/dmr-data-call-and-reply` (PR #1570): test `6e97dea80`, fix `ba4193ccb` |
| Solicited repeater data reply waits for a quiet channel | 361-3 5.4; 361-1 5.2.1.6 | [`ChanAccessReply.cfg`](tla/ChanAccessReply.cfg) | `tests/host/dmrDataServiceTest.c:1758` at `e0dc1f627` | `fix/dmr-data-call-and-reply` (PR #1570): test `e0dc1f627`, fix `86aa8977a` |
| Group data to the all-call ID FFFFFF rejected | 361-1 Annex A | [`data_service_all_call.c`](probes/data_service_all_call.c) | `tests/host/dmrDataServiceTest.c:309` at `af5955565` | `fix/dmr-data-all-call` (PR #1571): test `af5955565`, fix `76f818604` |
| Raw short data sent with U_HEAD instead of R_HEAD | 361-3 6.2.1, Table 6.2 | [`data_service_raw_header.c`](probes/data_service_raw_header.c) | `tests/host/dmrDataServiceTest.c:337,342` at `105bdc274` | `fix/dmr-data-all-call` (PR #1571): test `105bdc274`, fix `72b5cb1cd` |
| Clear Talker Alias/GPS on privacy channels | RadioFoundry privacy policy, not ETSI | [`PrivacyControl.cfg`](tla/PrivacyControl.cfg) | `tests/host/dmrCallTest.c:3190,3198` at `e9a053f98` (2 failures before the fix) | `fix/dmr-privacy-no-clear-alias-gps` (PR #1576): test `e9a053f98`, fix `ef151ebf8`; owner policy 2026-12-07: never clear, not configurable |

## Audit corrections to `PLAN.md`

The 2026-12-06 clause audit in `PLAN.md` is no longer a reliable implemented-feature inventory:

- **Idle messages are implemented.** `BS_IDLE_INFO`/`make_idle`/`raw_data` in `bsOutbound.c`, `IDLE_INFO` in
  `sfr.c`, and the modem BS engines emit the 361-1 7.3/D.2 payload. The table's “not found” is wrong.
- **Privacy and PI handling are implemented.** `dmr_call.c` parses and emits PI headers; `dmrAes.c`,
  `dmrPrivacy.c`, and the packet-data privacy header paths apply the implemented ciphers. The ETSI transport clauses
  are 361-1 7.1.2/9.2 and the voice privacy indication is 361-2 7.2.1. The transforms themselves are not specified by
  the supplied ETSI texts.
- **“Remote monitor” is implemented as Tier III Ambient Listening.** `t3_ms_request_als`, `t3_ms_als_tx`,
  `t3_ms_als_over`, `t3_ms_interrupt`, and `radio_sm.c:t3_als_tick` implement 361-4 6.6.2.6 and 6.4.14.3.4. The
  `PLAN.md` row cites 361-2 5.3, but the supplied Part 2 text does not define a remote-monitor service there.
- **Part 2 wide-area timing is still absent.** No CT_CSBK/WATID state machine for 361-2 6.2 was found. Ordinary
  direct mode and SFR do not by themselves select the optional wide-area timing facility, so this is not required for
  the implemented ordinary direct-mode behavior.

## Spec-required behavior missing from implemented features

These are implementation gaps already demonstrated by the existing formal work, not merely missing proofs:

1. Repeater wake observation uses 600 ms where 361-1 F.1 caps `T_SyncWu` at 360 ms (`WakeTimer.cfg`).
2. A repeater drop can place a terminator after a partial superframe instead of after burst F, contrary to the
   361-1 5.1.2.3 and 361-2 5.2 termination sequence (`CallTx.cfg`).
3. Voice TOT can overrun the 361-2 6.1 bound through queued/tail bursts (`CallTxTotAhead.cfg`,
   `CallTxTotTail.cfg`, `ChanAccessTot*`).
4. Polite-to-own-color-code access can key over same-color-code packet data, contrary to 361-1 5.2.1.6 and
   5.2.2.2.5-6 (`ChanAccess.cfg`).
5. The data path has no demonstrated immediate `T_TO` cutoff. 361-2 6.1 requires immediate stop when the transmit
   timeout expires during a data transmission; the current path uses its separate list watchdog.
6. Talker-alias completion counts rendered characters rather than the code units required by 361-2 5.4.3 and
   7.2.18-7.2.19 (`ta_push_finding`).
7. GPS Info rejects the valid 0°, 0° coordinate for error codes 0-6, contrary to 361-2 7.2.15-7.2.17
   (`gps_decode_finding`).
8. Tier III random access lacks required inhibited backoff, can cut short the last answer window, retains registration
   area after deregistration, can remain camped after unanswered registration, and can credit the wrong response
   (`T3Access*` failing configs; 361-4 6.2.1.1.6-7, 6.3.3.1, 6.4.6).
