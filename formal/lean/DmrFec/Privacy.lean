-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Crc
/-!
Privacy vectors. TS 102 361-1 V2.7.1 defines the PI header's Data Type 0, BPTC(196,96),
CRC-CCITT and mask 0x6969 (6.2, 9.3.6, B.1.1, B.3.8, B.3.12), but reserves its 80
information bits. The byte layout, MI sequence and AMBE use below restate docs/spec/dmr-voice.md 5.
AES-256 is FIPS 197; OFB is NIST SP 800-38A 6.4.
-/
namespace DmrFec

def privacyPiHeader (alg keyId : Nat) (mi dst : Nat) : List Nat :=
  let p := [alg, 0x10, keyId, mi >>> 24, mi >>> 16 &&& 0xff, mi >>> 8 &&& 0xff, mi &&& 0xff,
            dst >>> 16 &&& 0xff, dst >>> 8 &&& 0xff, dst &&& 0xff]
  let c := crcCcitt (bitsOfBytes p) ^^^ 0x6969
  p ++ [c >>> 8, c &&& 0xff]

def aesSbox : Array Nat := #[
  0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76,
  0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0,
  0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15,
  0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75,
  0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84,
  0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf,
  0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8,
  0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2,
  0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73,
  0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb,
  0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79,
  0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08,
  0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a,
  0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e,
  0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf,
  0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16]

def aesXtime (x : Nat) : Nat := ((x * 2) ^^^ (if x >= 0x80 then 0x1b else 0)) &&& 0xff

def aesKeyExpand (key : List Nat) : Array Nat := Id.run do
  let mut w := key.toArray
  let mut rcon := 1
  for i in [8:60] do
    let j := 4 * (i - 1)
    let mut t := #[w[j]!, w[j + 1]!, w[j + 2]!, w[j + 3]!]
    if i % 8 == 0 then
      t := #[aesSbox[t[1]!]! ^^^ rcon, aesSbox[t[2]!]!, aesSbox[t[3]!]!, aesSbox[t[0]!]!]
      rcon := aesXtime rcon
    else if i % 8 == 4 then
      t := t.map fun x => aesSbox[x]!
    for k in [0:4] do
      w := w.push (w[4 * (i - 8) + k]! ^^^ t[k]!)
  return w

def aes256Encrypt (key block : List Nat) : List Nat := Id.run do
  let w := aesKeyExpand key
  let mut s := Array.ofFn fun i : Fin 16 => block.getD i 0 ^^^ w[i]!
  for r in [1:15] do
    let mut t := Array.replicate 16 0
    for c in [0:4] do
      for row in [0:4] do
        t := t.set! (4 * c + row) aesSbox[s[4 * ((c + row) % 4) + row]!]!
    if r != 14 then
      for c in [0:4] do
        let j := 4 * c
        let a0 := t[j]!
        let a1 := t[j + 1]!
        let a2 := t[j + 2]!
        let a3 := t[j + 3]!
        let all := a0 ^^^ a1 ^^^ a2 ^^^ a3
        t := t.set! j (a0 ^^^ all ^^^ aesXtime (a0 ^^^ a1))
        t := t.set! (j + 1) (a1 ^^^ all ^^^ aesXtime (a1 ^^^ a2))
        t := t.set! (j + 2) (a2 ^^^ all ^^^ aesXtime (a2 ^^^ a3))
        t := t.set! (j + 3) (a3 ^^^ all ^^^ aesXtime (a3 ^^^ a0))
    for i in [0:16] do
      s := s.set! i (t[i]! ^^^ w[16 * r + i]!)
  return s.toList

def privacyMiBit (w : Nat) : Nat := popcount (w &&& 0x80200003) % 2
def privacyMiNext (w : Nat) : Nat :=
  (List.range 32).foldl (fun x _ => ((x <<< 1) &&& 0xffffffff) + privacyMiBit x) w

def privacyMiAdvance (w n : Nat) : Nat := (List.range n).foldl (fun x _ => privacyMiNext x) w
def wordOctets (w : Nat) : List Nat := [w >>> 24, w >>> 16 &&& 0xff, w >>> 8 &&& 0xff, w &&& 0xff]
def privacyIv (mi sf : Nat) : List Nat :=
  let w := privacyMiAdvance mi sf
  (List.range 4).flatMap fun i => wordOctets (privacyMiAdvance w i)

def aesOfb (key iv : List Nat) (blocks : Nat) : List Nat := Id.run do
  let mut b := iv
  let mut out := []
  for _ in [0:blocks] do
    b := aes256Encrypt key b
    out := out ++ b
  return out

def privacyBurstKeystream (key iv : List Nat) (voiceIndex : Nat) : List Nat :=
  let first := 16 + (voiceIndex % 6) * 21
  (aesOfb key iv 9).drop first |>.take 21

def boolNat (b : Bool) : Nat := if b then 1 else 0
def boolsNat (bs : List Bool) : Nat := bs.foldl (fun x b => 2 * x + boolNat b) 0
def bitsOctets (bs : List Bool) : List Nat :=
  (List.range ((bs.length + 7) / 8)).map fun i =>
    let chunk := (bs.drop (8 * i)).take 8
    boolsNat (chunk ++ List.replicate (8 - chunk.length) false)

def ambeGolay23 (data : Nat) : Nat := Id.run do
  let mut r := data <<< 11
  for j in [0:12] do
    let i := 22 - j
    if (r &&& (1 <<< i)) != 0 then r := r ^^^ (0xc75 <<< (i - 11))
  return (data <<< 11) ||| r

def ambeC1Mask (u0 : Nat) : Nat := Id.run do
  let mut p := u0 <<< 4
  let mut m := 0
  for _ in [0:23] do
    p := (173 * p + 13849) &&& 0xffff
    m := (m <<< 1) + (p >>> 15)
  return m

def ambeEncode (bits : List Bool) : List Nat :=
  let u0 := boolsNat (bits.take 12)
  let c0 := (ambeGolay23 u0 <<< 1) + popcount (ambeGolay23 u0) % 2
  let seq := bitsOfNat 24 c0 ++ bitsOfNat 23 (ambeGolay23 (boolsNat ((bits.drop 12).take 12)) ^^^ ambeC1Mask u0) ++
             (bits.drop 24).take 25
  let air := (List.range 72).map fun n => seq.getD (18 * (n % 4) + n / 4) false
  bitsOctets air

def xorParamBits (bits : List Bool) (ks : List Nat) : List Bool :=
  (List.range 49).map fun i => (bits.getD i false) != ((ks.getD (i / 8) 0 >>> (7 - i % 8)) % 2 == 1)

def aesVoice (key iv : List Nat) (voiceIndex : Nat) (frames : List (List Bool)) : List Nat :=
  let ks := privacyBurstKeystream key iv voiceIndex
  (frames.zipIdx).flatMap fun p => ambeEncode (xorParamBits p.1 ((ks.drop (7 * p.2)).take 7))

def anytoneWord (key : Nat) : Nat :=
  ((key ^^^ 0xffff) &&& 0xf0f0) ||| (((((key >>> 8) + 8) &&& 0x0f)) <<< 8) ||| ((key + 8) &&& 0x0f)

def anytoneClear (bits : List Bool) : Bool :=
  let silence := bitsOfBytes [0xf8, 0x01, 0xa9, 0x9f, 0x8c, 0xe0, 0x80] |>.take 49
  bits == silence || ((List.range 20).all fun i => !(bits.getD (24 + i) false))

def anytoneFrame (key position : Nat) (bits : List Bool) : List Bool :=
  if anytoneClear bits then bits else
    let k := anytoneWord key
    (List.range 49).map fun i => (bits.getD i false) != ((k >>> (15 - ((position + i) % 16))) % 2 == 1)

def anytoneBurst (key voiceIndex : Nat) (frames : List (List Bool)) : List Nat :=
  (frames.zipIdx).flatMap fun p => ambeEncode (anytoneFrame key ((voiceIndex * 3 + p.2) * 49) p.1)

def motorolaFrame (word : Nat) (bits : List Bool) : List Bool :=
  let k := ((word &&& 0xff0f) <<< 32) ||| (word <<< 16) ||| word
  (List.range 49).map fun i => if i < 48 then (bits.getD i false) != ((k >>> (47 - i)) % 2 == 1)
                                else bits.getD i false

def fullVoiceBurst (voice center : List Nat) : List Nat :=
  let vb := bitsOfBytes voice
  bitsOctets (vb.take 108 ++ bitsOfBytes center ++ vb.drop 108)

end DmrFec
