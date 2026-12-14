-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Ordinary memory change ends a reply (user guide 07). With watch on,
-- consider the narrower question of attributing a call to its input side.
structure Target where
  id : Nat
  unit : Bool
  deriving DecidableEq, BEq, Repr

structure Input where
  ended : Bool
  sameCC : Bool
  changesTarget : Bool
  replyEnabled : Bool

def schedule (m : Nat) : Input :=
  ⟨[3,6,8,10,12].contains m, ![1,5,9,10].contains m, m < 4 || m >= 11, m != 2⟩

def chosen (s : Input) : Target := ⟨if s.changesTarget then 9 else 201, false⟩
def heard (group : Bool) : Target := if group then ⟨201,false⟩ else ⟨9995555,true⟩

-- A stale reply can survive a retune, or be recreated later by an old
-- unfinished call. Both channels have the same slot. No B bursts arrive.
def retained (fault : Bool) (s : Input) : Bool :=
  fault && s.sameCC && s.replyEnabled && (!s.ended || !s.changesTarget)

def send (fault : Bool) (s : Input) (group expired : Bool) : Target :=
  if retained fault s && !expired then heard group else chosen s

theorem owner (s : Input) (group expired : Bool) :
    send false s group expired = chosen s := by simp [send, retained]
theorem afterExpiry (fault group : Bool) (s : Input) :
    send fault s group true = chosen s := by simp [send]
theorem changedTargetAloneDoesNotProtect :
    send true (schedule 11) false false ≠ chosen (schedule 11) := by decide

def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut bad := 0
  for m in [:13] do
    for g in [false,true] do
      let s := schedule m
      let a := send fault s g false
      let b := send fault s g true
      IO.println s!"PAIR {m} {g.toNat} {a.id} {a.unit.toNat} {b.id} {b.unit.toNat}"
      if a != chosen s || b != chosen s then bad := bad + 1
  IO.println s!"retune fault={fault} cases=26 violations={bad}"
  pure (if bad == 0 then 0 else 1)
