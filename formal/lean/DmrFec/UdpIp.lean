-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import Std.Tactic.BVDecide

/-! TS 102 361-3 V1.3.1 clauses 5.6 and 7.2, especially tables 7.14 to 7.21.
Fields are typed at their transmitted widths. The only constructible opcode is the defined `00` format.
An explicit port carries the extended header that a zero SPID or DPID requires. -/
namespace DmrFec.UdpIp

abbrev Bv (n : Nat) := BitVec n
abbrev Byte := Bv 8

inductive Opcode where
  | udpIPv4
  deriving DecidableEq

def Opcode.bits : Opcode -> Bv 2
  | .udpIPv4 => 0

inductive Port where
  | explicit (number : Bv 16)
  | indexed (id : Bv 7) (nonzero : id ≠ 0)
  deriving DecidableEq

def Port.id : Port -> Bv 7
  | .explicit _ => 0
  | .indexed id _ => id

def Port.extended : Port -> Bool
  | .explicit _ => true
  | .indexed _ _ => false

private def octets16 (x : Bv 16) : List Byte :=
  [x.extractLsb' 8 8, x.extractLsb' 0 8]

structure Header where
  identification : Bv 16
  said : Bv 4
  daid : Bv 4
  opcode : Opcode
  source : Port
  destination : Port
  deriving DecidableEq

inductive Wire where
  | indexedIndexed (identification : Bv 16) (said daid : Bv 4) (opcode : Opcode)
      (sourceId destinationId : Bv 7) (sourceNonzero : sourceId ≠ 0)
      (destinationNonzero : destinationId ≠ 0)
  | explicitIndexed (identification : Bv 16) (said daid : Bv 4) (opcode : Opcode)
      (sourcePort : Bv 16) (destinationId : Bv 7) (destinationNonzero : destinationId ≠ 0)
  | indexedExplicit (identification : Bv 16) (said daid : Bv 4) (opcode : Opcode)
      (sourceId : Bv 7) (sourceNonzero : sourceId ≠ 0) (destinationPort : Bv 16)
  | explicitExplicit (identification : Bv 16) (said daid : Bv 4) (opcode : Opcode)
      (sourcePort destinationPort : Bv 16)

def Header.encode (h : Header) : Wire :=
  match h.source, h.destination with
  | .indexed sourceId sourceNonzero, .indexed destinationId destinationNonzero =>
      .indexedIndexed h.identification h.said h.daid h.opcode sourceId destinationId
        sourceNonzero destinationNonzero
  | .explicit sourcePort, .indexed destinationId destinationNonzero =>
      .explicitIndexed h.identification h.said h.daid h.opcode sourcePort destinationId destinationNonzero
  | .indexed sourceId sourceNonzero, .explicit destinationPort =>
      .indexedExplicit h.identification h.said h.daid h.opcode sourceId sourceNonzero destinationPort
  | .explicit sourcePort, .explicit destinationPort =>
      .explicitExplicit h.identification h.said h.daid h.opcode sourcePort destinationPort

def Wire.decode : Wire → Header
  | .indexedIndexed identification said daid opcode sourceId destinationId sourceNonzero destinationNonzero =>
      { identification, said, daid, opcode, source := .indexed sourceId sourceNonzero,
        destination := .indexed destinationId destinationNonzero }
  | .explicitIndexed identification said daid opcode sourcePort destinationId destinationNonzero =>
      { identification, said, daid, opcode, source := .explicit sourcePort,
        destination := .indexed destinationId destinationNonzero }
  | .indexedExplicit identification said daid opcode sourceId sourceNonzero destinationPort =>
      { identification, said, daid, opcode, source := .indexed sourceId sourceNonzero,
        destination := .explicit destinationPort }
  | .explicitExplicit identification said daid opcode sourcePort destinationPort =>
      { identification, said, daid, opcode, source := .explicit sourcePort,
        destination := .explicit destinationPort }

def Wire.bytes : Wire → List Byte
  | .indexedIndexed identification said daid opcode sourceId destinationId _ _ =>
      octets16 identification ++ [said ++ daid, (opcode.bits.extractLsb' 1 1) ++ sourceId,
        (opcode.bits.extractLsb' 0 1) ++ destinationId]
  | .explicitIndexed identification said daid opcode sourcePort destinationId _ =>
      octets16 identification ++ [said ++ daid, (opcode.bits.extractLsb' 1 1) ++ (0 : Bv 7),
        (opcode.bits.extractLsb' 0 1) ++ destinationId] ++ octets16 sourcePort
  | .indexedExplicit identification said daid opcode sourceId _ destinationPort =>
      octets16 identification ++ [said ++ daid, (opcode.bits.extractLsb' 1 1) ++ sourceId,
        (opcode.bits.extractLsb' 0 1) ++ (0 : Bv 7)] ++ octets16 destinationPort
  | .explicitExplicit identification said daid opcode sourcePort destinationPort =>
      octets16 identification ++ [said ++ daid, (opcode.bits.extractLsb' 1 1) ++ (0 : Bv 7),
        (opcode.bits.extractLsb' 0 1) ++ (0 : Bv 7)] ++ octets16 sourcePort ++ octets16 destinationPort

theorem decode_encode (h : Header) : h.encode.decode = h := by
  rcases h with ⟨identification, said, daid, opcode, source, destination⟩
  cases source <;> cases destination <;> rfl

theorem identification_range (h : Header) : h.identification.toNat < 2 ^ 16 := h.identification.isLt
theorem said_range (h : Header) : h.said.toNat < 2 ^ 4 := h.said.isLt
theorem daid_range (h : Header) : h.daid.toNat < 2 ^ 4 := h.daid.isLt
theorem opcode_range (h : Header) : h.opcode.bits.toNat < 2 ^ 2 := (h.opcode.bits).isLt
theorem port_id_range (p : Port) : p.id.toNat < 2 ^ 7 := p.id.isLt
theorem port_number_range (number : Bv 16) : number.toNat < 2 ^ 16 := number.isLt

theorem extended_iff_id_zero (p : Port) : p.extended = true ↔ p.id = 0 := by
  cases p with
  | explicit => simp [Port.extended, Port.id]
  | indexed id nonzero => simpa [Port.extended, Port.id] using nonzero

theorem encoded_length (h : Header) :
    h.encode.bytes.length = 5 + (if h.source.extended then 2 else 0) +
      (if h.destination.extended then 2 else 0) := by
  cases h with
  | mk identification said daid opcode source destination =>
    cases source <;> cases destination <;>
      simp [Header.encode, Wire.bytes, Port.extended, octets16]

/-! The full IPv4/UDP form and the fields reconstructed from a compressed header (clauses 5.6 and 7.2). -/
private def octetsNat (n x : Nat) : List Nat :=
  (List.range n).map fun i => x / 2 ^ (8 * (n - 1 - i)) % 256

private def words16 : List Nat → List Nat
  | [] => []
  | [a] => [a * 256]
  | a :: b :: rest => (a * 256 + b) :: words16 rest

private def add16 (sum word : Nat) : Nat :=
  let n := sum + word
  n % 65536 + n / 65536

def internetSum (bytes : List Nat) : Nat :=
  (words16 bytes).foldl add16 0

def internetChecksum (bytes : List Nat) : Nat :=
  65535 - internetSum bytes

private def put16 (bytes : List Nat) (index value : Nat) : List Nat :=
  (bytes.set index (value / 256 % 256)).set (index + 1) (value % 256)

def ipv4Header (source destination identification ttl protocol payloadLength : Nat) : List Nat :=
  let header := [0x45, 0] ++ octetsNat 2 (20 + payloadLength) ++ octetsNat 2 identification ++
    [0, 0, ttl, protocol, 0, 0] ++ octetsNat 4 source ++ octetsNat 4 destination
  put16 header 10 (internetChecksum header)

def udpDatagram (sourceIp destinationIp sourcePort destinationPort : Nat) (payload : List Nat) : List Nat :=
  let length := 8 + payload.length
  let raw := octetsNat 2 sourcePort ++ octetsNat 2 destinationPort ++ octetsNat 2 length ++ [0, 0] ++ payload
  let pseudo := octetsNat 4 sourceIp ++ octetsNat 4 destinationIp ++ [0, 17] ++ octetsNat 2 length
  let check := internetChecksum (pseudo ++ raw)
  put16 raw 6 (if check == 0 then 0xffff else check)

def udpIpv4 (sourceIp destinationIp identification ttl sourcePort destinationPort : Nat)
    (payload : List Nat) : List Nat :=
  let udp := udpDatagram sourceIp destinationIp sourcePort destinationPort payload
  ipv4Header sourceIp destinationIp identification ttl 17 udp.length ++ udp

def ipv4Packet (sourceIp destinationIp identification ttl protocol : Nat) (payload : List Nat) : List Nat :=
  ipv4Header sourceIp destinationIp identification ttl protocol payload.length ++ payload

example : (udpIpv4 0x0c040506 0x0c010203 0 64 50000 161 [0xaa, 0xbb, 0xcc]).length = 31 := by native_decide
example : internetSum ((udpIpv4 0x0c040506 0x0c010203 0 64 50000 161 [0xaa, 0xbb, 0xcc]).take 20) =
    0xffff := by native_decide
example : internetSum (octetsNat 4 0x0c040506 ++ octetsNat 4 0x0c010203 ++ [0, 17, 0, 11] ++
    (udpIpv4 0x0c040506 0x0c010203 0 64 50000 161 [0xaa, 0xbb, 0xcc]).drop 20) = 0xffff := by native_decide

end DmrFec.UdpIp
