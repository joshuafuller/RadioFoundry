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
