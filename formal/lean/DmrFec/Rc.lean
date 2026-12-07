-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Crc
import DmrFec.Embedded
import DmrFec.Fields

/-!
TS 102 361-1 V2.7.1 B.2.2.2, figures B.4A and tables B.5A/B.5B. RC(10)..RC(0) are protected by
Hamming(16,11,4). The second matrix row is the complement of the first, for odd column parity. Matrix bits are
numbered top-to-bottom, left-to-right and moved to interleave index `index * 17 mod 32`; TX(31) is first on air.
-/
namespace DmrFec

/-- The 32 matrix bits before interleaving. -/
def rcBptcMatrix (info : Nat) : List Bool :=
  (bitsOfNat 16 (hamming1611.encode (info % 2048))).flatMap fun bit => [bit, !bit]

/-- The Reverse Channel Single Burst BPTC, with TX(31) in bit 31. -/
def rcBptcEncode (info : Nat) : Nat :=
  let matrix := rcBptcMatrix info
  bitsToNat ((List.range 32).map fun tx => matrix.getD (tx * 17 % 32) false)

def rcEncode (command : Nat) : Nat := rcBptcEncode (rcInfo command)

/-- Clause 6.4.2 outbound RC field: EMB high octet, RC Single Burst BPTC, EMB low octet. -/
def rcField (cc command : Nat) : List Nat :=
  let emb := embPdu cc true 0
  let rc := rcEncode command
  [emb >>> 8, rc >>> 24 &&& 0xff, rc >>> 16 &&& 0xff, rc >>> 8 &&& 0xff, rc &&& 0xff, emb &&& 0xff]

/-- The firmware contract: nearest valid RC command, accepted through three bit errors. -/
def rcDecode (field : Nat) : Option (Nat × Nat) :=
  let best := (List.range 16).foldl (fun (bestDistance, bestCommand) command =>
    let distance := popcount (rcEncode command ^^^ field)
    if distance < bestDistance then (distance, command) else (bestDistance, bestCommand)) (33, 0)
  if best.1 <= 3 then some best else none

def rcBptcMinDistance : Nat :=
  (List.range 2048).foldl (fun best a =>
    (List.range 2048).foldl (fun best b =>
      if a < b then min best (popcount (rcBptcEncode a ^^^ rcBptcEncode b)) else best) best) 32

def rcErrorMasks3 : List Nat :=
  [0] ++ (List.range 32).map (1 <<< ·) ++
    (List.range 32).flatMap (fun a => (List.range (31 - a)).map fun d => (1 <<< a) ||| (1 <<< (a + d + 1))) ++
    (List.range 32).flatMap (fun a => (List.range (31 - a)).flatMap fun d =>
      let b := a + d + 1
      (List.range (31 - b)).map fun e => (1 <<< a) ||| (1 <<< b) ||| (1 <<< (b + e + 1)))

theorem rc_bptc_distance : rcBptcMinDistance = 8 := by native_decide

theorem rc_roundtrip :
    (List.range 16).all (fun command => rcDecode (rcEncode command) == some (0, command)) = true := by
  native_decide

theorem rc_three_error_correction :
    (List.range 16).all (fun command => rcErrorMasks3.all fun errors =>
      rcDecode (rcEncode command ^^^ errors) == some (popcount errors, command)) = true := by
  native_decide

end DmrFec
