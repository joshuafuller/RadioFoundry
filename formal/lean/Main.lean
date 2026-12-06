-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec
open DmrFec

/-! Prints test vectors, one per line: "<code> <input hex> <expected hex>". The C harness reads the same lines. -/

def hex (x : Nat) : String := String.ofList (Nat.toDigits 16 x)
def hexBytes (bs : List Nat) : String := String.join (bs.map fun b => (if b < 16 then "0" else "") ++ hex b)

/-- Deterministic pseudo-random stream (64-bit LCG), so the vectors are the same every run. -/
def lcg (s : Nat) : Nat := (s * 6364136223846793005 + 1442695040888963407) % 2 ^ 64
def randBytes (seed n : Nat) : List Nat × Nat := Id.run do
  let mut s := seed
  let mut out := #[]
  for _ in [0:n] do
    s := lcg s
    out := out.push ((s >>> 33) % 256)
  return (out.toList, s)

def main : IO Unit := do
  let codes := [("golay2008", golay2008), ("qr1607", qr1607), ("hamming1712", hamming1712),
    ("hamming1309", hamming1309), ("hamming1511", hamming1511), ("hamming1611", hamming1611),
    ("hamming0704", hamming0704)]
  for (name, c) in codes do
    for m in List.range (2 ^ c.k) do
      IO.println s!"{name} {hex m} {hex (c.encode m)}"
  -- RS(12,9): zero, every single-octet message, then random ones
  let mut seed := 1
  let mut msgs : List (List Nat) := [List.replicate 9 0]
  for i in List.range 9 do
    for v in [1, 2, 0x80, 0xFF] do
      msgs := msgs ++ [(List.range 9).map fun j => if j == i then v else 0]
  for _ in [0:500] do
    let (m, s) := randBytes seed 9
    seed := s
    msgs := msgs ++ [m]
  for m in msgs do
    IO.println s!"rs129 {hexBytes m} {hexBytes (rsParity m)}"
  -- CRC-8 over a 28-bit Short LC (4 octets, top nibble of octet 0 unused) and CRC-CCITT over 10/12 octets
  for _ in [0:500] do
    let (m, s) := randBytes seed 4
    seed := s
    let m := (m.getD 0 0 % 16) :: m.drop 1
    IO.println s!"crc8slc {hexBytes m} {hex (crc8 ((bitsOfBytes m).drop 4))}"
  -- Embedded LC (B.2.1) and checksum, Short LC (B.2.3), CACH interleaver (B.4.1)
  for _ in [0:300] do
    let (m, s) := randBytes seed 9
    seed := s
    IO.println s!"cs5 {hexBytes m} {hex (cs5 m)}"
    IO.println s!"emblc {hexBytes m} {hex (bitsToNat (embEncode m))}"
  for _ in [0:300] do
    let (m, s) := randBytes seed 4
    seed := s
    let slc := bitsToNat (natBits 32 (m.foldl (fun a b => a * 256 + b) 0) |>.drop 4)
    let rows := shortLcEncode slc
    IO.println s!"shortlc {hex slc} {String.intercalate "-" (rows.map fun r => hex (bitsToNat r))}"
  for tact in List.range 128 do
    for _ in [0:4] do
      let (m, s) := randBytes seed 3
      seed := s
      let p := (m.foldl (fun a b => a * 256 + b) 0) % 2 ^ 17
      IO.println s!"cachil {hex (tact * 2 ^ 17 + p)} {hex (bitsToNat (cachInterleave (natBits 7 tact) (natBits 17 p)))}"
  -- BPTC(196,96) (B.1.1): R(3)-R(0) in the first hex digit, then the 12 payload octets; out: the 33-octet burst
  for t in List.range 400 do
    let (m, s) := randBytes seed 12
    seed := s
    let r := if t < 300 then 0 else t % 16
    IO.println s!"bptc {hex r}{hexBytes m} {hexBytes ((List.range 33).map fun i => bitsToNat (((bptcBurst (natBits 4 r) (bitsOfBytes m)).drop (8 * i)).take 8))}"
  -- SYNC, Data Type and LCSS constants; EMB and slot type fields, every value
  for (n, v) in syncPatterns do IO.println s!"sync {n} {hex v}"
  for (n, v) in dataTypes.filter (·.1 != "usbd") do IO.println s!"dtype {n} {hex v}"
  for (n, v) in lcssValues do IO.println s!"lcss {n} {hex v}"
  for cc in List.range 16 do
    for p in [false, true] do
      for l in List.range 4 do
        IO.println s!"emb {hex (cc * 8 + (if p then 4 else 0) + l)} {hex (embPdu cc p l)}"
    for dt in List.range 16 do
      IO.println s!"slottype {hex (cc * 16 + dt)} {hexBytes ((List.range 33).map fun i => bitsToNat (((slotTypeBurst cc dt).drop (8 * i)).take 8))}"
  -- Message CRC over complete words, including a test pad on odd lengths; raw and rate-masked block CRCs.
  for len in [1:41] do
    let (m, s) := randBytes seed len
    seed := s
    for data in [List.replicate len 0, List.range len |>.map (· + 1), m] do
      IO.println s!"crc32 {hexBytes data} {hex (messageCrc32 data)}"
  for (len, mask) in crc9Rates do
    for serial in List.range 128 do
      let (data, s) := randBytes seed len
      seed := s
      let input := hexBytes (serial :: data)
      let check := blockCrc9 data serial
      IO.println s!"crc9 {input} {hex check}"
      IO.println s!"crc9_masked {input} {hex (check ^^^ mask)}"
  for command in List.range 16 do
    IO.println s!"rc_info {hex command} {hex (rcInfo command)}"
  for info in List.range 2048 do
    IO.println s!"rc_info_decode {hex info} {rcInfoDecode info}"
  -- B.2.4: 196 bits in air order, with a zero low nibble to finish the last hex octet.
  let packDibits (d : List Nat) := hexBytes ((List.range 25).map fun i =>
    ((d.drop (4 * i)).take 4 ++ (if i == 24 then [0, 0] else [])).foldl (fun a b => 4 * a + b) 0)
  let mut trellisSeed := 1
  for i in List.range 503 do
    let (random, s) := randBytes trellisSeed 18
    trellisSeed := s
    let m := match i with
      | 0 => List.replicate 18 0
      | 1 => List.replicate 18 255
      | 2 => 0x40 :: List.replicate 17 0
      | _ => random
    let d := trellisEncode m
    let packed := packDibits d
    IO.println s!"trellis34_enc {hexBytes m} {packed}"
    IO.println s!"trellis34_dec {packed} {hexBytes m}"
    IO.println s!"trellis34_frame {hexBytes m} {packed}"
    IO.println s!"trellis34_single {packed} {hexBytes m}"
    IO.println s!"trellis34_single_finding {packed} {hexBytes m}"
    for n in [2, 3] do
      for _ in List.range 20 do
        let mut corrupted := d.toArray
        let mut positions : List Nat := []
        for _ in List.range n do
          let (rnd, s) := randBytes trellisSeed 3
          trellisSeed := s
          let available := (List.range 98).filter fun j => !positions.contains j
          let j := available[(256 * rnd[0]! + rnd[1]!) % available.length]!
          positions := j :: positions
          corrupted := corrupted.modify j fun old => old ^^^ (1 + rnd[2]! % 3)
        IO.println s!"trellis34_err{n} {packDibits corrupted.toList} {hexBytes m}"
  for len in [10, 12] do
    for _ in [0:500] do
      let (m, s) := randBytes seed len
      seed := s
      IO.println s!"crcccitt {hexBytes m} {hex (crcCcitt (bitsOfBytes m))}"
