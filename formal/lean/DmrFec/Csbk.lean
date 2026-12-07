-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.T3Pdu
import Std.Tactic.BVDecide

/-! TS 102 361-1 V2.7.1 clauses 7.2 and 7.4, and the CSBK layouts used by
TS 102 361-2 V2.5.1 clause 7 and TS 102 361-4 V1.12.1 clause 7.
Fields are typed at their transmitted widths, so an out-of-range value cannot be represented. -/
namespace DmrFec.Csbk

abbrev Bv (n : Nat) := BitVec n

structure Common where
  lb : Bv 1
  pf : Bv 1
  op : Bv 6
  fid : Bv 8
  body : Bv 64
  deriving DecidableEq

def Common.encode (x : Common) : Bv 80 := x.lb ++ x.pf ++ x.op ++ x.fid ++ x.body

def Common.decode (x : Bv 80) : Common :=
  { lb := x.extractLsb' 79 1
    pf := x.extractLsb' 78 1
    op := x.extractLsb' 72 6
    fid := x.extractLsb' 64 8
    body := x.extractLsb' 0 64 }

theorem common_roundtrip (x : Common) : Common.decode x.encode = x := by
  cases x
  simp [Common.decode, Common.encode]
  bv_decide

structure RadioCheck where
  fid : Bv 8
  form : Bv 1
  first : Bv 24
  second : Bv 24
  deriving DecidableEq

def RadioCheck.body (x : RadioCheck) : Bv 64 :=
  (0 : Bv 8) ++ x.form ++ (0 : Bv 7) ++ x.first ++ x.second

def RadioCheck.ofBody (fid : Bv 8) (x : Bv 64) : RadioCheck :=
  { fid
    form := x.extractLsb' 55 1
    first := x.extractLsb' 24 24
    second := x.extractLsb' 0 24 }

theorem radio_check_roundtrip (x : RadioCheck) : RadioCheck.ofBody x.fid x.body = x := by
  cases x
  simp [RadioCheck.ofBody, RadioCheck.body]
  bv_decide

structure Addressed where
  dst : Bv 24
  src : Bv 24
  deriving DecidableEq

def Addressed.body (x : Addressed) : Bv 64 := (0 : Bv 16) ++ x.dst ++ x.src

def Addressed.ofBody (x : Bv 64) : Addressed :=
  { dst := x.extractLsb' 24 24, src := x.extractLsb' 0 24 }

theorem addressed_roundtrip (x : Addressed) : Addressed.ofBody x.body = x := by
  cases x
  simp [Addressed.ofBody, Addressed.body]
  bv_decide

structure Emergency where
  group : Bv 1
  dst : Bv 24
  src : Bv 24
  deriving DecidableEq

def Emergency.body (x : Emergency) : Bv 64 :=
  (~~~x.group) ++ (0 : Bv 15) ++ x.dst ++ x.src

def Emergency.ofBody (x : Bv 64) : Emergency :=
  { group := ~~~(x.extractLsb' 63 1)
    dst := x.extractLsb' 24 24
    src := x.extractLsb' 0 24 }

theorem emergency_roundtrip (x : Emergency) : Emergency.ofBody x.body = x := by
  cases x
  simp [Emergency.ofBody, Emergency.body]
  bv_decide

structure Aloha where
  tsccas : Bv 1
  siteSync : Bv 1
  version : Bv 3
  offset : Bv 1
  active : Bv 1
  mask : Bv 5
  service : Bv 2
  wait : Bv 4
  reg : Bv 1
  backoff : Bv 4
  syscode : Bv 16
  ms : Bv 24
  deriving DecidableEq

def Aloha.encode (x : Aloha) : Bv 64 :=
  (0 : Bv 1) ++ x.tsccas ++ x.siteSync ++ x.version ++ x.offset ++ x.active ++ x.mask ++
    x.service ++ x.wait ++ x.reg ++ x.backoff ++ x.syscode ++ x.ms

def Aloha.decode (x : Bv 64) : Aloha :=
  { tsccas := x.extractLsb' 62 1
    siteSync := x.extractLsb' 61 1
    version := x.extractLsb' 58 3
    offset := x.extractLsb' 57 1
    active := x.extractLsb' 56 1
    mask := x.extractLsb' 51 5
    service := x.extractLsb' 49 2
    wait := x.extractLsb' 45 4
    reg := x.extractLsb' 44 1
    backoff := x.extractLsb' 40 4
    syscode := x.extractLsb' 24 16
    ms := x.extractLsb' 0 24 }

theorem aloha_roundtrip (x : Aloha) : Aloha.decode x.encode = x := by
  cases x
  simp [Aloha.decode, Aloha.encode]
  bv_decide

structure Ahoy where
  options : Bv 7
  kindFlag : Bv 1
  als : Bv 1
  group : Bv 1
  blocks : Bv 2
  kind : Bv 4
  dst : Bv 24
  src : Bv 24
  deriving DecidableEq

def Ahoy.encode (x : Ahoy) : Bv 64 :=
  x.options ++ x.kindFlag ++ x.als ++ x.group ++ x.blocks ++ x.kind ++ x.dst ++ x.src

def Ahoy.decode (x : Bv 64) : Ahoy :=
  { options := x.extractLsb' 57 7
    kindFlag := x.extractLsb' 56 1
    als := x.extractLsb' 55 1
    group := x.extractLsb' 54 1
    blocks := x.extractLsb' 52 2
    kind := x.extractLsb' 48 4
    dst := x.extractLsb' 24 24
    src := x.extractLsb' 0 24 }

theorem ahoy_roundtrip (x : Ahoy) : Ahoy.decode x.encode = x := by
  cases x
  simp [Ahoy.decode, Ahoy.encode]
  bv_decide

structure Ack where
  info : Bv 7
  reason : Bv 8
  dst : Bv 24
  src : Bv 24
  deriving DecidableEq

def Ack.encode (x : Ack) : Bv 64 :=
  x.info ++ x.reason ++ (0 : Bv 1) ++ x.dst ++ x.src

def Ack.decode (x : Bv 64) : Ack :=
  { info := x.extractLsb' 57 7
    reason := x.extractLsb' 49 8
    dst := x.extractLsb' 24 24
    src := x.extractLsb' 0 24 }

theorem ack_roundtrip (x : Ack) : Ack.decode x.encode = x := by
  cases x
  simp [Ack.decode, Ack.encode]
  bv_decide

structure Cdef where
  lb : Bv 1
  op : Bv 6
  cc : Bv 4
  kind : Bv 4
  chan : Bv 12
  txMhz : Bv 10
  txStep : Bv 13
  rxMhz : Bv 10
  rxStep : Bv 13
  deriving DecidableEq

def Cdef.encode (x : Cdef) : Bv 80 :=
  x.lb ++ (0 : Bv 1) ++ x.op ++ (0 : Bv 4) ++ x.cc ++ x.kind ++ (0 : Bv 2) ++
    x.chan ++ x.txMhz ++ x.txStep ++ x.rxMhz ++ x.rxStep

def Cdef.decode (x : Bv 80) : Cdef :=
  { lb := x.extractLsb' 79 1
    op := x.extractLsb' 72 6
    cc := x.extractLsb' 64 4
    kind := x.extractLsb' 60 4
    chan := x.extractLsb' 46 12
    txMhz := x.extractLsb' 36 10
    txStep := x.extractLsb' 23 13
    rxMhz := x.extractLsb' 13 10
    rxStep := x.extractLsb' 0 13 }

theorem cdef_roundtrip (x : Cdef) : Cdef.decode x.encode = x := by
  cases x
  simp [Cdef.decode, Cdef.encode]
  bv_decide

/-- This one theorem supplies every field-range obligation above: the width is part of the field's type. -/
theorem field_range {n : Nat} (x : Bv n) : x.toNat < 2 ^ n := x.isLt

private def common (op fid : Nat) (body : Bv 64) : Bv 80 :=
  Common.encode (Common.mk (BitVec.ofNat 1 1) (BitVec.ofNat 1 0) (BitVec.ofNat 6 op)
    (BitVec.ofNat 8 fid) body)

def radioRequest (etsi : Bool) (dst src : Nat) : Bv 80 :=
  let first := if etsi then dst else src
  let second := if etsi then src else dst
  common 0x24 (if etsi then 0 else 0x10)
    (RadioCheck.body (RadioCheck.mk (BitVec.ofNat 8 (if etsi then 0 else 0x10))
      (BitVec.ofNat 1 (if etsi then 1 else 0)) (BitVec.ofNat 24 first) (BitVec.ofNat 24 second)))

def radioAnswer (etsi : Bool) (dst src : Nat) : Bv 80 :=
  let request := RadioCheck.ofBody (BitVec.ofNat 8 (if etsi then 0 else 0x10))
    ((radioRequest etsi dst src).extractLsb' 0 64)
  common 0x24 request.fid.toNat (RadioCheck.body { request with form := ~~~request.form })

def callAlert (ack : Bool) (dst src : Nat) : Bv 80 :=
  common (if ack then 0x20 else 0x1f) 0
    (Addressed.body (Addressed.mk (BitVec.ofNat 24 dst) (BitVec.ofNat 24 src)))

def emergency (group : Bool) (fid dst src : Nat) : Bv 80 :=
  common 0x27 fid (Emergency.body (Emergency.mk (BitVec.ofNat 1 (if group then 1 else 0))
    (BitVec.ofNat 24 dst) (BitVec.ofNat 24 src)))

def bsActivation (src : Nat) : Bv 80 :=
  common 0x38 0 ((0 : Bv 40) ++ (BitVec.ofNat 24 src))

def wire (pdu : Bv 80) : List Nat :=
  T3Pdu.appendCrc T3Pdu.csbkMask (T3Pdu.octets 10 pdu.toNat)

end DmrFec.Csbk
