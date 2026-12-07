-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Spec

/-! TS 102 361-1 V2.7.1 B.3.9, B.3.10, B.3.12, B.3.13 and B.2.2.2 (RC info only). -/
namespace DmrFec

/-- B.3.9, figures B.8AA/B.8B: each word holds the MSO first, but division takes its LSO first.
An odd test input uses one explicit zero pad octet to complete the final word. -/
def crc32WordOrder : List Nat → List Nat
  | mso :: lso :: rest => lso :: mso :: crc32WordOrder rest
  | [mso] => [0, mso]
  | [] => []

/-- B.22: polynomial remainder, with the coefficient of x^31 in bit 31. -/
def messageCrc32 (data : List Nat) : Nat :=
  crcBits 0x04C11DB7 32 (bitsOfBytes (crc32WordOrder data))

/-- B.3.9 figure B.8C, in PDU order before FEC: b7..b0, b15..b8, b23..b16, b31..b24.
B.3.12 does not mask the message CRC. This is separate from the input word swap in B.8B. -/
def messageCrcOctets (remainder : Nat) : List Nat :=
  (List.range 4).map fun i => remainder >>> (8 * i) &&& 0xFF

theorem message_crc_octet_order : messageCrcOctets 0x12345678 = [0x78, 0x56, 0x34, 0x12] := by
  native_decide

/-- B.25: invert all nine bits of the polynomial remainder. -/
def crc9Bits (bits : List Bool) : Nat := crcBits 0x59 9 bits ^^^ 0x1FF

def blockCrc9 (data : List Nat) (serial : Nat) : Nat :=
  crc9Bits (bitsOfBytes data ++ bitsOfNat 7 serial)

/-- B.21: confirmed block data octets and the corresponding CRC-9 mask. -/
def crc9Rates : List (Nat × Nat) := [(10, 0x0F0), (16, 0x1FF), (22, 0x10F)]

/-- 8.2.2 and 9.2.3/8/16: the last block ends with padding and message CRC. For confirmed
delivery B.3.10 covers this CRC in the per-block CRC-9; B.3.12 masks only the CRC-9. -/
def lastDataBlock (data : List Nat) (width : Nat) (mask : Option Nat) : List Nat :=
  let blocks := (data.length + 4 + width - 1) / width
  let last := (blocks - 1) * width
  let padded := data ++ List.replicate (blocks * width - 4 - data.length) 0
  let tail := padded.drop last ++ messageCrcOctets (messageCrc32 padded)
  match mask with
  | none => tail
  | some mask =>
    let serial := blocks - 1
    let check := blockCrc9 tail serial ^^^ mask
    [2 * serial + (check >>> 8), check &&& 0xFF] ++ tail

/-- B.28 and table B.21: four payload bits followed by the seven masked CRC bits. -/
def rcInfo (command : Nat) : Nat :=
  (command <<< 7) + (crcBits 0x27 7 (bitsOfNat 4 command) ^^^ 0x7A)

def rcInfoDecode (info : Nat) : Int :=
  let command := info >>> 7
  if rcInfo command == info then Int.ofNat command else -1

/-- Undoing the inversion makes the codeword divisible by G9, here checked for every nine-bit message. -/
theorem crc9_codeword_divisible :
    (List.range 512).all (fun m =>
      let bits := bitsOfNat 9 m
      let check := bitsOfNat 9 (crc9Bits bits ^^^ 0x1FF)
      crcBits 0x59 9 (bits ++ check) == 0) = true := by native_decide

end DmrFec
