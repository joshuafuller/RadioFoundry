-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors

-- B remains selected. The policy for an empty VFO here starts with B's RX.
-- Phase independence and the frequency shown before PTT can be tested
-- independently of the particular policy chosen for an empty VFO.
def memory (onB : Bool) : Nat := if onB then 145500000 else 438500000
def seed (fault saved onB : Bool) :=
  if saved then 146550000 else memory (!fault || onB)
def first (fault saved onB : Bool) :=
  if fault && !saved && !onB then 0 else seed fault saved onB
def beforeCall (fault saved onB early : Bool) :=
  if early then first fault saved onB else seed fault saved onB

theorem stable (saved onB : Bool) : seed false saved onB = seed false saved true := by
  simp [seed]
theorem predicts (saved onB early : Bool) :
    beforeCall false saved onB early = seed false saved onB := by
  simp [beforeCall, first, seed]
theorem kept (fault onB : Bool) : seed fault true onB = 146550000 := by simp [seed]
theorem phaseWitness : seed true false false ≠ seed true false true := by decide
theorem emptyWitness : beforeCall true false false true = 0 := by decide

def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut phases := 0
  let mut hidden := 0
  for saved in [false, true] do
    for onB in [false, true] do
      for early in [false, true] do
        let initial := first fault saved onB
        let shown := beforeCall fault saved onB early
        let tx := seed fault saved onB
        if tx != seed fault saved true then phases := phases + 1
        if shown != tx then hidden := hidden + 1
        IO.println s!"CASE {saved.toNat} {onB.toNat} {early.toNat} {initial} {shown} {tx}"
  IO.println s!"first-vfo fault={fault} cases=8 phase={phases} unannounced={hidden}"
  pure (if phases + hidden == 0 then 0 else 1)
