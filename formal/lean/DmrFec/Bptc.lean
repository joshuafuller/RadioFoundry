-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Embedded
/-!
TS 102 361-1 V2.7.1 B.1.1, BPTC(196,96). Figure B.1: a 13 x 15 matrix. Row 0 starts with R(2) R(1) R(0), then the 96
information bits I(95)..I(0) fill the 9 data rows, 11 per row, each row ended by its Hamming(15,11,3) parity; rows 9-12
are the Hamming(13,9,3) parity of each of the 15 columns. Index 0 is R(3), the matrix bits are indexes 1-195 left to right,
top to bottom. Interleave index = index x 181 mod 196 (B.1), and interleave index i goes out as TX(195 - i), the i-th bit
on air. The general data burst carries the first 98 bits, 68 bits of slot type and sync, then the other 98.
-/
namespace DmrFec

/-- r: R(3) R(2) R(1) R(0); info: I(95) first. -/
def bptcMatrix (r : List Bool) (info : List Bool) : List (List Bool) :=
  let data := r.drop 1 ++ info                                  -- 99 bits, R(2) first
  let rows := (List.range 9).map fun i => rowEncode hamming1511 ((data.drop (11 * i)).take 11)
  let cols := (List.range 15).map fun j => rowEncode hamming1309 (rows.map fun row => row.getD j false)
  rows ++ (List.range 4).map fun k => cols.map fun col => col.getD (9 + k) false

/-- The 196 bits in air order. -/
def bptcEncode (r : List Bool) (info : List Bool) : List Bool :=
  let idx := r.take 1 ++ (bptcMatrix r info).flatten             -- index 0 = R(3)
  (List.range 196).map fun i => idx.getD ((List.range 196).find? (fun k => k * 181 % 196 == i) |>.getD 0) false

/-- The 264-bit burst with zero sync and slot type. -/
def bptcBurst (r : List Bool) (info : List Bool) : List Bool :=
  let t := bptcEncode r info
  t.take 98 ++ List.replicate 68 false ++ t.drop 98

end DmrFec
