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
| 6 | CRC-9, CRC-32, RC 7-bit CRC, data type CRC masks at every call site | Lean + audit | B.3.9, B.3.10, B.3.12, B.3.13 | `dmrData.c`, `t3_*`, `dmrFec.c` | medium | low | done (Codex lane); gap: CRC-32 on-air octet order |
| 7 | Slot type and EMB fields (CC, DT, PI, LCSS) | Lean | 9.3.3, 9.3.6 | `dmrFec.c` | high | low | done |
| 8 | LC PDUs: FLCO, service options, addresses; talker alias; GPS Info | Lean | 361-2 7.1, 7.2 | `dmr_lc.c` | high, user visible | medium | done (Codex lane): alias length counted in characters, 361-2 7.2.19 says code units |
| 9 | Confirmed data: block serial numbers, CRC-9, retries, SARQ | TLA+ | 361-1 9.2, 361-3 | `dmrData.c`, `dmrDataService.c` | high | medium | sender N(S) done: a failed packet's N(S) is reused (host probe confirms); receive side open |
| 10 | Rate 3/4 trellis encode and decode | Lean | B.2.4 | `dmrFec.c` | medium | medium | done (Codex lane); gap: decoder under errors; two copies (core/fec, hotspot) |
| 11 | Call receive: headers, late entry, hang time, terminators, talker change | TLA+ | 361-2 5, 6 | `dmr_call.c` | high | high | |
| 12 | Call transmit: headers, superframe boundary, PTT release, tail, TOT | TLA+ | 361-2 5 | `dmr_call.c` | medium | medium | |
| 13 | CSBK and Tier III PDUs | Lean | 361-4 7 | `t3_pdu.c` | medium | high | |
| 14 | Tier III MS registration and random access | TLA+ | 361-4 6 | `t3_ms.c` | medium | high | |

Order now: 9 (receive side), 11, 12, 14, 13. The bit-exact items found no encoder faults; the findings came from the stateful items, so those go first.
