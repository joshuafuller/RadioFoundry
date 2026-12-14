-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Admission is decided before comparing a focused row to a reply.
def admit (ended : Bool) (focused : Nat) : Option Nat :=
  if ended then some focused else none

theorem busy (row : Nat) : admit false row = none := rfl
theorem released (row : Nat) : admit true row = some row := rfl
def faulty (_ended : Bool) (row : Nat) := some row
theorem catches (row : Nat) : faulty false row ≠ admit false row := by
  simp [faulty,admit]

def main : IO Unit := do
  for row in [201,9991234] do
    for ended in [false,true] do
      IO.println s!"{row} {ended.toNat} {(admit ended row).getD 0}"
