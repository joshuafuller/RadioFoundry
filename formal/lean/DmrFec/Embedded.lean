-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Spec
/-!
TS 102 361-1 V2.7.1: B.2.1 (embedded LC BPTC, figure B.3), B.3.11 (5-bit checksum), B.2.3 (Short LC in the CACH,
figure B.6), B.4.1 (CACH interleaver, figure B.9). Bits are Lists of Bool, first = first on air.
-/
namespace DmrFec

def natBits (w x : Nat) : List Bool := bitsOfNat w x
def bitsToNat (bs : List Bool) : Nat := bs.foldl (fun a b => a * 2 + (if b then 1 else 0)) 0
def xorBits (a b : List Bool) : List Bool := List.zipWith (fun x y => x != y) a b

/-- B.3.11 -/
def cs5 (lc : List Nat) : Nat := (lc.foldl (· + ·) 0) % 31

/-- Encode a row with a systematic code: the k data bits, then the code word's n-k parity bits. -/
def rowEncode (c : LinCode) (data : List Bool) : List Bool := natBits c.n (c.encode (bitsToNat data))

/-- Column parity row (even parity per column) of a matrix given as rows. -/
def colParity (rows : List (List Bool)) (n : Nat) : List Bool :=
  (List.range n).map fun j => rows.foldl (fun p r => p != r.getD j false) false

/-- Read a matrix column by column, top to bottom. -/
def colMajor (rows : List (List Bool)) (n : Nat) : List Bool :=
  (List.range n).flatMap fun j => rows.map fun r => r.getD j false

/-- Figure B.3: 9 LC octets -> the 128 transmitted bits (bursts 1-4, 32 bits each). -/
def embEncode (lc : List Nat) : List Bool :=
  let lcb := bitsOfBytes lc            -- LC(71) first
  let cs := natBits 5 (cs5 lc)         -- CS(4) first
  let info : List (List Bool) :=
    [lcb.take 11, (lcb.drop 11).take 11] ++
    (List.range 5).map fun i => ((lcb.drop (22 + 10 * i)).take 10) ++ [cs.getD i false]
  let rows := info.map (rowEncode hamming1611)
  colMajor (rows ++ [colParity rows 16]) 16

/-- Figure B.6: 28-bit Short LC -> four 17-bit CACH payloads. -/
def shortLcEncode (slc : Nat) : List (List Bool) :=
  let bits := natBits 28 slc ++ natBits 8 (crc8 (natBits 28 slc))
  let rows := (List.range 3).map fun i => rowEncode hamming1712 ((bits.drop (12 * i)).take 12)
  let tx := colMajor (rows ++ [colParity rows 17]) 17
  (List.range 4).map fun i => (tx.drop (17 * i)).take 17

/-- The same BPTC with an explicit CRC, used to check that a valid matrix with a wrong CRC is refused. -/
def shortLcEncodeWithCrc (slc crc : Nat) : List (List Bool) :=
  let bits := natBits 28 slc ++ natBits 8 crc
  let rows := (List.range 3).map fun i => rowEncode hamming1712 ((bits.drop (12 * i)).take 12)
  let tx := colMajor (rows ++ [colParity rows 17]) 17
  (List.range 4).map fun i => (tx.drop (17 * i)).take 17

/-- The four transmitted rows packed the same way as `dmrShortLcPack`. -/
def shortLcPacked (rows : List (List Bool)) : List Nat :=
  let bits := rows.flatten
  (List.range 9).map fun i => bitsToNat ((bits.drop (8 * i)).take 8)

/-- Figure B.9: TACT (AT, TC, LS1, LS0, H2, H1, H0) and 17 payload bits -> TX(23)..TX(0). -/
def cachInterleave (tact : List Bool) (p : List Bool) : List Bool :=
  let t := fun i => tact.getD i false
  let q := fun i => p.getD (16 - i) false   -- P(i)
  [t 0, q 16, q 15, q 14, t 1, q 13, q 12, q 11, t 2, q 10, q 9, q 8, t 3, q 7, t 4, q 6, q 5, q 4, t 5, q 3, q 2, q 1,
   t 6, q 0]

/-- Inverse of figure B.9, returning TACT then P(16)..P(0). -/
def cachDeinterleave (tx : List Bool) : List Bool × List Bool :=
  let tact := [tx.getD 0 false, tx.getD 4 false, tx.getD 8 false, tx.getD 12 false,
    tx.getD 14 false, tx.getD 18 false, tx.getD 22 false]
  let p := [tx.getD 1 false, tx.getD 2 false, tx.getD 3 false, tx.getD 5 false, tx.getD 6 false,
    tx.getD 7 false, tx.getD 9 false, tx.getD 10 false, tx.getD 11 false, tx.getD 13 false,
    tx.getD 15 false, tx.getD 16 false, tx.getD 17 false, tx.getD 19 false, tx.getD 20 false,
    tx.getD 21 false, tx.getD 23 false]
  (tact, p)

/-- B.3.7 Hash ID: the Short-LC polynomial over the 24-bit address. -/
def shortLcHash (address : Nat) : Nat := crc8 (natBits 24 address)

theorem cach_interleave_roundtrip :
    (List.range 128).all (fun t => [0, 1, 0x1ffff, 0x15555, 0x0aaaa].all fun p =>
      cachDeinterleave (cachInterleave (natBits 7 t) (natBits 17 p)) == (natBits 7 t, natBits 17 p)) = true := by
  native_decide

end DmrFec
