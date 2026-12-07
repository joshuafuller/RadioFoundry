-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.T3Pdu
import DmrFec.Crc

/-!
TS 102 361-1 V2.7.1 clauses 8.2.1, 9.2.1, 9.2.4, 9.2.6 and 9.2.9--9.2.13.
The UDT constructor reuses the clause 9.2.13 model in `T3Pdu`.
-/
namespace DmrFec.DataPdu

open DmrFec.T3Pdu

inductive Header where
  | udt (op group a emergency opt format dst src pad blocks sf : Nat)
  | response (sap dst src blocks cls kind status : Nat)
  | unconfirmed (group a pad sap dst src full blocks fsn : Nat)
  | confirmed (group a pad sap dst src full blocks resync ns fsn : Nat)
  | short (dpf group a blocks sap dst src format sarq full padBits : Nat)
  | proprietary (sap mfid data : Nat)
  deriving BEq, DecidableEq, Repr

def dpf : Header → Nat
  | .udt .. => 0
  | .response .. => 1
  | .unconfirmed .. => 2
  | .confirmed .. => 3
  | .short dpf .. => dpf
  | .proprietary .. => 15

def encode : Header → List Nat
  | .udt op group a emergency opt format dst src pad blocks sf =>
      udtHeader op group a emergency opt format dst src pad blocks sf
  | .response sap dst src blocks cls kind status =>
      appendCrc dataMask (octets 10 (pack [1, 1, 2, 4, 4, 4, 24, 24, 1, 7, 2, 3, 3]
        [0, 0, 0, 1, sap, 0, dst, src, 0, blocks, cls, kind, status]))
  | .unconfirmed group a pad sap dst src full blocks fsn =>
      appendCrc dataMask (octets 10 (pack [1, 1, 1, 1, 4, 4, 4, 24, 24, 1, 7, 4, 4]
        [group, a, 0, pad / 16, 2, sap, pad % 16, dst, src, full, blocks, 0, fsn]))
  | .confirmed group a pad sap dst src full blocks resync ns fsn =>
      appendCrc dataMask (octets 10 (pack [1, 1, 1, 1, 4, 4, 4, 24, 24, 1, 7, 1, 3, 4]
        [group, a, 0, pad / 16, 3, sap, pad % 16, dst, src, full, blocks, resync, ns, fsn]))
  | .short dpf group a blocks sap dst src format sarq full padBits =>
      appendCrc dataMask (octets 10 (pack [1, 1, 2, 4, 4, 4, 24, 24, 6, 1, 1, 8]
        [group, a, blocks / 16, dpf, sap, blocks % 16, dst, src, format, sarq, full, padBits]))
  | .proprietary sap mfid data =>
      appendCrc dataMask (octets 10 (pack [4, 4, 8, 64] [sap, 15, mfid, data]))

def decode (wire : List Nat) : Option Header :=
  if wire.length != 12 || !crcOk dataMask wire then none else
  let word := uint (wire.take 10)
  match wire[0]! % 16 with
  | 0 =>
      let f := readUdtHeader wire
      some (.udt f[0]! f[1]! f[2]! f[3]! f[4]! f[5]! f[6]! f[7]! f[8]! f[9]! f[10]!)
  | 1 =>
      let f := unpack [1, 1, 2, 4, 4, 4, 24, 24, 1, 7, 2, 3, 3] word
      some (.response f[4]! f[6]! f[7]! f[9]! f[10]! f[11]! f[12]!)
  | 2 =>
      let f := unpack [1, 1, 1, 1, 4, 4, 4, 24, 24, 1, 7, 4, 4] word
      some (.unconfirmed f[0]! f[1]! (16 * f[3]! + f[6]!) f[5]! f[7]! f[8]! f[9]! f[10]! f[12]!)
  | 3 =>
      let f := unpack [1, 1, 1, 1, 4, 4, 4, 24, 24, 1, 7, 1, 3, 4] word
      some (.confirmed f[0]! f[1]! (16 * f[3]! + f[6]!) f[5]! f[7]! f[8]! f[9]! f[10]!
        f[11]! f[12]! f[13]!)
  | 13 | 14 =>
      let f := unpack [1, 1, 2, 4, 4, 4, 24, 24, 6, 1, 1, 8] word
      some (.short f[3]! f[0]! f[1]! (16 * f[2]! + f[5]!) f[4]! f[6]! f[7]! f[8]! f[9]! f[10]! f[11]!)
  | 15 =>
      let f := unpack [4, 4, 8, 64] word
      some (.proprietary f[0]! f[2]! f[3]!)
  | _ => none

def responseKinds : List (Nat × Nat) :=
  [(0, 1), (1, 0), (1, 1), (1, 2), (1, 3), (1, 4), (1, 5), (1, 6), (2, 0)]

def samples : List Header :=
  ((List.range 16).flatMap fun sap =>
    [.unconfirmed 1 0 31 sap 0xffffff 0 1 127 0,
     .confirmed 0 1 31 sap 0 0xffffff 0 127 1 7 15,
     .short 13 1 1 63 sap 0xffffff 0 63 1 1 255,
     .short 14 0 0 0 sap 0 0xffffff 0 0 0 0,
     .proprietary sap 255 0xffffffffffffffff] ++
    (responseKinds.flatMap fun (cls, kind) =>
      (List.range 8).map fun status => .response sap 0xffffff 0 127 cls kind status))
  ++ [.udt 26 1 0 1 1 15 0xffffff 0 31 4 1]

def roundTrips : Bool := samples.all fun h => decode (encode h) == some h

example : roundTrips := by native_decide

def responseTableComplete : Bool :=
  responseKinds == [(0, 1), (1, 0), (1, 1), (1, 2), (1, 3), (1, 4), (1, 5), (1, 6), (2, 0)]

example : responseTableComplete := by native_decide

/-! Packet sizing from clauses 8.2.2 and 9.3.21--9.3.22. `rate` is the Data Type. -/
def blockOctets (rate : Nat) : Nat :=
  if rate == 7 then 12 else if rate == 8 then 18 else if rate == 10 then 24 else 0

def confirmedDataOctets (rate : Nat) : Nat :=
  let n := blockOctets rate
  if n == 0 then 0 else n - 2

def blocksFor (length perBlock : Nat) : Nat :=
  if perBlock == 0 then 0 else (length + 4 + perBlock - 1) / perBlock

structure PacketLayout where
  blocks : Nat
  padOctets : Nat
  blocksToFollow : Nat
  deriving BEq, Repr

def unconfirmedLayout (length rate additionalHeaders : Nat) : Option PacketLayout :=
  let perBlock := blockOctets rate
  if length == 0 || perBlock == 0 then none else
  let blocks := blocksFor length perBlock
  let pad := blocks * perBlock - 4 - length
  if pad > 31 || blocks + additionalHeaders > 127 || blocks * perBlock > 612 then none
  else some { blocks, padOctets := pad, blocksToFollow := blocks + additionalHeaders }

def layoutEquations : Bool :=
  [7, 8, 10].all fun rate =>
    (List.range (if rate == 10 then 596 else 608)).all fun i =>
      [0, 1].all fun additional =>
        match unconfirmedLayout (i + 1) rate additional with
        | none => false
        | some l =>
            l.blocks * blockOctets rate = i + 1 + l.padOctets + 4 &&
            l.blocksToFollow = l.blocks + additional && l.padOctets <= 31

example : layoutEquations := by native_decide

def uniformDataType : List Nat → Bool
  | [] | [_] => true
  | x :: y :: rest => x == y && uniformDataType (y :: rest)

example : uniformDataType [7, 7, 7] := by native_decide
example : !uniformDataType [7, 8] := by native_decide

/-! The data-service API boundary: addressing and complete rate-1/2 short-data framing. -/
def serviceForUs (ownId talkGroup src dst : Nat) (group member : Bool) : Bool :=
  src != ownId && if group then talkGroup != 0 && dst == talkGroup || member else dst == ownId

def addressedForUs (ownId talkGroup src dst : Nat) (group member : Bool) : Bool :=
  src != ownId && if group then dst == 0xffffff || talkGroup != 0 && dst == talkGroup || member else dst == ownId

example : !serviceForUs 1 9 2 0xffffff true false := by native_decide
example : addressedForUs 1 9 2 0xffffff true false := by native_decide

def framedBurst (dataType : Nat) (payload : List Nat) : List Nat :=
  [dataType, payload.length] ++ payload

def unconfirmedPayload (data : List Nat) (width : Nat) : List Nat :=
  let blocks := (data.length + 4 + width - 1) / width
  let padded := data ++ List.replicate (blocks * width - 4 - data.length) 0
  padded ++ messageCrcOctets (messageCrc32 padded)

def serviceShortCurrent (group : Bool) (dst src : Nat) (data : List Nat) : List Nat :=
  let pad := 12 - 4 - data.length
  let header := Header.unconfirmed (if group then 1 else 0) 0 pad 10 dst src 1 1 0
  [1, 2] ++ framedBurst 6 (encode header) ++ framedBurst 7 (unconfirmedPayload data 12)

def serviceShortRaw (group : Bool) (dst src : Nat) (data : List Nat) : List Nat :=
  let padBits := 8 * (12 - 4 - data.length)
  let header := Header.short 14 (if group then 1 else 0) 0 1 10 dst src 0 0 1 padBits
  [1, 2] ++ framedBurst 6 (encode header) ++ framedBurst 7 (unconfirmedPayload data 12)

example : serviceShortCurrent false 0x010203 0x040506 [0xaa, 0xbb, 0xcc] !=
    serviceShortRaw false 0x010203 0x040506 [0xaa, 0xbb, 0xcc] := by native_decide

def serviceUdpBursts (preambles payloadOctets : Nat) : Nat :=
  preambles + 1 + blocksFor (20 + 8 + payloadOctets) 12

example : serviceUdpBursts 2 1 = 6 := by native_decide

private def chainFollowers : List Nat → Nat → Nat
  | _, 0 => 0
  | [], _ => 0
  | delivery :: rest, left =>
      if delivery == 1 then 0 else 1 + chainFollowers rest (left - 1)

/-- Explicit delivery policy: 1 is confirmed and 2 is unconfirmed. Confirmed packets use stop-and-wait. -/
def serviceIpChainTaken (enabled : Bool) : List Nat → Nat
  | [] => 0
  | delivery :: rest =>
      if delivery == 1 || !enabled then 1 else 1 + chainFollowers rest 7

example : serviceIpChainTaken true [2, 2, 2] = 3 := by native_decide
example : serviceIpChainTaken true [1, 2, 2] = 1 := by native_decide
example : serviceIpChainTaken true [2, 1, 2] = 1 := by native_decide
example : serviceIpChainTaken false [2, 2, 2] = 1 := by native_decide

/-- Fields exposed by `dmrDataRxBurst`, followed by the two LLIDs. The first octet is its result:
zero while blocks remain, one for a header-only packet. -/
def observation : Header → List Nat
  | .udt _ group a _ _ format dst src pad blocks _ =>
      [0, 0, 0, group, a, blocks, 0, 0, format, 4 * pad, 0, 0] ++ octets 3 dst ++ octets 3 src
  | .response sap dst src blocks cls kind status =>
      [if blocks == 0 then 1 else 0, 1, sap, 0, 0, blocks, 0, 0, 0, 0,
       64 * cls + 8 * kind + status, 0] ++ octets 3 dst ++ octets 3 src
  | .unconfirmed group a pad sap dst src full blocks _ =>
      [if blocks == 0 then 1 else 0, 2, sap, group, a, blocks, pad, 0, 0, 0, 0, full] ++
        octets 3 dst ++ octets 3 src
  | .confirmed group a pad sap dst src full blocks _ ns _ =>
      [if blocks == 0 then 1 else 0, 3, sap, group, a, blocks, pad, ns, 0, 0, 0, full] ++
        octets 3 dst ++ octets 3 src
  | .short dpf group a blocks sap dst src format _ _ padBits =>
      [if blocks == 0 then 1 else 0, dpf, sap, group, a, blocks, padBits / 8, 0,
       if dpf == 13 then format else 0, padBits, 0, 0] ++ octets 3 dst ++ octets 3 src
  | .proprietary sap mfid data =>
      let present := if mfid == 0x10 && sap != 1 then 1 else 0
      [0, present, if present == 1 && data / 2^56 % 16 == 1 then 1 else 0, sap,
       if present == 1 then data / 2^60 % 8 else 0,
       if present == 1 then data / 2^48 % 256 else 0] ++
        octets 4 (if present == 1 then data % 2^32 else 0)

end DmrFec.DataPdu
