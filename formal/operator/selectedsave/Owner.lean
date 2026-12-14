-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import Rules
open Operator

namespace Owner
-- Assumes distinct stored channels. A rejected write has no owner.
def capture (owner : Nat) (sample : Option Nat) : Option Nat :=
  if sample = some owner then some owner else none

theorem acceptsOnlyOwner (owner actual : Nat) (sample : Option Nat)
    (h : capture owner sample = some actual) : actual = owner := by
  unfold capture at h
  split at h <;> simp_all

-- A receiver hop or an A/B switch never changes the identity attached to a pending edit.
-- Candidate policy for the editor: on success remove just the edited channel's override.
def finish (active : Channels) (posted replacement : Nat) := put active posted replacement

theorem completion (old : Channels) (posted new value : Nat) (h : new ≠ posted) :
    finish old posted value posted = value ∧ finish old posted value new = old new :=
  ⟨saved old posted value, isolated old posted new value h⟩

theorem completionCanClobber (old : Channels) (posted now value : Nat)
    (h : now ≠ posted) (changed : old now ≠ value) :
    finish old now value now ≠ finish old posted value now := by
  rw [(completion old posted now value h).2]
  unfold finish
  rw [saved]
  exact Ne.symm changed

end Owner

open Owner
def main : IO Unit := do
  for n in [1,4] do
    let active := finish (fun _ => 0) n 1
    let stored := put (fun _ => 2) n 1
    IO.println s!"editor{n}={active 1},{active 4},{stored 1},{stored 4}"
  IO.println s!"storeTarget={put (fun _ => 1) 4 3 1},{put (fun _ => 1) 4 3 4}"
  IO.println s!"storePower={put (fun _ => 2) 4 0 1},{put (fun _ => 2) 4 0 4}"
  IO.println s!"newA={finish (fun _ => 888) 4 9 1}"
  IO.println s!"privateA={finish (fun _ => 9991234) 4 9 1}"
  IO.println s!"powerA={finish (fun _ => 0) 4 2 1}"
  IO.println s!"owner={(capture 4 (some 4)).getD 0}"
