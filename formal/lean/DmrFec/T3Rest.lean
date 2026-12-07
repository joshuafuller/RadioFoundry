-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
/-!
Tier III channel-plan and system helpers from ETSI TS 102 361-4 Annex C.1.1,
tables 6.2, 6.3 and 6.5, and clauses 6.2.1.1.1, 6.3.2.2 and 6.4.8.
-/
namespace DmrFec.T3Rest

def sepHz (code : Nat) : Nat :=
  [5000, 6250, 10000, 12500, 15000, 20000, 25000, 30000].getD code 0

def fixedLookup (base first sep : Nat) (txLow : Bool) (split lcn : Nat) : List Nat :=
  if base == 0 || sepHz sep == 0 || lcn < first || lcn == 0 || lcn > 4094 then [0, 0, 0, 0, 0]
  else
    let tx := base + (lcn - first) * sepHz sep
    if !txLow && split > tx then [0, 0, 0, 0, 0]
    else [1, lcn, 255, if txLow then tx + split else tx - split, tx]

def netBits (model : Nat) : Nat := [9, 7, 4, 2].getD (model % 4) 9
def siteBits (model : Nat) : Nat := 12 - netBits model

def sysSplit (code : Nat) : List Nat :=
  let model := code / 2^14
  let sb := siteBits model
  let ns := code / 4 % 2^12
  [model, ns / 2^sb, ns % 2^sb, code % 4]

def sysJoin (model net site par : Nat) : Nat :=
  let sb := siteBits model
  (model % 4) * 2^14 + ((net * 2^sb + site % 2^sb) % 2^12) * 4 + par % 4

def sysArea (code dmrla : Nat) : Nat :=
  let s := sysSplit code
  let sb := siteBits s[0]!
  s[2]! / 2^(sb - min dmrla sb)

def responseCheck (code : Nat) : Nat := code / 4 % 64

def authorize (code model net category site1 site2 nsites : Nat) : Nat :=
  let s := sysSplit code
  if s[0]! != model then 1
  else if s[1]! != net then 2
  else if nsites != 0 && s[2]! != site1 && (nsites < 2 || s[2]! != site2) then 3
  else if s[3]! &&& category == 0 then 4
  else 0

def maskMatch (mask pdu own : Nat) : Bool :=
  let width := min mask 24
  width == 0 || (pdu ^^^ own) % 2^width == 0

def nwaitFrames (n : Nat) : Nat := if n % 16 == 14 then 15 else if n % 16 == 15 then 24 else n % 16
def backoffFrames (n : Nat) : Nat :=
  [1, 1, 2, 3, 4, 5, 8, 11, 15, 20, 26, 33, 41, 50, 70, 100].getD (n % 16) 1

private def swap (xs : List Nat) (i j : Nat) : List Nat :=
  (xs.set i (xs.getD j 0)).set j (xs.getD i 0)

def authResponse (key : List Nat) (challenge psn : Nat) : Nat := Id.run do
  let k := [challenge / 2^16 % 256, challenge / 256 % 256, challenge % 256] ++ key.take 16
  let mut st := List.range 256
  let mut j := 0
  for i in List.range 256 do
    j := (j + st.getD i 0 + k.getD (i % 19) 0) % 256
    st := swap st i j
  let mut i := 0
  j := 0
  let mut r := 0
  for n in List.range 259 do
    i := (i + 1) % 256
    j := (j + st.getD i 0) % 256
    st := swap st i j
    if n >= 256 then
      r := r * 256 + st.getD ((st.getD i 0 + st.getD j 0) % 256) 0
  return (r ^^^ psn) % 2^24

theorem syscode_roundtrip :
    (List.range 65536).all (fun code =>
      let s := sysSplit code
      sysJoin s[0]! s[1]! s[2]! s[3]! == code) = true := by native_decide

theorem wait_tables_total :
    (List.range 256).all (fun n => nwaitFrames n <= 24 && backoffFrames n > 0) = true := by native_decide

end DmrFec.T3Rest
