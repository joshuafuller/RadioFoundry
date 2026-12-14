-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Theorems about the operator rules. The host runner consumes evaluations of these definitions.
namespace Operator

def limit (radio channel : Nat) := if channel = 0 then radio else channel
theorem inherit (r : Nat) : limit r 0 = r := by simp [limit]
theorem overrideStays (a b c : Nat) (h : c ≠ 0) : limit a c = limit b c := by simp [limit, h]

def keep (old typed : Nat) (ok : Bool) :=
  if ok ∧ 10 ≤ typed ∧ typed ≤ 100 ∧ typed % 10 = 0 then typed else old
theorem canceled (old draft : Nat) : keep old draft false = old := by simp [keep]
theorem badStep (old draft : Nat) (h : draft % 10 ≠ 0) : keep old draft true = old := by simp [keep, h]
theorem idempotent (old n : Nat) (ok : Bool) :
    keep (keep old n ok) n ok = keep old n ok := by
  unfold keep
  split <;> rfl

-- The release sample itself is not a held tick (core/input/input_engine.c).
def gestures (elapsed threshold : Nat) : Nat × Nat :=
  if elapsed < threshold then (1,0) else (0,1)
theorem oneAction (n t : Nat) : (gestures n t).1 + (gestures n t).2 = 1 := by
  unfold gestures
  split <;> rfl

abbrev Channels := Nat → Nat
def put (s : Channels) (selected val : Nat) : Channels :=
  fun k => if k = selected then val else s k
theorem saved (s : Channels) (ch val : Nat) : put s ch val ch = val := by simp [put]
theorem isolated (s : Channels) (ch other val : Nat) (h : other ≠ ch) :
    put s ch val other = s other := by simp [put, h]
theorem wrongOwner (s : Channels) (ch tuned val : Nat)
    (h : ch ≠ tuned) (diff : s ch ≠ val) : put s tuned val ch ≠ val := by
  simpa [put,h] using diff
end Operator

open Operator
def emitRules : IO Unit := do
  for ch in [0,45] do
    for r in [0,30,60,180] do
      IO.println s!"limit{r}_{ch}={limit r ch}"
  for v in [0,10,50,55,100,110] do
    IO.println s!"confirm{v}={keep 100 v true}"
  IO.println s!"cancel={keep 100 50 false}"
  for duration in [600,610,800] do
    let (p,h) := gestures (duration-10) 600
    IO.println s!"press{duration}={p}"
    IO.println s!"hold{duration}={h}"
  for v in [9,0] do
    let updated := put (fun _ => if v = 9 then 201 else 2) 4 v
    IO.println s!"other{v}={updated 1}"
    IO.println s!"selected{v}={updated 4}"
