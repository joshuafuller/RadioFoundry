-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec
open DmrFec

/-! Prints test vectors, one per line: "<code> <input hex> <expected hex>". The C harness reads the same lines. -/

def hex (x : Nat) : String := String.ofList (Nat.toDigits 16 x)
def hexBytes (bs : List Nat) : String := String.join (bs.map fun b => (if b < 16 then "0" else "") ++ hex b)
def bytesOfBits (bs : List Bool) : List Nat :=
  (List.range ((bs.length + 7) / 8)).map fun i => bitsToNat ((bs.drop (8 * i)).take 8)
def flipBit (bs : List Bool) (i : Nat) : List Bool := (bs.toArray.modify i (!·)).toList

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
    IO.println s!"shortlc_dec {hexBytes (shortLcPacked rows)} {hex slc}"
    if slc % 5 == 0 then
      IO.println s!"shortlc_bad {hexBytes (shortLcPacked (shortLcEncodeWithCrc slc ((crc8 (natBits 28 slc) + 1) % 256)))} reject"
  for tact in List.range 128 do
    for _ in [0:4] do
      let (m, s) := randBytes seed 3
      seed := s
      let p := (m.foldl (fun a b => a * 256 + b) 0) % 2 ^ 17
      let air := bitsToNat (cachInterleave (natBits 7 tact) (natBits 17 p))
      IO.println s!"cachil {hex (tact * 2 ^ 17 + p)} {hex air}"
      IO.println s!"cach_deil {hex air} {hex (tact * 2 ^ 17 + p)}"
  for d in List.range 16 do
    let cw := hamming0704.encode d
    IO.println s!"cach_tact_dec {hex cw} {hex d}"
    for bit in List.range 7 do
      IO.println s!"cach_tact_dec {hex (cw ^^^ (1 <<< bit))} {hex (16 + d)}"
  for _ in [0:300] do
    let (m, s) := randBytes seed 3
    seed := s
    let address := m.foldl (fun a b => a * 256 + b) 0
    IO.println s!"slc_hash {hex address} {hex (shortLcHash address)}"
  IO.println s!"bs_idle d2 {hexBytes bsIdleInfo}"
  for d in List.range 16 do
    let p := (d * 0x1234 + 0x55) % 2 ^ 17
    IO.println s!"bs_cach {hex (d * 2 ^ 17 + p)} {hex (bsCach (d / 8) ((d / 4) % 2) (d % 4) p)}"
  -- Complete BS outbound CACH + data/voice bursts. These extend the component-field vectors to the emitted slot.
  let bsC := bsCach 1 1 1 0x1abcd
  let idleAir := bsRawSlot (bsCach 0 1 2 0) (bsDataBurst 1 9 bsIdleInfo)
  IO.println s!"bs_raw_idle 01 {hexBytes idleAir}"
  let csbk := List.replicate 12 0x5a
  IO.println s!"bs_raw_csbk {hexBytes csbk} {hexBytes (bsRawSlot bsC (bsDataBurst 7 3 csbk))}"
  let lc := [0x00, 0x00, 0x00, 0x00, 0x00, 0xc9, 0x98, 0x78, 0x3c]
  IO.println s!"bs_raw_term {hexBytes lc} {hexBytes (bsRawSlot bsC (bsDataBurst 2 2 (bsFullLc 0x99 lc)))}"
  for index in List.range 6 do
    let voice := List.replicate 27 (0x30 + index)
    IO.println s!"bs_raw_voice {hexBytes (index :: voice ++ lc)} {hexBytes (bsRawSlot bsC (bsVoiceBurst 5 index lc voice))}"
  IO.println s!"bs_raw_invalid 08 {hexBytes idleAir}"
  -- SFR policy chooses one of the standard synchronization families; compare every stored/runtime role and input.
  for role in List.range 7 do
    for framing in List.range 5 do
      for slot in List.range 2 do
        let resolved := sfrResolveFraming role framing
        let sync := sfrOutboundSync resolved slot
        let accepted := (List.range 4).foldl (fun m s => if sfrInboundAccepted slot s then m + 2 ^ s else m) 0
        let outCc := if role = 2 || role = 4 then 7 else 5
        let hang := [1000, 2000, 4000, 0].getD (role % 4) 0
        IO.println (s!"sfr_framing {hexBytes [role, framing, slot]} " ++
          s!"{hexBytes [resolved, sync, accepted, slot, 5, outCc, hang >>> 8, hang &&& 0xff, 0, 0, 0x75, 0x30]}")
  for family in List.range 5 do
    let sfr := dmrToSfrSync family
    IO.println s!"sfr_sync {hex family} {hexBytes [sfr, sfrToDmrSync sfr]}"
  -- The SFR's raw recovery path sees the same complete BS bursts and must recover their standard fields.
  IO.println s!"sfr_raw_data {hexBytes (idleAir.drop 3)} {hexBytes ([1, 9, 1] ++ bsIdleInfo)}"
  let badSync := (List.range 5).foldl (fun b i => flipBit b (108 + i)) (bitsOfBytes (idleAir.drop 3))
  IO.println s!"sfr_raw_none {hexBytes (bytesOfBits badSync)} 00ffff"
  for index in List.range 6 do
    let voice := List.replicate 27 (0x30 + index)
    let air := bsRawSlot bsC (bsVoiceBurst 5 index lc voice)
    let kind := if index = 0 then 2 else 3
    let sync := if index = 0 then 1 else 0xff
    IO.println s!"sfr_raw_voice {hexBytes (air.drop 3)} {hexBytes ([kind, 0xff, sync] ++ voice)}"
  for (dt, mask) in [(0, 0x69), (3, 0xa5), (4, 0xaa), (6, 0xcc)] do
    let info := sfrCrcInfo mask (List.range 10 |>.map (dt + · + 1))
    IO.println s!"sfr_crc {hexBytes (dt :: info)} 1"
    IO.println s!"sfr_crc_bad {hexBytes (dt :: info.dropLast ++ [info.getLast! ^^^ 1])} 0"
  let fullLc := bsFullLc 0x96 lc
  IO.println s!"sfr_lc_guess {hexBytes ([1, 0] ++ fullLc ++ lc)} ff"
  IO.println s!"sfr_lc_guess {hexBytes ([1, 0] ++ fullLc.dropLast ++ [fullLc.getLast! ^^^ 1] ++ lc)} 1"
  IO.println s!"sfr_lc_guess {hexBytes ([1, 1] ++ fullLc.dropLast ++ [fullLc.getLast! ^^^ 1] ++ lc)} 2"
  -- BPTC(196,96) (B.1.1): R(3)-R(0) in the first hex digit, then the 12 payload octets; out: the 33-octet burst
  for t in List.range 400 do
    let (m, s) := randBytes seed 12
    seed := s
    let r := if t < 300 then 0 else t % 16
    let burst := bptcBurst (natBits 4 r) (bitsOfBytes m)
    IO.println s!"bptc {hex r}{hexBytes m} {hexBytes (bytesOfBits burst)}"
    IO.println s!"bptc_dec_r {hexBytes (bytesOfBits burst)} {hex r}{hexBytes m}"
    if t < 100 then
      let bad := flipBit burst (1 + t % 97) -- R(3) at bit 0 is deliberately outside every codeword
      IO.println s!"bptc_dec_r {hexBytes (bytesOfBits bad)} {hex r}{hexBytes m}"
  -- SYNC, Data Type and LCSS constants; EMB and slot type fields, every value
  for (n, v) in syncPatterns do IO.println s!"sync {n} {hex v}"
  for (n, v) in dataTypes.filter (·.1 != "usbd") do IO.println s!"dtype {n} {hex v}"
  for (n, v) in lcssValues do IO.println s!"lcss {n} {hex v}"
  for i in List.range 8 do IO.println s!"lcss_seq {hex i} {hex (voiceLcss i)}"
  for cc in List.range 16 do
    for p in [false, true] do
      for l in List.range 4 do
        let d := cc * 8 + (if p then 4 else 0) + l
        let cw := embPdu cc p l
        IO.println s!"emb {hex d} {hex cw}"
        IO.println s!"emb_dec {hex cw} {hex d}"
        IO.println s!"emb_dec {hex (cw ^^^ (1 <<< ((cc + l) % 16)))} {hex (128 + d)}"
        IO.println s!"emb_dec {hex (cw ^^^ (1 <<< ((cc + l) % 16)) ^^^ (1 <<< ((cc + l + 7) % 16)))} {hex (256 + d)}"
    for dt in List.range 16 do
      let d := cc * 16 + dt
      let burst := slotTypeBurst cc dt
      IO.println s!"slottype {hex d} {hexBytes (bytesOfBits burst)}"
      IO.println s!"slot_dec {hexBytes (bytesOfBits burst)} {hex d}"
      IO.println s!"slot_dec {hexBytes (bytesOfBits (flipBit burst (98 + (cc + dt) % 10)))} {hex d}"
  for keyId in List.range 256 do
    for alg in List.range 8 do
      IO.println s!"privacy_field {hexBytes [alg, keyId]} {hex (privacyField alg keyId)}"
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
    for cc in List.range 16 do
      let field := rcField cc command
      IO.println s!"rc_field {hexBytes [cc, command]} {hexBytes field}"
      IO.println s!"rc_field_dec {hexBytes (cc :: field)} {hex command}"
  for info in List.range 2048 do
    IO.println s!"rc_info_decode {hex info} {rcInfoDecode info}"
  -- B.2.2.2: every command and every received word through the promised three-bit correction radius.
  for command in List.range 16 do
    let field := rcEncode command
    IO.println s!"rc_bptc_enc {hex command} {hex field}"
    for errors in rcErrorMasks3 do
      let received := field ^^^ errors
      let result := (rcDecode received).getD (4, 0)
      IO.println s!"rc_bptc_dec {hex received} {hex (16 * result.1 + result.2)}"
  -- Privacy: TS 102 361-1 DT 0 / CRC mask, FIPS 197 AES-256, documented MI/IV/OFB and AMBE parameter bits.
  let aesKey := List.range 32
  let aesPt := [0x00,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99,0xaa,0xbb,0xcc,0xdd,0xee,0xff]
  IO.println s!"aes256 {hexBytes (aesKey ++ aesPt)} {hexBytes (aes256Encrypt aesKey aesPt)}"
  let piMi := 0xcd6554e0
  let piDst := 91
  IO.println (s!"pi_header {hexBytes ([0x25, 5] ++ wordOctets piMi ++ [piDst >>> 16, piDst >>> 8 &&& 0xff, piDst &&& 0xff])} " ++
    s!"{hexBytes (privacyPiHeader 0x25 5 piMi piDst)}")
  let pi := privacyPiHeader 0x25 5 piMi piDst
  let piInfo := bptcBurst (List.replicate 4 false) (bitsOfBytes pi)
  let piSlot := slotTypeBurst 1 0
  let piSync := List.replicate 108 false ++ bitsOfNat 48 0xdff57d75df5d ++ List.replicate 108 false
  let piAir := (piInfo.zip piSlot |>.zip piSync).map fun p => p.1.1 || p.1.2 || p.2
  IO.println (s!"pi_burst {hexBytes ([1, 0x25, 5] ++ wordOctets piMi ++ [piDst >>> 16, piDst >>> 8 &&& 0xff, piDst &&& 0xff])} " ++
    s!"{hexBytes ((List.range 33).map fun i => boolsNat ((piAir.drop (8 * i)).take 8))}")
  for sf in [0, 1, 2, 17] do
    let iv := privacyIv piMi sf
    IO.println s!"aes_iv {hexBytes (wordOctets piMi ++ wordOctets sf)} {hexBytes iv}"
    for voice in List.range 6 do
      IO.println s!"aes_ks {hexBytes (aesKey ++ iv ++ [voice])} {hexBytes (privacyBurstKeystream aesKey iv voice)}"
  -- The C hook receives only the 216 voice bits. Put its result back around two different 48-bit centers: voice sync
  -- and an EMB/signalling sentinel. The center must be byte-for-byte unchanged.
  for voice in [0, 3] do
    let frames := (List.range 3).map fun f => (List.range 49).map fun i => ((i * 7 + f * 3 + voice) / 4) % 2 == 1
    let clear := frames.flatMap ambeEncode
    let iv := privacyIv piMi 2
    let center := if voice == 0 then [0x75,0x5f,0xd7,0xdf,0x75,0xf7] else [0xa5,0x5a,0x12,0x34,0x56,0xa5]
    let cipher := aesVoice aesKey iv voice frames
    IO.println s!"aes_voice {hexBytes (aesKey ++ iv ++ [voice] ++ center ++ clear)} {hexBytes (fullVoiceBurst cipher center)}"
  -- 6.1: VF(1), VF(2), VF(3) stay contiguous and in order around the 48-bit center.
  let orderedVoice := List.range 27
  let voiceCenter := [0x75, 0x5f, 0xd7, 0xdf, 0x75, 0xf7]
  let fullOrderedVoice := fullVoiceBurst orderedVoice voiceCenter
  IO.println s!"ambe_burst_join {hexBytes orderedVoice} {hexBytes orderedVoice}"
  IO.println s!"ambe_burst_split {hexBytes orderedVoice} {hexBytes orderedVoice}"
  IO.println s!"ambe_full_join {hexBytes (voiceCenter ++ orderedVoice)} {hexBytes fullOrderedVoice}"
  IO.println s!"ambe_full_split {hexBytes fullOrderedVoice} {hexBytes orderedVoice}"
  IO.println "ambe_voice_tx_order 123456 123456"
  IO.println "ambe_voice_rx_order 654321 654321"
  let silence := (bitsOfBytes [0xf8,0x01,0xa9,0x9f,0x8c,0xe0,0x80]).take 49
  let zeroed := (List.range 49).map fun i => i < 24 && i % 3 == 0
  let near := (List.range 49).map fun i => (i < 24 && i % 3 == 0) || i == 30
  let anyFrames := [silence, zeroed, near]
  let anyClear := anyFrames.flatMap ambeEncode
  IO.println s!"privacy_anytone {hexBytes ([0x12, 0x34, 2] ++ anyClear)} {hexBytes (anytoneBurst 0x1234 2 anyFrames)}"
  let motoFrames := (List.range 3).map fun f => (List.range 49).map fun i => (i + 2 * f) % 5 == 0
  let motoClear := motoFrames.flatMap ambeEncode
  let motoCipher := motoFrames.flatMap fun b => ambeEncode (motorolaFrame 0x2503 b)
  IO.println s!"privacy_moto {hexBytes ([0, 4, 5] ++ motoClear)} {hexBytes motoCipher}"
  -- B.2.4: 196 bits in air order, with a zero low nibble to finish the last hex octet.
  let packDibits (d : List Nat) := hexBytes ((List.range 25).map fun i =>
    ((d.drop (4 * i)).take 4 ++ (if i == 24 then [0, 0] else [])).foldl (fun a b => 4 * a + b) 0)
  let packInfo (b : List Bool) := hexBytes (bytesOfBits (b ++ List.replicate 4 false))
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
  -- B.1.1 and B.2.5 through the public hotspot frame conversion in both directions.
  let mut frameSeed := 1
  for i in List.range 503 do
    let (r12, s1) := randBytes frameSeed 12
    let (r1, s2) := randBytes s1 24
    frameSeed := s2
    let m12 := if i == 0 then List.replicate 12 0 else if i == 1 then List.replicate 12 255 else r12
    let m1 := if i == 0 then List.replicate 24 0 else if i == 1 then List.replicate 24 255 else r1
    let f12 := packInfo (rate12Encode m12)
    let f1 := packInfo (rate1Encode m1)
    IO.println s!"data12_frame {hexBytes m12} {f12}"
    IO.println s!"data12_decode {f12} {hexBytes m12}"
    IO.println s!"data1_frame {hexBytes m1} {f1}"
    IO.println s!"data1_decode {f1} {hexBytes m1}"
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
  -- Exhaust the first octet: PF and R do not change the six-bit FLCO classification.
  for first in List.range 256 do
    IO.println s!"lc_is_voice {hexBytes (first :: List.replicate 8 0)} {if isVoiceLc first then 1 else 0}"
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
  -- Part 2 supplementary-service CSBKs and Part 1 BS_Dwn_Act. The same typed fields are proved in Csbk.lean.
  let csbkWords := fun xs => hexBytes (xs.flatMap (T3Pdu.octets 4))
  let mut csbkIds := [(0, 1), (1, 0xffffff), (0x010203, 0xfdfefd), (0xffffff, 0x7fffff)]
  for _ in List.range 32 do
    let (r, s) := randBytes seed 6
    seed := s
    csbkIds := csbkIds.concat (T3Pdu.uint (r.take 3), T3Pdu.uint (r.drop 3))
  for etsi in [false, true] do
    for (dst, src) in csbkIds do
      let args := csbkWords [if etsi then 1 else 0, dst, src]
      IO.println s!"csbk_radio {args} {hexBytes (Csbk.wire (Csbk.radioRequest etsi dst src))}"
      if dst != 0 && dst != src then
        IO.println s!"csbk_radio_answer {args} {hexBytes (Csbk.wire (Csbk.radioAnswer etsi dst src))}"
  for (dst, src) in csbkIds do
    IO.println s!"csbk_call_alert {csbkWords [dst, src]} {hexBytes (Csbk.wire (Csbk.callAlert true src dst))}"
    for group in [false, true] do
      for fid in [0, 0x10, 0xff] do
        let args := csbkWords [if group then 1 else 0, fid, dst, src]
        IO.println s!"csbk_emergency {args} {hexBytes (Csbk.wire (Csbk.emergency group fid dst src))}"
  for src in [0, 1, 0x010203, 0x7fffff, 0xffffff] do
    IO.println s!"csbk_bs_activation {csbkWords [src]} {hexBytes (Csbk.wire (Csbk.bsActivation src))}"
  -- TS 102 361-3 7.2 compressed UDP/IPv4 headers. The port table is the C configuration under test.
  let indexedPort := fun id =>
    let value := BitVec.ofNat 7 id
    if h : value = 0 then UdpIp.Port.explicit 0 else UdpIp.Port.indexed value h
  let vectorPort := fun port =>
    if port == 5016 then indexedPort 1
    else if port == 5017 then indexedPort 2
    else if port == 4007 then indexedPort 98
    else UdpIp.Port.explicit (BitVec.ofNat 16 port)
  let udpcHeader := fun (ipId said daid : Nat) (source destination : UdpIp.Port) =>
    { identification := BitVec.ofNat 16 ipId
      said := BitVec.ofNat 4 said
      daid := BitVec.ofNat 4 daid
      opcode := .udpIPv4
      source
      destination }
  let udpcArgs := fun ipId said daid sourcePort destinationPort =>
    T3Pdu.octets 2 ipId ++ [16 * said + daid] ++
      T3Pdu.octets 2 sourcePort ++ T3Pdu.octets 2 destinationPort
  let udpcBytes := fun (h : UdpIp.Header) => h.encode.bytes.map BitVec.toNat
  -- Every value in both address-ID fields, with the two standard port IDs.
  for said in List.range 16 do
    for daid in List.range 16 do
      let h := udpcHeader 0x1234 said daid (indexedPort 1) (indexedPort 2)
      IO.println s!"udpc_encode {hexBytes (udpcArgs 0x1234 said daid 5016 5017)} {hexBytes (udpcBytes h)}"
  -- All four indexed/explicit extension layouts and every configured port ID.
  for (sourcePort, destinationPort) in
      [(5016, 5016), (5017, 5016), (4007, 4007), (6000, 5016), (5016, 6000), (50000, 161)] do
    let h := udpcHeader 7 0 0 (vectorPort sourcePort) (vectorPort destinationPort)
    IO.println s!"udpc_round {hexBytes (udpcArgs 7 0 0 sourcePort destinationPort)} {hexBytes (udpcBytes h)}"
  -- The full transmit path derives each defined SAID/DAID from the packet addresses.
  for (group, sourcePeripheral, destinationPeripheral) in
      [(false, false, false), (false, true, false), (false, false, true),
       (false, true, true), (true, true, false)] do
    let said := if sourcePeripheral then 1 else 0
    let daid := if group then 2 else if destinationPeripheral then 1 else 0
    let h := udpcHeader 9 said daid (.explicit 50000) (.explicit 161)
    let args := [if group then 1 else 0, if sourcePeripheral then 1 else 0,
      if destinationPeripheral then 1 else 0] ++ T3Pdu.octets 2 9 ++
      T3Pdu.octets 2 50000 ++ T3Pdu.octets 2 161
    IO.println s!"udpc_path {hexBytes args} {hexBytes (udpcBytes h ++ [0xaa])}"
  -- Production transmit never creates these reserved or unconfigured IDs. Record the receive API's observation.
  let observedPort := fun p => match p with
    | UdpIp.Port.explicit number => number.toNat
    | UdpIp.Port.indexed id _ =>
      if id.toNat == 1 then 5016 else if id.toNat == 2 then 5017
      else if id.toNat == 98 then 4007 else 0x8000 + id.toNat
  let observedIp := fun network llid => network * 2^24 + llid
  let observe := fun group (h : UdpIp.Header) =>
    let sourceIp := observedIp (if h.said.toNat == 1 then 13 else 12) 0x010203
    let destinationIp := observedIp (if group then 225 else if h.daid.toNat == 1 then 13 else 12) 0x040506
    [1] ++ T3Pdu.octets 2 (observedPort h.source) ++ T3Pdu.octets 2 (observedPort h.destination) ++
      T3Pdu.octets 4 sourceIp ++ T3Pdu.octets 4 destinationIp ++ [1, 0xaa]
  for (group, h) in
      [(false, udpcHeader 0x2345 2 3 (indexedPort 3) (indexedPort 95)),
       (false, udpcHeader 0x2345 12 12 (indexedPort 127) (indexedPort 98)),
       (true, udpcHeader 0x2345 15 15 (indexedPort 95) (indexedPort 127))] do
    IO.println s!"udpc_decode_observe {hexBytes ((if group then 1 else 0) :: udpcBytes h ++ [0xaa])} {hexBytes (observe group h)}"
  -- Packet block counts, POC and BF, with the optional P_HEAD counted as an additional header.
  for rate in [7, 8, 10] do
    let maxLength := if rate == 10 then 596 else 608
    for length in [1:maxLength + 1] do
      for additional in [0, 1] do
        let some l := DataPdu.unconfirmedLayout length rate additional | unreachable!
        let packetBursts := 1 + additional + l.blocks
        let confirmedPer := DataPdu.confirmedDataOctets rate
        let confirmedBlocks := DataPdu.blocksFor length confirmedPer
        let expected := [DataPdu.blockOctets rate, packetBursts, confirmedPer, confirmedBlocks,
          packetBursts + 2, packetBursts + 1, packetBursts, l.blocksToFollow, l.padOctets]
        IO.println s!"pdata_counts {hexBytes (T3Pdu.octets 2 length ++ [rate, additional])} {hexBytes expected}"
  -- The data-service boundary: Annex A receive ownership, raw short data, replies, transparent burst lists,
  -- unconfirmed UDP forwarding, request results, and the product emergency-alarm admission policy.
  let serviceIds := fun own tg src dst group member =>
    T3Pdu.octets 3 own ++ T3Pdu.octets 3 tg ++ T3Pdu.octets 3 src ++ T3Pdu.octets 3 dst ++
      [if group then 1 else 0, if member then 1 else 0]
  for (src, dst, group, member) in
      [(0x040506, 0x010203, false, false), (0x010203, 0x010203, false, false),
       (0x040506, 0x0a0b0c, true, false), (0x040506, 0x111111, true, true),
       (0x040506, 0x111111, true, false), (0x040506, 0xffffff, true, false)] do
    let args := serviceIds 0x010203 0x0a0b0c src dst group member
    let accepted := DataPdu.serviceForUs 0x010203 0x0a0b0c src dst group member
    IO.println s!"pdata_service_for_us {hexBytes args} {hexBytes [if accepted then 1 else 0]}"
  let shortData := [0xaa, 0xbb, 0xcc]
  for group in [false, true] do
    let args := [if group then 1 else 0] ++ T3Pdu.octets 3 0x010203 ++ T3Pdu.octets 3 0x040506 ++ shortData
    IO.println s!"pdata_service_short {hexBytes args} {hexBytes (DataPdu.serviceShortCurrent group 0x010203 0x040506 shortData)}"
  IO.println "pdata_service_bursts 00 010206021234070356789a"
  let replyArgs := fun src dst group request result =>
    (serviceIds 0x010203 0x0a0b0c src dst group false).dropLast ++ [if request then 1 else 0, result]
  for (src, dst, group, request, result, queued, response) in
      [(0x040506, 0x010203, false, true, 4, 1, 0x83),
       (0x040506, 0x010203, false, true, 5, 1, 0x4b),
       (0x040506, 0x0a0b0c, true, true, 4, 0, 0),
       (0x040506, 0x111111, false, true, 4, 0, 0),
       (0x040506, 0x010203, false, false, 4, 0, 0)] do
    let output := [queued, response] ++ T3Pdu.octets 3 (if queued == 1 then src else 0)
    IO.println s!"pdata_service_reply {hexBytes (replyArgs src dst group request result)} {hexBytes output}"
  IO.println "pdata_service_queue_reply 00 07"
  let servicePreambles := 2
  for group in [false, true] do
    let ipId := 0
    let args := [if group then 1 else 0, servicePreambles] ++ T3Pdu.octets 2 ipId ++
      T3Pdu.octets 3 0x010203 ++ T3Pdu.octets 3 0x040506 ++
      T3Pdu.octets 2 50000 ++ T3Pdu.octets 2 161 ++ [0xaa]
    let output := [DataPdu.serviceUdpBursts servicePreambles 1, 2, 4, if group then 1 else 0] ++ T3Pdu.octets 3 0x010203 ++
      T3Pdu.octets 3 0x040506 ++ [7] ++ T3Pdu.octets 2 50000 ++ T3Pdu.octets 2 161 ++ [1, 0xaa]
    IO.println s!"pdata_service_udp {hexBytes args} {hexBytes output}"
  IO.println "pdata_service_udp_states 00 0203040404"
  let chainPayloadLengths := [1, 2, 3]
  let chainBursts := chainPayloadLengths.map fun n => 1 + DataPdu.blocksFor (20 + 8 + n) 12
  let chainTotal := 16 + chainBursts.foldl (· + ·) 0
  IO.println s!"pdata_service_ip_chain 00 {hexBytes [3, chainTotal, chainTotal - 1, chainTotal - 16, 3, 0xa1, 0xb2, 0xc3]}"
  for (enabled, delivery) in [(true, [2, 2, 2]), (true, [1, 2, 2]), (true, [2, 1, 2]), (false, [2, 2, 2])] do
    IO.println s!"pdata_service_ip_chain_policy {hexBytes ((if enabled then 1 else 0) :: delivery)} {hexBytes [DataPdu.serviceIpChainTaken enabled delivery]}"
  IO.println s!"pdata_service_emergency_tx {hexBytes (T3Pdu.octets 3 1 ++ T3Pdu.octets 3 2 ++ [1, 0, 3])} 01c3"
  let emergencyRx := fun target source group member fid =>
    T3Pdu.octets 3 1 ++ T3Pdu.octets 3 9 ++ T3Pdu.octets 3 target ++ T3Pdu.octets 3 source ++
      [if group then 1 else 0, if member then 1 else 0, fid]
  for (target, source, group, member, fid, result) in
      [(9, 2, true, false, 0, 3), (10, 2, true, false, 0, 2),
       (0xffffff, 2, true, false, 0x10, 3), (1, 2, false, false, 0, 3),
       (1, 2, false, false, 1, 0)] do
    let eventSource := if result % 2 == 1 then source else 0
    IO.println s!"pdata_service_emergency_rx {hexBytes (emergencyRx target source group member fid)} {hexBytes ([result] ++ T3Pdu.octets 3 eventSource)}"
  -- Full IPv4/UDP builders and both reconstruction views. Each vector carries its initial IPv4 ID so vectors are independent.
  let payload := [0xaa, 0xbb, 0xcc]
  let sourceIp := 0x0c040506
  for (group, identification) in [(false, 0), (true, 1)] do
    let destinationIp := if group then 0xe1010203 else 0x0c010203
    let ttl := if group then 1 else 64
    let wire := UdpIp.udpIpv4 sourceIp destinationIp identification ttl 50000 161 payload
    let observed := [1, 1, 1, 17, ttl, 11, 3] ++ T3Pdu.octets 2 50000 ++ T3Pdu.octets 2 161 ++
      T3Pdu.octets 4 sourceIp ++ T3Pdu.octets 4 destinationIp ++ payload
    IO.println s!"pdata_full_udp {hexBytes ([if group then 1 else 0] ++ T3Pdu.octets 2 identification)} {hexBytes (wire ++ observed)}"
  let otherPayload := [8, 0, 0, 0]
  let otherDst := 0x0c010203
  let otherWire := UdpIp.ipv4Packet sourceIp otherDst 2 64 1 otherPayload
  let otherObserved := [1, 0, 1, 64, 4] ++ T3Pdu.octets 4 sourceIp ++ T3Pdu.octets 4 otherDst ++ otherPayload
  IO.println s!"pdata_full_ip {hexBytes (T3Pdu.octets 2 2)} {hexBytes (otherWire ++ otherObserved)}"
  IO.println s!"pdata_compress_policy 00 {hexBytes [0, 1, 1, 0]}"
  for first in [0, 1] do
    for ns in List.range 8 do
      let lc := [0x30, 0, 1, 2, 3, 4, 5, 6, 0x40 + 0x20 * first + ns]
      let full := lc ++ (rsParity lc).map (· ^^^ 0x99)
      IO.println s!"pdata_terminator {hexBytes [first, ns]} {hexBytes full}"
  -- The ETSI part of data privacy is the optional P_HEAD transport, not its proprietary cipher.
  IO.println s!"pdata_privacy_round 03 {hexBytes [3, 1, 1, 1, 1, 1, 4, 1, 1, 3, 0, 0, 0, 0, 0, 1, 0xaa]}"
  IO.println s!"pdata_privacy_block 00 00"
  -- Known C deviation: the spec model rejects this mixed Data Type sequence; current receive completes it.
  IO.println s!"pdata_mixed_observe 00 {hexBytes [1, 26, 8]}"
  -- Data headers: typed round trips are proved in DataPdu; these vectors exercise the C builders and parser.
  let dataHeader := DataPdu.encode
  for sap in List.range 16 do
    for group in [0, 1] do
      for rate in [7, 8, 10] do
        let block := if rate == 7 then 12 else if rate == 8 then 18 else 24
        let pad := block - 5
        let h := DataPdu.Header.unconfirmed group 0 pad sap 0x010203 0x040506 1 1 0
        IO.println s!"datah_u_build {hexBytes [sap, group, rate]} {hexBytes (dataHeader h)}"
    for rate in [7, 8, 10] do
      let block := if rate == 7 then 10 else if rate == 8 then 16 else 22
      let pad := block - 5
      for ns in List.range 8 do
        for first in [0, 1] do
          let h := DataPdu.Header.confirmed 0 1 pad sap 0x010203 0x040506 first 1 0 ns 8
          IO.println s!"datah_c_build {hexBytes [sap, rate, ns, first]} {hexBytes (dataHeader h)}"
    for (cls, kind) in DataPdu.responseKinds do
      for status in List.range 8 do
        let flags := if cls == 2 then 1 else 0
        let h := DataPdu.Header.response sap 0x010203 0x040506 flags cls kind status
        IO.println s!"datah_r_build {hexBytes [sap, cls, kind, status, flags]} {hexBytes (dataHeader h)}"
    for alg in List.range 8 do
      let h := DataPdu.Header.proprietary sap 0x10 ((16 * alg + 1) * 2^56)
      IO.println s!"datah_p_build {hexBytes [sap, alg]} {hexBytes (dataHeader h)}"
  for group in [0, 1] do
    for ask in [0, 1] do
      let a := if group == 0 then ask else 0
      let h := DataPdu.Header.short 13 group a 1 10 0x010203 0x040506 3 0 1 56
      IO.println s!"datah_dd_build {hexBytes [group, ask]} {hexBytes (dataHeader h)}"
    let h := DataPdu.Header.udt 26 group 0 0 0 5 0x010203 0x040506 0 1 0
    IO.println s!"datah_udt_build {hex group} {hexBytes (dataHeader h)}"
  for rate in [7, 8, 10] do
    IO.println s!"datah_u_assemble {hex rate} {hexBytes [1, 1, rate, 0xaa]}"
    IO.println s!"datah_c_assemble {hex rate} {hexBytes [1, 1, rate, 0xaa]}"
  for h in DataPdu.samples do
    IO.println s!"datah_parse {hexBytes (dataHeader h)} {hexBytes (DataPdu.observation h)}"
  let badDpf := T3Pdu.appendCrc T3Pdu.dataMask
    (T3Pdu.octets 10 (T3Pdu.pack [1, 1, 2, 4, 72] [0, 0, 0, 4, 0]))
  IO.println s!"datah_bad_dpf {hexBytes badDpf} 03"
  let badBf := dataHeader (.confirmed 0 1 0 4 0x010203 0x040506 1 65 0 0 8)
  IO.println s!"datah_bad_bf {hexBytes badBf} 0003"
  let badPad := dataHeader (.unconfirmed 0 0 31 4 0x010203 0x040506 1 1 0)
  IO.println s!"datah_bad_pad {hexBytes badPad} 0003"
  let response34 := dataHeader (.response 4 0x010203 0x040506 1 2 0 0)
  let response34Block := lastDataBlock (List.replicate 14 0xff) 18 none
  IO.println s!"datah_bad_response_rate34 {hexBytes (response34 ++ response34Block)} 00010e"
  -- Tier III vectors carry API values as fixed-width words and PDU bytes as transmitted.
  let t3words := fun xs => hexBytes (xs.flatMap (T3Pdu.octets 4))
  let t3CsbkWords := fun (xs : List Nat) => t3words (T3Pdu.uint (xs.take 4) :: xs.drop 4)
  let mut t3seed := 0x36104
  let edges := fun (bounds : List (Nat × Nat)) =>
    let lo := bounds.map Prod.fst
    let hi := bounds.map Prod.snd
    lo :: hi :: ((bounds.zipIdx).map fun ((_, v), i) => lo.set i v)
  let sample := fun seed (bounds : List (Nat × Nat)) => Id.run do
    let mut state := seed
    let mut values := []
    for (lo, hi) in bounds do
      let (r, s) := randBytes state 3
      state := s
      values := values.concat (lo + T3Pdu.uint r % (hi - lo + 1))
    return (values, state)
  let emitCsbk := fun op lb xs => do
    let pdu := T3Pdu.csbk op lb xs
    let args := t3CsbkWords ([op, lb, 0, 0] ++ xs)
    let decoded := t3CsbkWords (T3Pdu.readCsbk pdu)
    IO.println s!"t3_csbk_build {args} {hexBytes pdu}"
    IO.println s!"t3_csbk_round {args} {decoded}"
    IO.println s!"t3_csbk_parse {hexBytes pdu} {decoded}"
  let addr := [(0, 0xFFFFFF), (0, 0xFFFFFF)]
  for op in [25, 28, 31, 32, 33, 34, 35, 40, 48, 49, 50, 51, 52, 53, 54, 55, 56] do
    let maxima := match op with
      | 25 => [1, 1, 7, 1, 1, 24, 3, 15, 1, 15, 65535, 0xFFFFFF]
      | 28 => [127, 1, 1, 1, 3, 15, 0xFFFFFF, 0xFFFFFF]
      | 31 => [127, 1, 15, 15, 0xFFFFFF, 0xFFFFFF]
      | 32 | 33 | 34 | 35 => [127, 255, 0xFFFFFF, 0xFFFFFF]
      | 40 => [7, 16383, 1, 15, 65535, 0xFFFFFF]
      | _ => [4095, 1] ++ (if [48, 53, 54].contains op then [] else [1]) ++ [1, 1, 0xFFFFFF, 0xFFFFFF]
    let bounds := maxima.map (0, ·)
    for lb in (if op == 40 || op >= 48 then [0, 1] else [1]) do
      for xs in edges bounds do
        emitCsbk op lb xs
      for _ in List.range 32 do
        let (xs, s) := sample t3seed bounds
        t3seed := s
        emitCsbk op lb xs
  for (op, reasons) in [(32, [T3Pdu.regAccepted, T3Pdu.regDenied, 0x2a, 0x60, 0x63, 0x65, 0xa0, 0xa1, 0xe0]),
                        (33, [T3Pdu.msAccepted, 0x13, 0x47, 0x48]),
                        (34, [0x20, 0x60, 0xa1, 0xe0]), (35, [T3Pdu.msAccepted, 0x16])] do
    for reason in reasons do
      emitCsbk op 1 [0x35, reason, 0x010203, 0xfffec6]
  emitCsbk 31 1 (T3Pdu.registration 0 0 0 0 0 0x2345 0x010203)
  for (targetKind, uab, dst) in [(0, 0, 0xffff), (1, 0, 0x010305), (2, 2, 0xfffed7)] do
    for opts in [0, 1, 7, 8, 15] do
      emitCsbk 31 1 (T3Pdu.registration 1 (opts / 8) (opts % 8) targetKind uab dst 0x010203)
  for status in List.range 128 do
    let supp := status / 8 % 2
    emitCsbk 31 1 (T3Pdu.statusRequest (status / 4 % 2) supp status 0 (supp * 3) 0x021983 0x010203)
  for flag in [0, 1] do
    for tg in [0, 1] do
      emitCsbk 40 1 [7, 0, 1, 15, 0x2345, T3Pdu.siteInfo flag tg]
  for mask in [0, T3Pdu.csbkMask, T3Pdu.mbcMask, T3Pdu.dataMask] do
    for i in List.range 34 do
      let (r, s) := randBytes t3seed 10
      t3seed := s
      let bytes := if i <= 1 then List.replicate 10 (255 * i) else r
      let wire := T3Pdu.appendCrc mask bytes
      let maskHex := hexBytes (T3Pdu.octets 2 mask)
      IO.println s!"t3_crc_append {maskHex}{hexBytes bytes} {hexBytes wire}"
      for corrupt in [wire, wire.set (i % 12) (wire[i % 12]! ^^^ (1 <<< (i % 8)))] do
        IO.println s!"t3_crc_ok {maskHex}{hexBytes corrupt} {if T3Pdu.crcOk mask corrupt then 1 else 0}"
      IO.println s!"t3_crc_ok {hexBytes (T3Pdu.octets 2 (mask ^^^ 1))}{hexBytes wire} 0"
  for op in [40, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57] do
    let bounds := [(0, if op == 40 then 0 else 15), (0, 4095),
      (0, 1023), (0, 7999), (0, 1023), (0, 7999)]
    let mut cases := edges bounds ++ [[10 * (if op == 40 then 0 else 1), 0x135, 450, 1, 999, 7999]]
    for _ in List.range 32 do
      let (xs, s) := sample t3seed bounds
      t3seed := s
      cases := cases.concat xs
    for xs in cases do
      let wire := T3Pdu.cdef op xs[0]! xs[1]! xs[2]! xs[3]! xs[4]! xs[5]!
      let args := t3words [op, xs[0]!, 0, xs[1]!, T3Pdu.hertz xs[2]! xs[3]!, T3Pdu.hertz xs[4]! xs[5]!]
      let decoded := t3words (T3Pdu.readCdef op wire)
      IO.println s!"t3_cdef_build {args} {hexBytes wire}"
      IO.println s!"t3_cdef_round {args} {decoded}"
      IO.println s!"t3_cdef_parse {hexBytes (op :: wire)} {decoded}"
  let hzBounds := [(0, 1023), (0, 8191)]
  let mut hzCases := edges hzBounds ++ [[50, 0], [450, 1], [999, 2], [999, 7999]]
  for _ in List.range 32 do
    let (xs, s) := sample t3seed hzBounds
    t3seed := s
    hzCases := hzCases.concat xs
  for xs in hzCases do
    IO.println s!"t3_cdef_hz {t3words xs} {hex (T3Pdu.hertz xs[0]! xs[1]!)}"
  -- Tier III Annex C channel plans and clauses 6.2-6.4 system/access helpers.
  for code in List.range 16 do
    IO.println s!"t3_rest_sep_build {t3words [code]} {hex (T3Rest.sepHz code)}"
  for xs in [[450000000, 1, 0, 0, 5000000, 1], [450000000, 1, 3, 1, 5000000, 4094],
             [450000000, 100, 7, 0, 5000000, 99], [0, 1, 0, 0, 0, 1],
             [1000000, 1, 0, 0, 2000000, 1]] do
    IO.println s!"t3_rest_fixed_build {t3words xs} {t3words
      (T3Rest.fixedLookup xs[0]! xs[1]! xs[2]! (xs[3]! != 0) xs[4]! xs[5]!)}"
  for code in List.range 65536 do
    if code % 257 == 0 || code < 16 || code >= 65520 then
      let s := T3Rest.sysSplit code
      for dmrla in [0, 1, 4, 12] do
        IO.println s!"t3_rest_syscode_build {t3words [code, dmrla]} {t3words
          (s ++ [T3Rest.sysJoin s[0]! s[1]! s[2]! s[3]!, T3Rest.sysArea code dmrla,
                 T3Rest.responseCheck code])}"
  for xs in [[0, 0, 0], [1, 0x010203, 0x010203], [8, 0x0102aa, 0x0102ba],
             [11, 0x010203, 0x010203], [14, 0x010203, 0x010203],
             [24, 0xabcdef, 0xabcdef], [31, 0xabcdef, 0xabcdef], [24, 1, 2]] do
    IO.println s!"t3_rest_access_build {t3words xs} {t3words
      [if T3Rest.maskMatch xs[0]! xs[1]! xs[2]! then 1 else 0,
       T3Rest.nwaitFrames xs[0]!, T3Rest.backoffFrames xs[0]!]}"
  for xs in [[0, 0, 0, 1, 0, 0, 0], [0xffff, 0, 0, 3, 0, 0, 0],
             [0x9555, 2, 5, 1, 0x155, 0, 1], [0x9555, 2, 5, 2, 0x155, 0, 1],
             [0x9555, 1, 5, 1, 0x155, 0, 1]] do
    IO.println s!"t3_rest_authorize_build {t3words xs} {hex
      (T3Rest.authorize xs[0]! xs[1]! xs[2]! xs[3]! xs[4]! xs[5]! xs[6]!)}"
  for (key, challenge, psn) in [
      (List.range 16, 0x010203, 0),
      (List.replicate 16 0, 0, 0),
      (List.replicate 16 255, 0xfffcdf, 0x123456)] do
    IO.println s!"t3_rest_auth_build {hexBytes (key ++ T3Pdu.octets 3 challenge ++ T3Pdu.octets 3 psn)} {hex
      (T3Rest.authResponse key challenge psn)}"
  for control in [0, 1] do
    for model in List.range 4 do
      let siteWidth := T3Pdu.siteWidth model
      let bounds := [(0, 2^(12 - siteWidth) - 1), (0, 2^siteWidth - 1), (0, 1), (0, 511)]
      let mut cases := edges bounds
      for _ in List.range 16 do
        let (xs, s) := sample t3seed bounds
        t3seed := s
        cases := cases.concat xs
      for xs in cases do
        let netSite := T3Pdu.netSite model xs[0]! xs[1]!
        let wire := T3Pdu.sysParms control model netSite xs[2]! xs[3]!
        let args := t3words [control, model, netSite, xs[2]!, xs[3]!]
        IO.println s!"t3_sys_build {args} {hex wire}"
        IO.println s!"t3_sys_round {args} {t3words (T3Pdu.readSysParms wire)}"
        IO.println s!"t3_sys_parse {hex wire} {t3words (T3Pdu.readSysParms wire)}"
  for op in (List.range 16).filter (fun op => op != 2 && op != 3) do
    IO.println s!"t3_sys_parse {hex (op <<< 24)} rejected"
  for op in [26, 27] do
    let bounds := [(0, 1), (0, 1), (0, if op == 27 then 0 else 1), (0, 1), (0, 7)] ++
      addr ++ [(0, 31), (1, 4), (0, 1)]
    let mut cases := edges bounds
    for _ in List.range 32 do
      let (xs, s) := sample t3seed bounds
      t3seed := s
      cases := cases.concat xs
    for xs in cases do
      let wire := T3Pdu.udtHeader op xs[0]! xs[1]! xs[2]! xs[3]! xs[4]! xs[5]! xs[6]! xs[7]! xs[8]! xs[9]!
      let args := t3words (op :: xs)
      let decoded := t3words (T3Pdu.readUdtHeader wire)
      IO.println s!"t3_udth_build {args} {hexBytes wire}"
      IO.println s!"t3_udth_round {args} {decoded}"
      IO.println s!"t3_udth_parse {hexBytes wire} {decoded}"
    let wire := T3Pdu.udtHeader op 0 0 0 0 4 0x010203 0x040506 0 1 0
    IO.println s!"t3_udth_parse {hexBytes (wire.set 11 (wire[11]! ^^^ 1))} rejected"
  -- Table 7.28 reserves this bit even if the shared header's outbound flag is set.
  IO.println s!"t3_udth_build_finding {t3words [27, 0, 0, 1, 0, 4, 0x010203, 0x040506, 0, 1, 0]} {hexBytes
    (T3Pdu.udtHeader 27 0 0 1 0 4 0x010203 0x040506 0 1 0)}"
  for len in List.range' 1 46 do
    let (r, s) := randBytes t3seed len
    t3seed := s
    for (fill, bytes) in [(0, List.replicate len 0), (255, List.replicate len 255), (len * 3, r)] do
      let (n, pad, wire) := T3Pdu.udtBlocks bytes fill
      IO.println s!"t3_udt_pack {hexBytes (fill :: bytes)} {hexBytes (n :: pad :: wire)}"
      for i in List.range n do
        let p := 12 * i + len % 12
        let corrupt := wire.set p (wire[p]! ^^^ (1 <<< (len % 8)))
        IO.println s!"t3_udt_crc {hexBytes corrupt} {if T3Pdu.crcOk 0 corrupt then 1 else 0}"
      IO.println s!"t3_udt_crc {hexBytes wire} {if T3Pdu.crcOk 0 wire then 1 else 0}"
  for len in [10, 12] do
    for _ in [0:500] do
      let (m, s) := randBytes seed len
      seed := s
      IO.println s!"crcccitt {hexBytes m} {hex (crcCcitt (bitsOfBytes m))}"
