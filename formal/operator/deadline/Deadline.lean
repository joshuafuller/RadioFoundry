-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- docs/spec/dmr-voice.md 51–68. The target is a pair of ID and private bit.
abbrev Target := Nat × Nat

def party (group : Nat) : Target := if group = 1 then (9,0) else (9995555,1)
def background (origin group : Nat) : Target :=
  match origin with
  | 0 => (201,0)
  | 5 => (9991234,1)
  | 6 => (888,0)
  | _ => party (1-group)

-- The receive and one-shot windows have a strict upper bound. Choosing the
-- caller explicitly promotes it to a temporary target, which outlives the timer.
def remains (action : Nat) (offset : Int) := decide (action = 0 ∧ offset < 0)
def persist (base caller : Target) (action : Nat) :=
  if action = 0 ∨ action = 3 then base else caller
def pick (base caller : Target) (action : Nat) (offset : Int) :=
  if remains action offset then caller else persist base caller action

theorem afterDeadline (b c : Target) (t : Int) (h : 0 ≤ t) : pick b c 0 t = b := by
  simp [pick, remains, persist, Int.not_lt.mpr h]
theorem promoted (b c : Target) (t : Int) :
    pick b c 1 t = c ∧ pick b c 2 t = c ∧ pick b c 4 t = c := by
  simp [pick, remains, persist]
theorem cancel (b c : Target) (t : Int) : pick b c 3 t = b := by
  simp [pick, remains, persist]
-- Faults at the exact deadline and in the published countdown respectively.
def staleCall (b c : Target) (offset : Int) := if offset ≤ 0 then c else b
def staleHint (t : Int) := decide (t < 10)
theorem wrongRecipient (b c : Target) (h : c ≠ b) : staleCall b c 0 ≠ pick b c 0 0 := by
  simpa [staleCall, pick, remains, persist] using h
theorem staleInterval (t : Int) :
    staleHint t ≠ remains 0 t ↔ 0 ≤ t ∧ t < 10 := by
  simp only [staleHint,remains, true_and]
  by_cases h : t < 0
  · simp [h, show t < 10 by omega, show ¬0 ≤ t by omega]
  · simp [h, show 0 ≤ t by omega]

def main : IO Unit := do
  for origin in [:7] do
    for group in [:2] do
      for action in [:5] do
        if origin == 6 && action != 0 && action != 3 then continue
        for t in ([-10,-5,0,5,10] : List Int) do
          let b := background origin group
          let c := party group
          let tx := pick b c action t
          let later := persist b c action
          let hint := remains action t
          let mutant := if origin == 6 && action == 0 then staleHint t else hint
          IO.println s!"{origin} {group} {t} {action} {b.1} {b.2} {tx.1} {tx.2} {later.1} {later.2} {hint.toNat} {mutant.toNat}"
