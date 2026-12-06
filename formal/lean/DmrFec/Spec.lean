-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
/-
DMR FEC and CRC codes, written from ETSI TS 102 361-1 V2.7.1 Annex B (B.3.1 to B.3.8) only.
A codeword is a Nat whose most significant of n bits is the generator matrix's first column.
A message is a Nat whose most significant of k bits is the matrix's first row.
-/
namespace DmrFec

/-- Linear block code given by its k generator rows (each an n-bit Nat, first column = MSB). -/
structure LinCode where
  n : Nat
  k : Nat
  rows : List Nat

/-- Encode: XOR of the rows selected by the message bits (message MSB selects row 0). -/
def LinCode.encode (c : LinCode) (m : Nat) : Nat :=
  (List.range c.k).foldl (fun acc i =>
    if (m >>> (c.k - 1 - i)) % 2 == 1 then acc ^^^ c.rows.getD i 0 else acc) 0

def popcount (x : Nat) : Nat := (Nat.toDigits 2 x).count '1'

/-- Minimum weight of a nonzero codeword (= minimum distance, the code being linear). -/
def LinCode.minWeight (c : LinCode) : Nat :=
  (List.range (2 ^ c.k)).foldl (fun best m =>
    if m == 0 then best else min best (popcount (c.encode m))) c.n

/-- B.3.1 Table B.11 -/
def golay2008 : LinCode := { n := 20, k := 8, rows := [0b10000000001111011010,
  0b01000000110110011001,
  0b00100000011011001101,
  0b00010000001101100111,
  0b00001000110111000110,
  0b00000100101010010111,
  0b00000010100100111110,
  0b00000001100011101011] }
/-- B.3.2 Table B.12 -/
def qr1607 : LinCode := { n := 16, k := 7, rows := [0b1000000001001111,
  0b0100000100011110,
  0b0010000110110111,
  0b0001000111100010,
  0b0000100111001001,
  0b0000010011100101,
  0b0000001001110011] }
/-- B.3.3 Table B.13 -/
def hamming1712 : LinCode := { n := 17, k := 12, rows := [0b10000000000011011,
  0b01000000000011111,
  0b00100000000011101,
  0b00010000000011100,
  0b00001000000001110,
  0b00000100000000111,
  0b00000010000010001,
  0b00000001000011010,
  0b00000000100001101,
  0b00000000010010100,
  0b00000000001001010,
  0b00000000000100101] }
/-- B.3.4 Table B.14 -/
def hamming1309 : LinCode := { n := 13, k := 9, rows := [0b1000000001111,
  0b0100000001110,
  0b0010000000111,
  0b0001000001010,
  0b0000100000101,
  0b0000010001011,
  0b0000001001100,
  0b0000000100110,
  0b0000000010011] }
/-- B.3.4 Table B.15 -/
def hamming1511 : LinCode := { n := 15, k := 11, rows := [0b100000000001001,
  0b010000000001101,
  0b001000000001111,
  0b000100000001110,
  0b000010000000111,
  0b000001000001010,
  0b000000100000101,
  0b000000010001011,
  0b000000001001100,
  0b000000000100110,
  0b000000000010011] }
/-- B.3.4 Table B.16 -/
def hamming1611 : LinCode := { n := 16, k := 11, rows := [0b1000000000010011,
  0b0100000000011010,
  0b0010000000011111,
  0b0001000000011100,
  0b0000100000001110,
  0b0000010000010101,
  0b0000001000001011,
  0b0000000100010110,
  0b0000000010011001,
  0b0000000001001101,
  0b0000000000100111] }
/-- B.3.5 Table B.17 -/
def hamming0704 : LinCode := { n := 7, k := 4, rows := [0b1000101,
  0b0100111,
  0b0010110,
  0b0001011] }

/-! ### GF(2^8) and Reed-Solomon (12,9), B.3.6 -/

/-- Multiply in GF(2^8) modulo x^8 + x^4 + x^3 + x^2 + 1 (B.14), shift-and-add. -/
def gfMul (a b : Nat) : Nat := Id.run do
  let mut r := 0
  let mut x := a
  let mut y := b
  for _ in [0:8] do
    if y % 2 == 1 then r := r ^^^ x
    y := y / 2
    x := x * 2
    if x >= 256 then x := x ^^^ 0x11D
  return r

/-- Table B.18 parity columns: row i gives (p2, p1, p0) for message symbol m_{8-i}... i.e. row 0 = first message octet. -/
def rsParityRows : List (List Nat) := [[0x1C, 0xBC, 0xFD],
  [0x89, 0x31, 0x08],
  [0xAD, 0x41, 0x36],
  [0x7D, 0x71, 0x16],
  [0xF3, 0xA6, 0x3A],
  [0x08, 0x83, 0x7B],
  [0x3F, 0x6F, 0x02],
  [0x6C, 0x0D, 0xA7],
  [0x0E, 0x38, 0x40]]

/-- Encode 9 message octets (first octet = row 0) to the 3 parity octets (p2, p1, p0), c = m G. -/
def rsParity (m : List Nat) : List Nat :=
  (List.range 3).map fun j =>
    (List.range 9).foldl (fun acc i => acc ^^^ gfMul (m.getD i 0) ((rsParityRows.getD i []).getD j 0)) 0

/-- g(x) = x^3 + 0x0E x^2 + 0x38 x + 0x40 (B.10): systematic parity as the remainder of m(x) x^3 mod g(x). -/
def rsParityPoly (m : List Nat) : List Nat := Id.run do
  let mut r : Array Nat := #[0, 0, 0]
  for s in m do
    let f := s ^^^ r[0]!
    r := #[r[1]! ^^^ gfMul f 0x0E, r[2]! ^^^ gfMul f 0x38, gfMul f 0x40]
  return r.toList

/-! ### CRCs, B.3.7 and B.3.8. A message is a list of bits, first = highest power. -/

def crcBits (poly width : Nat) (bits : List Bool) : Nat :=
  let top := 2 ^ width
  bits.foldl (fun r b =>
    let r2 := r * 2 + (if b then 1 else 0)
    if r2 >= top then r2 ^^^ (top + poly) else r2) 0
  |> fun r => (List.range width).foldl (fun r _ =>
    let r2 := r * 2
    if r2 >= top then r2 ^^^ (top + poly) else r2) r

/-- B.3.7: G8 = x^8 + x^2 + x + 1, no inversion, init 0 -/
def crc8 (bits : List Bool) : Nat := crcBits 0x07 8 bits
/-- B.3.8: GH = x^16 + x^12 + x^5 + 1, then + IH (all ones), init 0 -/
def crcCcitt (bits : List Bool) : Nat := crcBits 0x1021 16 bits ^^^ 0xFFFF

def bitsOfNat (width x : Nat) : List Bool :=
  (List.range width).map fun i => (x >>> (width - 1 - i)) % 2 == 1
def bitsOfBytes (bs : List Nat) : List Bool := bs.flatMap (bitsOfNat 8)

end DmrFec
