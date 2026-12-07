-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Bptc

/-! TS 102 361-1 V2.7.1 B.2.4: 48 MSB-first tribits, an initial state of zero, and a zero flush tribit
(figures B.7/B.8 and table B.6). The input tribit is the next state. -/
namespace DmrFec

/-- Table B.7, indexed by current state and input tribit. -/
def trellisPoints : Array (Array Nat) := #[
  #[0, 8, 4, 12, 2, 10, 6, 14], #[4, 12, 2, 10, 6, 14, 0, 8],
  #[1, 9, 5, 13, 3, 11, 7, 15], #[5, 13, 3, 11, 7, 15, 1, 9],
  #[3, 11, 7, 15, 1, 9, 5, 13], #[7, 15, 1, 9, 5, 13, 3, 11],
  #[2, 10, 6, 14, 0, 8, 4, 12], #[6, 14, 0, 8, 4, 12, 2, 10]]

def trellisStep (state tribit : Nat) : Option (Nat × Nat) := do
  let row ← trellisPoints[state]?
  let point ← row[tribit]?
  return (tribit, point)

/-- Table B.8 gives amplitudes. Table 10.3 gives their on-air dibit values. -/
def trellisConstellation : List (Nat × Nat) :=
  let amplitudes : List (Int × Int) := [(1, -1), (-1, -1), (3, -3), (-3, -3),
    (-3, -1), (3, -1), (-1, -3), (1, -3), (-3, 3), (3, 3), (-1, 1), (1, 1),
    (1, 3), (-1, 3), (3, 1), (-3, 1)]
  let dibit (a : Int) := ([1, 3, -1, -3] : List Int).idxOf a
  amplitudes.map fun (a, b) => (dibit a, dibit b)

/-- Tables B.9/B.10, indexed in transmission order. Each entry names a pre-interleave dibit. -/
def trellisTxOrder : List Nat :=
  [0, 1, 8, 9, 16, 17, 24, 25, 32, 33, 40, 41, 48, 49, 56, 57, 64, 65, 72, 73, 80, 81, 88, 89, 96, 97,
   2, 3, 10, 11, 18, 19, 26, 27, 34, 35, 42, 43, 50, 51, 58, 59, 66, 67, 74, 75, 82, 83, 90, 91,
   4, 5, 12, 13, 20, 21, 28, 29, 36, 37, 44, 45, 52, 53, 60, 61, 68, 69, 76, 77, 84, 85, 92, 93,
   6, 7, 14, 15, 22, 23, 30, 31, 38, 39, 46, 47, 54, 55, 62, 63, 70, 71, 78, 79, 86, 87, 94, 95]

def trellisEncode (octets : List Nat) : List Nat := Id.run do
  let bits := bitsOfBytes octets
  let tribits := (List.range 48).map fun i => bitsToNat ((bits.drop (3 * i)).take 3)
  let mut state := 0
  let mut enc := #[]
  for tribit in tribits ++ [0] do
    let (next, point) := (trellisStep state tribit).getD (0, 0)
    let (a, b) := trellisConstellation.getD point (0, 0)
    enc := (enc.push a).push b
    state := next
  return trellisTxOrder.map fun i => enc[i]!

/-! B.1.1 and B.2.5 use the same 196 information-bit positions as the trellis path. -/

/-- B.1.1 Rate 1/2: BPTC(196,96), with all four reserved bits zero. -/
def rate12Encode (octets : List Nat) : List Bool :=
  bptcEncode (List.replicate 4 false) (bitsOfBytes octets)

/-- B.2.5 table B.10B: 96 payload bits, four zero pad bits, then 96 payload bits. -/
def rate1EncodeBits (bits : List Bool) : List Bool :=
  bits.take 96 ++ List.replicate 4 false ++ bits.drop 96

def rate1Encode (octets : List Nat) : List Bool := rate1EncodeBits (bitsOfBytes octets)

def rate1Decode (info : List Bool) : List Bool := info.take 96 ++ info.drop 100

private def basis (n i : Nat) : List Bool := (List.range n).map (· == i)

/-- Every payload position has the table B.10B image, and all four pad positions stay zero. -/
theorem rate1_bit_order :
    (List.range 192).all (fun i =>
      let encoded := rate1EncodeBits (basis 192 i)
      encoded.length == 196 && encoded.count true == 1 &&
        encoded.getD (if i < 96 then i else i + 4) false &&
        (List.range 4).all (fun p => !encoded.getD (96 + p) false)) = true := by
  native_decide

theorem rate1_roundtrip :
    (List.range 192).all (fun i =>
      rate1Decode (rate1EncodeBits (basis 192 i)) == basis 192 i) = true := by
  native_decide

private def branch (state tribit : Nat) : Nat :=
  let (a, b) := trellisConstellation[trellisPoints[state]![tribit]!]!
  4 * a + b

private def bitDistance (a b : Nat) : Nat :=
  let x := a ^^^ b
  x % 2 + (x >>> 1) % 2 + (x >>> 2) % 2 + (x >>> 3) % 2

/-- Closest terminated path by hard-bit Hamming distance. Zero tests exact code membership;
B.2.4 specifies the code, not a decision metric for the decoder. -/
def trellisDistance (dibits : Array Nat) : Nat := Id.run do
  let mut raw := Array.replicate 98 0
  for (i, j) in trellisTxOrder.zipIdx do
    raw := raw.set! i dibits[j]!
  let distances := (List.range 16).toArray.map fun rx =>
    (List.range 64).toArray.map fun k => bitDistance rx (branch (k / 8) (k % 8))
  let mut cost := #[0, 197, 197, 197, 197, 197, 197, 197]
  for t in List.range 49 do
    let d := distances[4 * raw[2 * t]! + raw[2 * t + 1]!]!
    cost := (List.range (if t == 48 then 1 else 8)).toArray.map fun x =>
      (List.range 8).foldl (fun best s => min best (cost[s]! + d[8 * s + x]!)) 197
  return cost[0]!

/-- A split changes at least two bits; a reunion changes at least one more. Both change at
least one dibit, regardless of what the paths do in between. -/
theorem trellis_split_join : (List.range 8).all (fun a => (List.range 8).all fun b =>
    a == b || (List.range 8).all (fun k => bitDistance (branch k a) (branch k b) >= 2 &&
      branch a k != branch b k)) = true := by
  native_decide

/-- Every state/tribit entry has a valid point and its unique successor is the tribit. -/
theorem trellis_fsm : (List.range 8).all (fun state => (List.range 8).all fun tribit =>
    match trellisStep state tribit with
    | some (next, point) => next == tribit && point < 16
    | none => false) = true := by native_decide

/-- Each possible dibit pair has exactly one preimage among the 16 points. -/
theorem trellis_constellation_bijection : trellisConstellation.length = 16 ∧
    (List.range 4).all (fun a => (List.range 4).all fun b => trellisConstellation.count (a, b) == 1) = true := by
  native_decide

/-- Substituting either of the two differing dibits can give the same received word. -/
theorem trellis_single_dibit_collision :
    let a := trellisEncode (List.replicate 18 0)
    let b := trellisEncode (0x40 :: List.replicate 17 0)
    ((a.zip b).zipIdx.filter fun ((x, y), _) => x != y) = [((0, 3), 0), ((0, 2), 26)] := by
  native_decide

theorem trellis_collision_detectable :
    trellisDistance ((trellisEncode (List.replicate 18 0)).toArray.set! 0 3) = 1 := by native_decide

end DmrFec
