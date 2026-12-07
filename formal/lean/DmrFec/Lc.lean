-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Embedded

/-! TS 102 361-2 V2.5.1 §§5.4.3, 7.1.1.1–7.1.1.5, 7.2.1, 7.2.15–7.2.19 and B.1.
TS 102 361-1 V2.7.1 figure 7.1 and §9.3.10 supply the common prefix. -/
namespace DmrFec

private def lcPrefix (opcode : Nat) : List Nat := [opcode, 0] -- PF = R = 0, SFID

def lcOctets (n v : Nat) : List Nat :=
  (List.range n).map fun i => (v / 256 ^ (n - i - 1)) % 256

def lcUInt (xs : List Nat) : Nat := xs.foldl (fun a x => 256 * a + x) 0

def voiceOpcode (group : Bool) : Nat := if group then 0 else 3

/-- TS 102 361-1 figure 7.1 puts PF and R above the six-bit FLCO. TS 102 361-2
tables 7.1 and 7.2 assign the two conventional voice opcodes. -/
def isVoiceLc (firstOctet : Nat) : Bool :=
  let flco := firstOctet % 64
  flco == voiceOpcode true || flco == voiceOpcode false

def voiceOptions (group emergency broadcast ovcm : Bool) (priority : Nat) : Nat :=
  bitsToNat ([emergency, false, false, false, group && broadcast, ovcm] ++ natBits 2 priority)

def voiceLc (group : Bool) (svc dst src : Nat) : List Nat :=
  lcPrefix (voiceOpcode group) ++ [svc] ++ lcOctets 3 dst ++ lcOctets 3 src

def aliasWidth (fmt : Nat) : Nat := if fmt == 0 then 7 else if fmt == 3 then 16 else 8

def aliasCapacity (fmt blocks : Nat) : Nat :=
  ((if fmt == 0 then 49 else 48) + 56 * blocks) / aliasWidth fmt

def aliasMax (fmt : Nat) : Nat := aliasCapacity fmt 3

private def aliasBlocks (fmt len : Nat) : Nat :=
  ((List.range 4).find? (fun n => len <= aliasCapacity fmt n)).getD 3

private def lcBytes (bs : List Bool) : List Nat :=
  (List.range (bs.length / 8)).map fun i => bitsToNat ((bs.drop (8 * i)).take 8)

def aliasLc (fmt : Nat) (units : List Nat) : List (List Nat) :=
  let bits := (if fmt == 0 then [] else [false]) ++ units.flatMap (natBits (aliasWidth fmt))
  let padded := bits ++ List.replicate 217 false
  let header := natBits 2 fmt ++ natBits 5 units.length ++ padded.take 49
  (lcPrefix 4 ++ lcBytes header) ::
    (List.range (aliasBlocks fmt units.length)).map fun i =>
      lcPrefix (5 + i) ++ lcBytes ((padded.drop (49 + 56 * i)).take 56)

/-- For one known alias, its header and each required opcode are evidence of completeness.
The spec does not require a receiver to cache blocks across headers or calls. -/
def aliasRead (pdus : List (List Nat)) : Option (Nat × List Nat) := do
  let header ← pdus.find? (fun p => p.head? == some 4)
  let info := header[2]?.getD 0
  let fmt := info / 64
  let len := info / 2 % 32
  if len > aliasMax fmt then none else
    let blocks ← (List.range (aliasBlocks fmt len)).mapM fun i =>
      pdus.find? (fun p => p.head? == some (5 + i))
    let bs := (bitsOfBytes (header.drop 2)).drop (if fmt == 0 then 7 else 8)
    let bs := bs ++ blocks.flatMap (fun p => bitsOfBytes (p.drop 2))
    let w := aliasWidth fmt
    some (fmt, (List.range len).map fun i => bitsToNat ((bs.drop (w * i)).take w))

-- Degree counts in the harness are in 1e-7 degrees. Field centers are exact rationals.
def gpsSpan : Nat := 3600000000
def gpsLatSpan : Nat := 1800000000

def gpsRound (n : Int) (d : Nat) : Int :=
  let q : Int := (n.natAbs + d / 2) / d
  if n < 0 then -q else q

def gpsCode (w span : Nat) (coord : Int) : Int :=
  let half : Int := (2 : Nat) ^ (w - 1)
  max (-half) (min (half - 1) (gpsRound (coord * (2 : Nat) ^ w) span))

def gpsCoord (w span : Nat) (code : Int) : Int :=
  gpsRound (code * span) (2 ^ w)

def lcSignedBits (w : Nat) (x : Int) : Nat := (x % ((2 : Nat) ^ w : Nat)).toNat

private def lcSigned (w x : Nat) : Int :=
  if x < 2 ^ (w - 1) then x else (x : Int) - ((2 : Nat) ^ w : Nat)

def gpsLc (err : Nat) (lat lon : Int) : List Nat :=
  lcPrefix 8 ++ lcBytes (natBits 4 0 ++ natBits 3 err ++
    natBits 25 (lcSignedBits 25 lon) ++ natBits 24 (lcSignedBits 24 lat))

def gpsRead (pdu : List Nat) : Nat × Int × Int :=
  let bs := bitsOfBytes (pdu.drop 2)
  (bitsToNat ((bs.drop 4).take 3), lcSigned 24 (bitsToNat (bs.drop 32)),
    lcSigned 25 (bitsToNat ((bs.drop 7).take 25)))

example : (List.range 4).map aliasMax = [31, 27, 27, 13] := by native_decide
example : [0, 1, 2, 3].map (fun f => (List.range 4).map (aliasCapacity f)) =
    [[7, 15, 23, 31], [6, 13, 20, 27], [6, 13, 20, 27], [3, 6, 10, 13]] := by native_decide
example : aliasLc 0 [65] = [[4, 0, 3, 4, 0, 0, 0, 0, 0]] := by native_decide
example : (List.range 4).map (fun f => aliasRead (aliasLc f (List.range (aliasMax f))).reverse) =
    (List.range 4).map (fun f => some (f, List.range (aliasMax f))) := by native_decide
example : gpsRead (gpsLc 7 (-8388608) 16777215) = (7, -8388608, 16777215) := by native_decide
example : (List.range 256).filter isVoiceLc = [0, 3, 64, 67, 128, 131, 192, 195] := by native_decide

/-- The same with the Protect Flag (TS 102 361-1 9.1.6 Full LC layout, 9.3.10: PF is the first bit of octet 0) set as given. -/
def voiceLcPf (pf : Nat) (group : Bool) (svc dst src : Nat) : List Nat :=
  match voiceLc group svc dst src with
  | o0 :: rest => (o0 + 128 * pf) :: rest
  | [] => []

end DmrFec
