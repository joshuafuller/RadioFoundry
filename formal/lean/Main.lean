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
  let mut packetSeed := 1
  for ((width, mask), rate) in crc9Rates.zipIdx do
    for confirmed in [false, true] do
      let w := if confirmed then width else width + 2
      for len in [1:2 * w + 2] do
        let (m, s) := randBytes packetSeed len
        packetSeed := s
        let data := if len == 1 then [1] else m
        let tail := lastDataBlock data w (if confirmed then some mask else none)
        let kind := if confirmed then "confirmed" else "unconfirmed"
        IO.println s!"crc32_{kind} {hexBytes (rate :: data)} {hexBytes tail}"
  for i in List.range 16 do
    let (m, s) := randBytes packetSeed 8
    packetSeed := s
    let flags := if i == 0 then 0xfe :: List.replicate 7 0xff else m
    IO.println s!"crc32_response {hexBytes flags} {hexBytes (flags ++ messageCrcOctets (messageCrc32 flags))}"
  for len in [1:26] do
    let data := (List.range len).map (65 + ·)
    IO.println s!"crc32_text {hexBytes data} {hexBytes (lastDataBlock data 12 none)}"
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
    if i == 0 then
      IO.println s!"trellis34_packet_rx {packed} 1"
      IO.println s!"trellis34_packet_rx {packDibits (d.toArray.set! 0 3).toList} 0"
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
        IO.println s!"trellis34_err{n} {packDibits corrupted.toList}{hexBytes m} {hex (trellisDistance corrupted)}"
  -- Full LC pack arguments: PF, call type selector (0 group, 1 unit), FID, options, destination, source.
  let mut lcSeed := seed
  for group in [true, false] do
    for i in List.range 512 do
      let (m, s) := randBytes lcSeed 7
      lcSeed := s
      let dst := if i == 0 then 0 else if i == 1 then 0xffffff else lcUInt (m.take 3)
      let src := if i == 0 then 0xffffff else if i == 1 then 0 else lcUInt ((m.drop 3).take 3)
      let opts := if i < 32 then i else m[6]!
      let svc := voiceOptions group (opts / 16 % 2 == 1) (opts / 8 % 2 == 1) (opts / 4 % 2 == 1) (opts % 4)
      let fields := [0, svc] ++ lcOctets 3 dst ++ lcOctets 3 src
      let pf := i % 2
      let pdu := hexBytes (voiceLcPf pf group svc dst src)
      IO.println s!"lc_pack {hexBytes ([pf, if group then 0 else 1] ++ fields)} {pdu}"
      IO.println s!"lc_unpack {pdu} {hexBytes ([pf, voiceOpcode group] ++ fields)}"
  -- Single-byte ASCII / ISO encoder inputs and wire-format decoder inputs for all four formats.
  for fmt in List.range 4 do
    for len in List.range (aliasMax fmt + 1) do
      for sample in List.range 4 do
        let (m, s) := randBytes lcSeed len
        lcSeed := s
        let mut units := #[]
        let mut displayed := #[]
        for b in m do
          let left := len - units.size
          if left > 0 then
            let ascii := 32 + b % 95
            let token :=
              if sample == 0 then [ascii]
              else if fmt == 0 then [1 + b % 127]
              else if fmt == 1 then [1 + b % 255]
              else if fmt == 2 && left >= 4 && b % 4 == 0 then [0xf0, 0x9f, 0x98, 0x80]
              else if fmt == 2 && left >= 3 && b % 4 == 1 then [0xe2, 0x82, 0xac]
              else if fmt == 2 && left >= 2 && b % 4 == 2 then [0xc3, 0xa9]
              else if fmt == 3 && left >= 2 && b % 3 == 0 then [0xd83d, 0xde00]
              else if fmt == 3 && b % 3 == 1 then [0x400 + b]
              else [ascii]
            units := units ++ token.toArray
            let c := token.head!
            displayed := displayed.push (if c >= 32 && c <= 126 then c else 63)
        let pdus := aliasLc fmt units.toList
        if fmt < 2 && (len != 0 || sample == 0) then
          let encoding := if len == 0 then [0] else pdus.length :: pdus.flatten
          -- The C API maps every selector other than 7-bit to ISO 8-bit.
          for selector in (if fmt == 0 then [0] else [1, 2, 3]) do
            IO.println s!"ta_encode {hexBytes (selector :: units.toList)} {hexBytes encoding}"
        if len != 0 || sample == 0 then
          let missing := (List.range pdus.length).map fun j =>
            (pdus.zipIdx.filter (fun p => p.2 != j)).map Prod.fst
          let traces := [pdus] ++ (if pdus.length > 1 then [pdus.reverse] else []) ++ missing
          for trace in traces.filter (! ·.isEmpty) do
            let states := (List.range trace.length).flatMap fun i =>
              match aliasRead (trace.take (i + 1)) with
              | some (f, received) =>
                if f == fmt && received == units.toList then [1, displayed.size] ++ displayed.toList else [255]
              | none => [0]
            -- A full last payload leaves no padding code unit to mask a code-point count.
            let finding := trace.length == pdus.length && pdus.length < 4 && displayed.size < len &&
              len == aliasCapacity fmt (pdus.length - 1)
            let kind := if finding then "ta_push_finding" else "ta_push"
            IO.println s!"{kind} {hexBytes trace.flatten} {hexBytes states}"
  -- U+0000 within the advertised UTF-8 data is not padding, even with a required block still missing.
  let nulUnits := [65, 0, 66, 67, 68, 69, 70]
  let nulPdus := aliasLc 2 nulUnits
  for trace in [nulPdus.take 1, nulPdus] do
    let states := (List.range trace.length).flatMap fun i =>
      match aliasRead (trace.take (i + 1)) with
      | some (_, units) => [1, units.length] ++ units.map (fun u => if u == 0 then 63 else u)
      | none => [0]
    IO.println s!"ta_push_finding {hexBytes trace.flatten} {hexBytes states}"
  -- All error codes, representable wire boundaries, the adjacent outside values, and signed random samples.
  let gpsArgs := fun err lat lon =>
    hexBytes ([err] ++ lcOctets 4 (lcSignedBits 32 lat) ++ lcOctets 4 (lcSignedBits 32 lon))
  for err in List.range 8 do
    for (lat, lon) in [(0, 0), (0, 1), (1, 0), (-1, -1), (-8388608, -16777216),
        (8388607, 16777215), (-8388608, 16777215), (8388607, -16777216)] do
      let pdu := gpsLc err lat lon
      let (e, a, o) := gpsRead pdu
      let args := gpsArgs e (gpsCoord 24 gpsLatSpan a) (gpsCoord 25 gpsSpan o)
      IO.println s!"gps_encode {args} {hexBytes pdu}"
      let kind := if lat == 0 && lon == 0 then "gps_decode_finding" else "gps_decode"
      IO.println s!"{kind} {hexBytes pdu} 01{args}"
    for (lat, lon) in [(-900000001, -1800000001), (899999894, 1799999894),
        (900000000, 1800000000), (900000001, 1800000001),
        (-2147483648, 2147483647), (2147483647, -2147483648), (54, -54), (53, -53)] do
      let pdu := gpsLc err (gpsCode 24 gpsLatSpan lat) (gpsCode 25 gpsSpan lon)
      IO.println s!"gps_encode {gpsArgs err lat lon} {hexBytes pdu}"
  for i in List.range 512 do
    let (m, s) := randBytes lcSeed 8
    lcSeed := s
    let lat : Int := (lcUInt (m.take 4) % 1800000001 : Nat) - 900000000
    let lon : Int := (lcUInt (m.drop 4) % 3600000001 : Nat) - 1800000000
    let err := i % 8
    let pdu := gpsLc err (gpsCode 24 gpsLatSpan lat) (gpsCode 25 gpsSpan lon)
    let (e, a, o) := gpsRead pdu
    IO.println s!"gps_encode {gpsArgs err lat lon} {hexBytes pdu}"
    IO.println s!"gps_decode {hexBytes pdu} 01{gpsArgs e (gpsCoord 24 gpsLatSpan a) (gpsCoord 25 gpsSpan o)}"
  for len in [10, 12] do
    for _ in [0:500] do
      let (m, s) := randBytes seed len
      seed := s
      IO.println s!"crcccitt {hexBytes m} {hex (crcCcitt (bitsOfBytes m))}"
