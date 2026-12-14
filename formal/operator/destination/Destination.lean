-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- A destination has a number and a private/group discriminator.
structure Target where
  id : Nat
  unitCall : Bool
  deriving DecidableEq, Repr

-- docs/spec/dmr-voice.md 51-68. Focus wins even when it equals the
-- configuration underneath a live reply.
def choose (base : Target) (reply focus : Option Target) : Target :=
  focus.getD (reply.getD base)

theorem focused (b f : Target) (r : Option Target) :
    choose b r (some f) = f := rfl
theorem replyWins (b r : Target) : choose b (some r) none = r := rfl
theorem expired (b : Target) : choose b none none = b := rfl

-- Model a stack that cancels the reply only on a changed configuration.
def sticky (b : Target) (r f : Option Target) :=
  if f = some b then r.getD b else choose b r f

theorem counterexample (b r : Target) (h : r ≠ b) :
    sticky b (some r) (some b) ≠ choose b (some r) (some b) := by
  simpa [sticky,choose] using h

theorem exactGap (b : Target) (r f : Option Target) :
    sticky b r f ≠ choose b r f ↔ f = some b ∧ r.getD b ≠ b := by
  by_cases h : f = some b
  · simp [h,sticky,choose]
  · simp [h,sticky]

def main : IO Unit := do
  for m in [0,1] do
    let b : Target := ⟨if m = 0 then 201 else 888, false⟩
    for heard in [0,1,2] do
      for phase in (if heard = 0 then [0] else [0,1,2,3]) do
        let r : Option Target := if phase ≠ 0 ∨ heard = 0 then none
          else if heard = 1 then some ⟨9,false⟩ else some ⟨9995555,true⟩
        let focus := [none, some (Target.mk 9991234 true), some b, some {b with unitCall := true}]
        for (i,f) in focus.zipIdx.map (fun (v,k) => (k,v)) do
          let want := choose b r f
          let mutResult := sticky b r f
          IO.println s!"{m} {heard} {phase} {i} {want.id} {want.unitCall.toNat} {mutResult.id} {mutResult.unitCall.toNat} {b.id}"
