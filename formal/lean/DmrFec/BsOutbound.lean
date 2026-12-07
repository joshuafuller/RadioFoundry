-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Embedded
/-!
Bit-exact fields added by the split-duplex BS outbound: the Idle message information bits from TS 102 361-1
V2.7.1 7.3 and table D.2, and the composed TACT/CACH path from 4.5, 9.1.4, B.3.5 and figure B.9.
The component Hamming code and interleaver are proved and vectored elsewhere; this names their BS-facing composition.
-/
namespace DmrFec

def bsIdleInfo : List Nat :=
  [0xFF, 0x83, 0xDF, 0x17, 0x32, 0x09, 0x4E, 0xD1, 0xE7, 0xCD, 0x8A, 0x91]

def bsCach (access tc lcss payload : Nat) : Nat :=
  let data := (access % 2) * 8 + (tc % 2) * 4 + lcss % 4
  bitsToNat (cachInterleave (natBits 7 (hamming0704.encode data)) (natBits 17 payload))

end DmrFec
