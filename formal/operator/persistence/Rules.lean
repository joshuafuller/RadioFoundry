-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
namespace Persistence
-- A deferred edit is volatile until a flush or the 2000 ms quiet boundary.
def restored (old edit committed : Bool) := if committed then edit else old
-- Monitor by default selects stored DMR memory channels; VFO is excluded.
def monitor (vfo pref : Bool) := pref && !vfo
theorem interrupted (old edit : Bool) : restored old edit false = old := rfl
theorem committed (old edit : Bool) : restored old edit true = edit := rfl
theorem vfoExcluded (p : Bool) : monitor true p = false := by cases p <;> rfl
theorem memoryUsesPref (p : Bool) : monitor false p = p := by cases p <;> rfl
-- Deliberate mutation: a RAM edit is mistaken for a committed value.
def fault (_old edit _committed : Bool) := edit
example : fault false true false != restored false true false := by decide
end Persistence
def main : IO Unit := do
  for vfo in [false,true] do
    for edit in [false,true] do
      for boundary in [0,1,2] do
        let saved := Persistence.restored (!edit) edit (boundary != 0)
        let active := Persistence.monitor vfo saved
        IO.println s!"{if vfo then 1 else 0} {if edit then 1 else 0} {boundary} {if saved then 1 else 0} {if active then 1 else 0}"
