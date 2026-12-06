<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Formal models

Models written from the public standards only, checked against the C code.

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

Not yet covered: Hamming (16,11,4) (no separate C function), decoders, masks (B.3.12), CRC-9, CRC-32, the 7-bit CRC,
the 5-bit checksum, BPTC and interleaving, the rate 3/4 trellis.

**Check of the check (2026-12-06):** 10 single-constant mutants of the C (Hamming columns, Golay and QR generators, an
RS coefficient, the CRC-CCITT polynomial and inversion, the CRC-8 polynomial, the TACT and Hamming (17,12) polynomials)
each made `run_fec.sh` fail.

## Decoders (`harness/fec_decoders.c`)

The minimum distances proved in Lean give each decoder a contract: correct every error up to t = (d-1)/2 bits, and
for an even d refuse every word with t+1 errors. Checked exhaustively on the C decoders: Golay(20,8) up to 4 errors,
QR(16,7) up to 3, the Hamming codes for 1, and RS(12,9) for every single bad octet and random double ones
(2.7 million cases, no failures).

```
cc -std=c11 -O2 -Icore -Ihal -Iinclude -I. -o build/formal/fec_decoders formal/harness/fec_decoders.c \
  core/dmr/fec/dmrFec.c core/dmr/fec/dmrCach.c core/dmr/call/dmr_lc.c && build/formal/fec_decoders
```

## Embedded LC reassembly (`tla/EmbRx.tla`)

TLA+ model of the rule `dmr_emb_rx_push` uses: it follows LCSS (first, continuation, continuation, last) and a count,
with any burst lost. Invariant: an LC is assembled only from bursts B-E of one superframe. TLC breaks it in 9 states:
burst B of one superframe, then six bursts lost, then C, D and E of the next. The LCSS sequence still reads
first-continuation-continuation-last, so the fragments are joined.

```
cd formal/tla && java -cp ~/.local/share/tla/tla2tools.jar tlc2.TLC -deadlock EmbRx
```

`harness/emb_mix.c` runs that trace on the C with two LCs per trial:

| Second LC | Mixed assemblies | Accepted | Accepted and equal to neither LC sent |
|---|---|---|---|
| Random | 200,000 | 18 | 3 |
| Same call, other source ID | 200,000 | 10,456 | 266 |

Same-call LCs share most columns, so the checks see few differences. About 1 in 750 such joins hands back a third,
wrong LC. The one caller is the hotspot's network path (`core/hotspot/hotspotSplit.c`), which sends that LC on air
in burst A. It needs six frames lost in a row on the host link, inside one call, across a change of talker without a
header. The voice index the host sends can't see it: the gap is exactly one superframe, so the indexes still run
1, 2, 3, 4. Exposure is low. The finding shows the method reaching an ordering fault that no single-frame test hits.
