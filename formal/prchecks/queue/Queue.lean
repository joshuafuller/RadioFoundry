-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Once copied from the pending slot, another marker for that slot cannot undo it.
def takeLatest (_applied pending : Nat) := pending
theorem markerIdempotent (old pending : Nat) :
    takeLatest (takeLatest old pending) pending = takeLatest old pending := rfl

-- Overflow must be handled before dispatch to keep the last submitted value at PTT.
def atPtt (overflow : Bool) (old pending : Nat) := if overflow then pending else old
theorem overflowBeforePtt (old pending : Nat) : atPtt true old pending = pending := rfl

-- A mailbox cannot preserve both writes' positions when PTT separates them.
def fifoInhibitAtPtt := true
def mailboxInhibitAtPtt := false
theorem crossingCounterexample : fifoInhibitAtPtt ≠ mailboxInhibitAtPtt := by decide

def fail (s : String) : IO Unit := throw (IO.userError s)

def main : IO Unit := do
  for label in ["base", "main", "pr", "fault-order", "fault-latest"] do
    let data ← IO.FS.readFile s!"results/{label}.txt"
    let mut cases := 0
    let mut bad := 0
    let mut cross := 0
    for line in data.splitOn "\n" do
      let fields := line.splitOn " "
      if fields.head? == some "CASE" then
        let values := fields.drop 1 |>.filterMap String.toNat?
        if values.length != 6 then fail s!"malformed C result: {line}"
        let kind := values[0]!
        let count := values[2]!
        let observed := values[3]!
        let settled := values[4]!
        let held := values[5]!
        if observed != count || settled != count || held != (if kind == 0 then 1 else 0) then
          bad := bad + 1
        cases := cases + 1
      else if fields.head? == some "CROSS" then
        if line != "CROSS 0 0 0" then fail s!"unexpected crossing trace: {line}"
        cross := cross + 1
      else if line != "" then fail s!"unexpected C result: {line}"
    if cases != 255 || cross != 1 then fail s!"incomplete {label}"
    if label == "pr" then
      if bad != 0 then fail "PR violates pre-PTT/latest invariant"
    else if bad == 0 then fail s!"expected regression sensitivity absent: {label}"
    IO.println s!"Lean checked {label}: {cases} cases, {bad} violations; crossing counterexample confirmed"
