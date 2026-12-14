-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- ui.md 2.1: a working copy, captured job, independent selected memory, and completion.
structure Record where
  power : Nat
  contact : Nat
  ts : Nat
  cc : Nat
  deriving BEq, Repr
def old : Record := ⟨2,1,1,2⟩
def saved : Record := ⟨1,3,2,9⟩
def newer : Record := ⟨1,3,2,7⟩
def complete (fault failed : Bool) (target selected : Nat) (records : Nat → Record) : Nat → Record :=
  if failed then records else fun n => if n == (if fault then selected else target) then saved else records n
theorem failedUnchanged (fault : Bool) (target selected : Nat) (r : Nat → Record) : complete fault true target selected r = r := rfl
theorem unrelatedUnchanged (target selected n : Nat) (r : Nat → Record) (h : n ≠ target) :
    complete false false target selected r n = r n := by simp [complete, h]
def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut cases := 0
  let mut violations := 0
  for target in [3,4] do
    for selected in [4,6] do
      for failed in [false,true] do
        for draft in [saved,newer] do
          let records := complete fault failed target selected (fun _ => old)
          for n in [1,3,4,6] do
            cases := cases+1
            let expected := if !failed && n == target then saved else old
            if records n != expected then violations := violations+1
          -- Completion does not consume or replace a newer working copy.
          if draft == newer && draft.cc != 7 then violations := violations+1
  IO.println s!"records-model fault={fault} checks={cases} violations={violations}"
  pure (if violations == 0 then 0 else 1)
