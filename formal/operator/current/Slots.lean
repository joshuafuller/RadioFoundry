-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- The configured channel uses TS1, CC2, group 201. A manual choice can
-- match the contact by both ID and call type. Focus means a distinct row.
abbrev Party := Nat × Bool

def recipient (manual : Party) (focus : Bool) (offset : Int) : Party :=
  if focus then (888, false)
  else if offset < 0 then (9995555, true)
  else manual

def slot (contact quick : Option Nat) (focus : Bool) : Nat :=
  quick.getD (if focus then 1 else contact.getD 1)

theorem expired (p : Party) (t : Int) (h : 0 ≤ t) :
    recipient p false t = p := by simp [recipient, Int.not_lt.mpr h]

theorem focusWins (p : Party) (t : Int) :
    recipient p true t = (888, false) := by simp [recipient]

theorem quickWins (c : Option Nat) (f : Bool) (s : Nat) :
    slot c (some s) f = s := by rfl

-- Fault: drop the contact override while retaining the right recipient.
def route (contact : Option Nat) (p : Party) :=
  (recipient p false 0, slot contact none false)

theorem missedByIdOnly (p : Party) :
    (route none p).1 = (route (some 2) p).1 ∧ route none p ≠ route (some 2) p := by
  simp [route, slot, Option.getD]

def main : IO Unit := do
  -- 0 and 1 have matching group and private contacts. 2 has a private
  -- contact with the same numeric ID as the requested group. 3 is default.
  for mode in [:4] do
    let p : Party := if mode == 3 then (201, false) else (3200, mode == 1)
    let c := if mode < 2 then some 2 else none
    for change in [false, true] do
      let q := if change then some (if mode < 2 then 1 else 2) else none
      for f in [false, true] do
        for cc in [2, 5] do
          for t in ([-5, 0, 5] : List Int) do
            let dst := recipient p f t
            IO.println s!"operator {mode} {change.toNat} {f.toNat} {cc} {t} | {dst.1} {dst.2.toNat} {slot c q f} {cc} 4 438500000"
