-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
structure Watch where
  selected : Bool
  targetA : Nat
  targetB : Nat
  deriving BEq
-- false=A, true=B; receiving side is independent of selection.
def edit (fault : Bool) (receiving : Bool) (s : Watch) : Watch :=
  if (if fault then receiving else s.selected) then {s with targetB := 9}
  else {s with targetA := 9}
def ended (talkback : Bool) (receiving : Bool) (s : Watch) : Watch :=
  if talkback then {s with selected := receiving} else s
def expiry (original : Bool) (s : Watch) : Watch := {s with selected := original}
theorem editSelectedB (r : Bool) :
  edit false r ⟨true,201,201⟩ = ⟨true,201,9⟩ := by rfl
theorem offKeepsPTT (r : Bool) (s : Watch) : ended false r s = s := by rfl
theorem expiryRestores (s : Watch) : (expiry true s).selected = true := by rfl
def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut cases := 0
  let mut bad := 0
  for selected in [false,true] do
    for receiving in [false,true] do
      for tb in [false,true] do
        let s : Watch := ⟨selected,201,201⟩
        let e := edit fault receiving s
        let expected : Watch := if selected then ⟨selected,201,9⟩ else ⟨selected,9,201⟩
        let after := ended tb receiving e
        cases := cases+1
        if e != expected || after.selected != (if tb then receiving else selected) ||
            (expiry selected after).selected != selected then bad := bad+1
  IO.println s!"watch-model fault={fault} cases={cases} violations={bad}"
  pure (if bad == 0 then 0 else 1)
