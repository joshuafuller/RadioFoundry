-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- The row's key is its ID and group bit. The user's draft never identifies
-- the recipient by display name. Zero denotes no voice or text request.
structure Who where
  id : Nat
  group : Bool
  deriving BEq, DecidableEq

def noneSent : Who := ⟨0,false⟩
def twin : Who := ⟨3001,true⟩
def sender : Who := ⟨9991234,false⟩
def channel : Who := ⟨201,true⟩
def identity (i : Nat) : Who :=
  [twin, ⟨9994002,false⟩, ⟨9994003,false⟩, ⟨3001,false⟩][i]?.getD noneSent

def contact (byName : Bool) (i op : Nat) :=
  if op == 2 then noneSent
  else if byName && i != 2 then twin else identity i

def inbox (stale : Bool) (added op : Nat) :=
  if op == 7 || op == 8 then noneSent
  else if added < 4 then sender
  else if op == 6 then noneSent
  else if stale && op == 5 then sender else channel

theorem cancel (byName : Bool) (i : Nat) : contact byName i 2 = noneSent := rfl
theorem typed : contact false 0 1 ≠ contact false 3 1 := by decide
theorem evictedFocus (n : Nat) : inbox false n 5 = inbox false n 9 := by
  simp [inbox]
theorem retained (n : Nat) (h : n < 4) : inbox false n 6 = sender := by
  simp [inbox, h]

def recipient (fault : String) (i op : Nat) : Who :=
  if op < 5 then contact (fault == "name") i op else inbox (fault == "cache") i op

def main (args : List String) : IO UInt32 := do
  let fault := args.headD "control"
  let mut bad := 0
  let mut count := 0
  for op in [:10] do
    let inputs := if op < 5 then [0,1,2,3] else if op == 8 then [0]
                  else if op == 9 then [3,4] else [0,1,3,4]
    for i in inputs do
      let dest := recipient fault i op
      if dest != recipient "control" i op then bad := bad + 1
      IO.println s!"CASE {i} {op} {dest.id} {dest.group.toNat}"
      count := count + 1
  IO.println s!"messages {fault} checks={count} violations={bad}"
  pure (if bad == 0 then 0 else 1)
