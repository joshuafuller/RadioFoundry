-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Same frequency, both channels admit the group. Key choice follows the
-- receiving channel. A second key in the system does not make it active.
def recovers (onA : Bool) (a b incoming : Nat) : Bool :=
  (if onA then a else b) == incoming

theorem sameKeys (onA : Bool) (a incoming : Nat) :
    recovers onA a a incoming = recovers false a a incoming := by
  cases onA <;> rfl

theorem onlyOnA (a b : Nat) (h : a ≠ b) :
    recovers true a b a = true ∧ recovers false a b a = false := by
  simp [recovers, Ne.symm h]

-- Pending PI in the reported implementation, not a proposed radio standard.
-- LC is available on the first voice report. The second confirms the call.
def retained (firstMs gapMs : Nat) : Bool := firstMs + gapMs < 390

theorem boundary : retained 300 85 = true ∧ retained 300 90 = false ∧
    retained 360 60 = false := by decide

-- docs/spec/dmr-voice.md section 2. Interpret "played" as at least one
-- recovered voice frame. The owner of this policy can choose differently.
def nextGroup (defaultGroup heard frames : Nat) (window : Bool) : Nat :=
  if window && frames != 0 then heard else defaultGroup

theorem silent (base heard : Nat) (window : Bool) :
    nextGroup base heard 0 window = base := by simp [nextGroup]

def main : IO Unit := do
  -- Every 5 ms across the 150 ms B dwell followed by the 150 ms A dwell.
  for mode in [:2] do
    for pair in [:5] do
      for step in [:60] do
        let phase := step * 5
        let startsA := mode == 1 && phase >= 150
        let staysA := startsA && pair != 0 && pair != 4
        let a := if pair == 2 then 8 else 7
        let b := if pair == 3 then 8 else 7
        -- Split frequencies. If all three LC headers fall on the other
        -- frequency, B gets PI and then its first voice with LC at F.
        let late := pair == 0 && startsA && phase < 180
        let ok := recovers staysA a b 7 && !late
        IO.println s!"hop {mode} {pair} {phase} {if startsA then 1 else 4} {if staysA then 1 else 4} {if ok then 36 else 0}"
  for delay in [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60] do
    IO.println s!"time {delay} {if retained 300 (60+delay) then 24 else 0}"
  for frames in [0, 36] do
    for openWindow in [false, true] do
      IO.println s!"reply {frames} {openWindow.toNat} {nextGroup 201 9 frames openWindow}"
