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

/-- B.25: invert all nine bits of the polynomial remainder. -/
def crc9Bits (bits : List Bool) : Nat := crcBits 0x59 9 bits ^^^ 0x1FF

def blockCrc9 (data : List Nat) (serial : Nat) : Nat :=
  crc9Bits (bitsOfBytes data ++ bitsOfNat 7 serial)

/-- B.21: confirmed block data octets and the corresponding CRC-9 mask. -/
def crc9Rates : List (Nat × Nat) := [(10, 0x0F0), (16, 0x1FF), (22, 0x10F)]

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
