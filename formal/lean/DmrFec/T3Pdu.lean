-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import DmrFec.Spec

/-! TS 102 361-4 V1.12.1 clause 7 and Annexes B/C, with the CRC from
TS 102 361-1 V2.7.1 B.3.8/B.3.12. Fields are listed in transmission order. -/
namespace DmrFec.T3Pdu

def octets (n x : Nat) : List Nat :=
  (List.range n).map fun i => (x >>> (8 * (n - 1 - i))) % 256

def uint (xs : List Nat) : Nat := xs.foldl (fun acc x => 256 * acc + x) 0

def pack (ws xs : List Nat) : Nat :=
  (ws.zip xs).foldl (fun acc (w, x) => (acc <<< w) + x % 2^w) 0

def unpack (ws : List Nat) (word : Nat) : List Nat :=
  (ws.foldr (fun w (shift, xs) => (shift + w, ((word >>> shift) % 2^w) :: xs))
    (0, [])).2

def csbkMask : Nat := 0xA5A5
def mbcMask : Nat := 0xAAAA
def dataMask : Nat := 0xCCCC

def appendCrc (mask : Nat) (data : List Nat) : List Nat :=
  data ++ octets 2 (crcCcitt (bitsOfBytes data) ^^^ mask)

def crcOk (mask : Nat) (wire : List Nat) : Bool :=
  appendCrc mask (wire.take (wire.length - 2)) == wire

-- Zero-filled reserved elements are part of the layout but not part of the API arguments.
inductive Field where
  | bits (width : Nat)
  | zero (width : Nat)
  deriving BEq, DecidableEq

def fields (ws : List Nat) : List Field := ws.map Field.bits

def layoutWidth (fs : List Field) : List Nat :=
  fs.map fun | .bits w | .zero w => w

def contents (fs : List Field) (xs : List Nat) : List Nat :=
  match fs with
  | [] => []
  | .zero _ :: rest => 0 :: contents rest xs
  | .bits _ :: rest => xs.headD 0 :: contents rest (xs.drop 1)

def extract (fs : List Field) (word : Nat) : List Nat :=
  ((fs.zip (unpack (layoutWidth fs) word)).filterMap fun
    | (.bits _, x) => some x
    | (.zero _, _) => none)

def body (fs : List Field) (xs : List Nat) : Nat :=
  pack (layoutWidth fs) (contents fs xs)

def aloha : List Field :=
  .zero 1 :: fields [1, 1, 3, 1, 1, 5, 2, 4, 1, 4, 16, 24] -- 7.19
def ahoy : List Field := fields [7, 1, 1, 1, 2, 4, 24, 24] -- 7.22
def ack : List Field := fields [7, 8] ++ [.zero 1] ++ fields [24, 24] -- 7.23/27
def request : List Field := fields [7, 1, 4, 4, 24, 24] -- 7.25
def broadcast : List Field := fields [5, 14, 1, 4, 16, 24] -- 7.20
def grant (op : Nat) : List Field := -- 7.9–7.15, 7.29
  fields [12, 1] ++ [if [48, 53, 54].contains op then .zero 1 else .bits 1] ++
    fields [1, 1, 24, 24]

def csbkLayout (op : Nat) : List Field :=
  match op with
  | 25 => aloha
  | 28 => ahoy
  | 31 => request
  | 32 | 33 | 34 | 35 => ack
  | 40 => broadcast
  | _ => grant op

def csbk (op lb : Nat) (xs : List Nat) : List Nat :=
  let header := pack [1, 1, 6, 8] [lb, 0, op, 0]
  appendCrc (if lb == 1 then csbkMask else mbcMask)
    (octets 2 header ++ octets 8 (body (csbkLayout op) xs))

def readCsbk (wire : List Nat) : List Nat :=
  let h := unpack [1, 1, 6, 8] (uint (wire.take 2))
  let op := h[2]!
  [op, h[0]!, h[1]!, h[3]!] ++ extract (csbkLayout op) (uint ((wire.drop 2).take 8))

-- Clause 6.4.4.1, table 6.9; de-registration also constrains the options in 6.4.6.
def registration (reg ip ps targetKind uab target ms : Nat) : List Nat :=
  [pack [1, 3, 1] [ip, ps, reg], 0, pack [2, 2] [targetKind, uab], 14, target, ms]

-- Clause 6.6.6, table 6.57; status is split 5+2 across the two octets.
def statusRequest (group supp status proxy uab target ms : Nat) : List Nat :=
  [pack [1, 1, 5] [group, supp, status / 4], proxy, pack [2, 2] [uab, status % 4], 7, target, ms]

def msAccepted : Nat := 0x44
def regAccepted : Nat := 0x62
def regDenied : Nat := 0x2B

def siteInfo (hibernating noSubscription : Nat) : Nat :=
  pack [1, 1, 14, 1, 7] [0, hibernating, 0, noSubscription, 0] -- 7.80, 7.101/102

def hertz (mhz steps : Nat) : Nat := mhz * 1000000 + steps * 125 -- C.1.1.4

-- Tables 7.16, 7.18, 7.21, 7.103. BC_AP reserves all of octet 1.
def cdefLayout (op : Nat) : List Field :=
  (if op == 40 then [.zero 8] else [.zero 4, .bits 4]) ++
    [.zero 4, .zero 2] ++ fields [12, 10, 13, 10, 13]

-- `cdef` includes the C `hz_split` inverse of `hertz` when emitting each frequency.
def cdef (op cc chan txMHz txStep rxMHz rxStep : Nat) : List Nat :=
  let parms := [chan, txMHz, txStep, rxMHz, rxStep]
  appendCrc 0 ((128 + op) :: octets 9 (body (cdefLayout op) (if op == 40 then parms else cc :: parms)))

def readCdef (op : Nat) (wire : List Nat) : List Nat :=
  let parms := extract (cdefLayout op) (uint ((wire.drop 1).take 9))
  let xs := if op == 40 then 0 :: parms else parms
  [op, xs[0]!, (wire[2]! >>> 4), xs[1]!, hertz xs[2]! xs[3]!, hertz xs[4]! xs[5]!]

-- Part 4 5.1.1 and 6.3.2.2.1.1: Short LC omits the two PAR bits.
def siteWidth (model : Nat) : Nat := [3, 5, 8, 10][model]!

def netSite (model net site : Nat) : Nat :=
  pack [12 - siteWidth model, siteWidth model] [net, site]

def sysParms (control model netSite flag csc : Nat) : Nat :=
  pack [4, 2, 12, 1, 9] [if control == 1 then 2 else 3, model, netSite, flag, csc]

def readSysParms (wire : Nat) : List Nat :=
  let xs := unpack [4, 2, 12, 1, 9] wire
  (if xs.headD 0 == 2 then 1 else 0) :: xs.drop 1

-- Tables 7.24, 7.28 and B.1. The input count is one-based in both UDT APIs.
def udtHeader (op group a emergency opt format dst src pad blocks sf : Nat) : List Nat :=
  appendCrc dataMask (octets 10 (pack [1, 1, 1, 1, 4, 4, 4, 24, 24, 5, 1, 2, 1, 1, 6]
    [group, a, if op == 27 then 0 else emergency, opt, 0, 0, format, dst, src, pad, 0, blocks - 1, sf, 0, op]))

def readUdtHeader (wire : List Nat) : List Nat :=
  let f := unpack [1, 1, 1, 1, 4, 4, 4, 24, 24, 5, 1, 2, 1, 1, 6] (uint (wire.take 10))
  [f[14]!, f[0]!, f[1]!, f[2]!, f[3]!, f[6]!, f[7]!, f[8]!, f[9]!, f[11]! + 1, f[12]!]

-- Part 1 8.2.2.5 and B.3.12: CRC over data and padding across all blocks, not masked.
def udtBlocks (data : List Nat) (fill : Nat) : Nat × Nat × List Nat :=
  let n := (data.length + 2 + 11) / 12
  let pad := 12 * n - 2 - data.length
  (n, 2 * pad, appendCrc 0 (data ++ List.replicate pad fill))

example : csbk 32 1 [0, regAccepted, 0x010203, 0xFFFECA] ==
    [0xa0, 0, 0, 0xc4, 1, 2, 3, 0xff, 0xfe, 0xca, 0x2d, 0xe4] := by native_decide
example : hertz 450 1 = 450000125 := by native_decide
example : sysParms 1 3 (netSite 3 2 1) 1 511 = 0x2e007ff := by native_decide
example : readCdef 48 (cdef 48 5 0x123 450 1 451 2) = [48, 5, 0, 0x123, 450000125, 451000250]
    := by native_decide
example : crcOk 0 ((udtBlocks (List.range 46) 0).2.2) := by native_decide

end DmrFec.T3Pdu
