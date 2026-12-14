-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Open firmware CPS 7.3.3. A wire level is not a radio slider position.
def wire (b : Nat) : Option Nat :=
  if b == 0 then none else some (if b > 21 then 10 else b)

def decoded (ignore : Bool) (b : Nat) : Option Nat :=
  if ignore then none else wire b

theorem dropCollides (b : Nat) : decoded true b = decoded true 0 := rfl
theorem explicitDistinct (b : Nat) (h : b ≠ 0) :
    decoded false b ≠ decoded false 0 := by simp [decoded, wire, h]
theorem cannotRecover (f : Option Nat → Nat) :
    ¬ (f (decoded true 0) = 5 ∧ f (decoded true 1) = 1) := by
  simp [decoded]
  omega

def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut bad := 0
  for b in [:256] do
    let value := decoded fault b
    if value != wire b then bad := bad + 1
    IO.println s!"BYTE {b} {(value == decoded fault 0).toNat} {(wire b).getD 0}"
  IO.println s!"squelch fault={fault} checks=256 violations={bad}"
  pure (if bad == 0 then 0 else 1)
