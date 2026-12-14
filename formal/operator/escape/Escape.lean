-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- An independent bounded intent model, not a translation of the C stack.
structure Menu where
  depth : Nat
  focus : Nat
  rows : Nat
  typed : Nat
  blocked : Bool
  deriving Repr

def down (m : Menu) : Menu :=
  {m with focus := if m.rows == 0 then 0 else (m.focus+1)%m.rows}
def back (m : Menu) : Menu :=
  if m.typed > 0 then {m with typed := m.typed-1}
  else {m with depth := m.depth-1}
def home (fault : Bool) (m : Menu) : Menu :=
  {m with depth := if fault then m.depth else 0, typed := 0}
def choose (m : Menu) : Menu :=
  if m.blocked then m else {m with depth := m.depth+1}

theorem longBackHome (m : Menu) : (home false m).depth = 0 := by rfl
theorem unavailableStays (m : Menu) (h : m.blocked = true) : choose m = m := by
  simp [choose,h]
theorem filterBeforePop (m : Menu) (h : m.typed > 0) : (back m).depth = m.depth := by
  simp [back,h]

def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut failures := 0
  let mut checks := 0
  for depth in List.range 8 do
    for rows in List.range 17 do
      for focus in List.range (max 1 rows) do
        for typed in List.range 3 do
          for blocked in [false,true] do
            let m : Menu := ⟨depth,focus,rows,typed,blocked⟩
            let n := down m
            checks := checks+1
            if (if rows == 0 then n.focus != 0 else n.focus >= rows) ||
                (home fault m).depth != 0 ||
                (blocked && (choose m).depth != depth) ||
                (typed > 0 && (back m).depth != depth) then
              failures := failures+1
  IO.println s!"escape-model fault={fault} checks={checks} violations={failures}"
  pure (if failures == 0 then 0 else 1)
