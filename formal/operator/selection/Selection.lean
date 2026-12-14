-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
inductive Identity where
  | memory | vfo
  deriving BEq, Repr
open Identity
inductive Action where
  | select (i : Identity) | incoming
open Action
def step (fault : Bool) (old : Identity) : Action → Identity
  | select i => i
  | incoming => if fault then memory else old
theorem incomingPreserves (i : Identity) : step false i incoming = i := by rfl
theorem lastSelectionWins (i old : Identity) : step false old (select i) = i := by rfl
-- Enumerate all five-event words, checking every prefix against independently tracked intent.
def explore (fault : Bool) (depth : Nat) (intent actual : Identity) : Nat × Nat :=
  if intent != actual then (0,1) else
  match depth with
  | 0 => (1,0)
  | n+1 =>
    [select memory, select vfo, incoming].foldl (fun (ok,bad) a =>
      let nextIntent := match a with | select i => i | incoming => intent
      let (o,b) := explore fault n nextIntent (step fault actual a)
      (ok+o,bad+b)) (0,0)
def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let (ok,bad) := explore fault 5 memory memory
  IO.println s!"selection-model fault={fault} leaves={ok} violations={bad}"
  pure (if bad == 0 then 0 else 1)
