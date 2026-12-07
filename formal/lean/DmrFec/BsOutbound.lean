-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Fields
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

def packBytes (bits : List Bool) : List Nat :=
  (List.range ((bits.length + 7) / 8)).map fun i => bitsToNat ((bits.drop (8 * i)).take 8)

def overlay (a b : List Bool) : List Bool := List.zipWith (fun x y => x || y) a b

def syncField (sync : Nat) : List Bool :=
  List.replicate 108 false ++ natBits 48 sync ++ List.replicate 108 false

/-- A complete 264-bit outbound data burst: BPTC, slot type, and BS data SYNC. -/
def bsDataBurst (cc dt : Nat) (info : List Nat) : List Bool :=
  overlay (overlay (bptcBurst (List.replicate 4 false) (bitsOfBytes info)) (slotTypeBurst cc dt))
    (syncField 0xDFF57D75DF5D)

/-- A complete 264-bit outbound voice burst A-F around its SYNC or EMB middle. -/
def bsVoiceBurst (cc index : Nat) (lc voice : List Nat) : List Bool :=
  let emb := natBits 16 (embPdu cc false (voiceLcss index))
  let fragment := if index <= 4 then (embEncode lc).drop (32 * (index - 1)) |>.take 32
                  else List.replicate 32 false
  let middle := if index = 0 then natBits 48 0x755FD7DF75F7 else emb.take 8 ++ fragment ++ emb.drop 8
  let v := bitsOfBytes voice
  v.take 108 ++ middle ++ v.drop 108

def bsRawSlot (cach : Nat) (burst : List Bool) : List Nat := packBytes (natBits 24 cach ++ burst)

def bsFullLc (mask : Nat) (lc : List Nat) : List Nat := lc ++ (rsParity lc).map (· ^^^ mask)

end DmrFec
