-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- UI spec 3.1, a monitor toggle (21) in the low or high byte of role 1.
def validSlot (saved : Bool) (marker byte : Nat) :=
  saved && marker == 0x4b02 && byte == 21

def active (fault : Bool) (mode : Nat) :=
  let marker := if mode == 5 then 0 else 0x4b02
  let byte := if mode == 4 then 255 else 21
  validSlot (mode >= 3 || fault) marker byte

theorem noMarker (b : Nat) : validSlot true 0 b = false := by simp [validSlot]
theorem failedOnlyForNow : active false 2 = false ∧ active true 2 = true := by decide
theorem committed : active false 3 = true := by decide

def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut bad := 0
  for mode in [:6] do
    for held in [false,true] do
      let on := active fault mode
      if on != (mode == 3) then bad := bad + 1
      IO.println s!"KEY {mode} {held.toNat} {on.toNat}"
  IO.println s!"assignment fault={fault} cases=12 violations={bad}"
  pure (if bad == 0 then 0 else 1)
