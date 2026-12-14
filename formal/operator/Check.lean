-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import Rules
open Operator

namespace Completion
-- The first save owns the stored contact. The latest choice owns the next call.
def next (stored : Channels) (ch : Nat) (choice : Option Nat) : Nat :=
  choice.getD (stored ch)

theorem latest (s : Channels) (job ch saved newer : Nat) :
    next (put s job saved) ch (some newer) = newer := rfl

theorem written (s : Channels) (job saved : Nat) :
    next (put s job saved) job none = saved := Operator.saved s job saved

-- Even the complete updated codeplug and the selected channel are insufficient.
-- Two histories with exactly these observables require different destinations.
theorem noStoreOracle (s : Channels) (job ch saved newer : Nat)
    (h : (put s job saved) ch ≠ newer) :
    ¬ ∃ f : Channels → Nat → Nat, ∀ choice : Option Nat,
      f (put s job saved) ch = next (put s job saved) ch choice := by
  rintro ⟨f, hf⟩
  exact h ((hf none).symm.trans (hf (some newer)))

-- The earlier saved/isolated theorems can both hold while clearing the
-- selected channel's temporary choice on completion gives a wrong call.
def pair : Channels := fun _ => 201
theorem witness : let s := put pair 4 9
    s 4 = 9 ∧ s 1 = 201 ∧ next s 4 none ≠ next s 4 (some 888) ∧
    next s 1 none ≠ next s 1 (some 888) := by decide

-- Whichever retention policy is adopted, receiver phase cannot change it.
def afterStop (keep : Bool) (base changed : Nat) := if keep then changed else base
def lostOnHop (atB : Bool) (base changed : Nat) := if atB then changed else base
theorem phaseConflict (base changed : Nat) (h : base ≠ changed) :
    ∀ keep : Bool, ¬ ∀ atB : Bool, lostOnHop atB base changed = afterStop keep base changed := by
  intro _ agree
  exact h ((agree false).trans (agree true).symm)

-- Two consecutive equal raw samples are required before a key becomes stable.
-- Assumes an initially idle key, aligned edges and 10 ms scans as in the C test.
def sampled (ms : Nat) : Nat × Nat :=
  if ms < 20 then (0,0) else gestures (ms - 10) 600
theorem bounce : gestures 0 600 = (1,0) ∧ sampled 10 = (0,0) := by decide
theorem stable (ms : Nat) (h : 20 ≤ ms) :
    (sampled ms).1 + (sampled ms).2 = 1 := by
  simp [sampled, Nat.not_lt.mpr h]
  exact oneAction _ _
end Completion

open Completion
def main : IO Unit := do
  emitRules
  for ch in [1,4] do
    IO.println s!"newer{ch}={next (put pair 4 9) ch (some 888)}"
  for ms in [10,20] do
    IO.println s!"press{ms}={(sampled ms).1}"
  IO.println s!"keepTG={afterStop true 201 9}"
  IO.println s!"keepPower={afterStop true 2 0}"
  IO.println s!"offB={put (fun _ => 0) 1 1 4}"
