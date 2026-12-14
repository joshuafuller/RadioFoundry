-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Local starts with A's memory, which B must skip. Index zero in our ring
-- is North, the first eligible memory after the zone change.
def ring (dual : Bool) : List Nat := if dual then [1,7,8] else [1,7,8,4]
def turn (dual : Bool) (dir : Int) (count : Nat) :=
  let ids := ring dual
  ids[((dir.sign * (count : Int)) % (ids.length : Int)).toNat]?.getD 0

def submitted (dual : Bool) (schedule : Nat) (n : Int) :=
  if dual || schedule >= 2 then n.natAbs else min n.natAbs 8

def delivered (dual : Bool) (schedule : Nat) (n : Int) :=
  let limit := if dual && schedule == 0 then 15 else 16
  let posts := submitted dual schedule n
  if schedule == 2 then posts else min posts limit

def pane (fault dual : Bool) (schedule : Nat) (n : Int) :=
  turn dual n (if fault && dual then submitted dual schedule n else delivered dual schedule n)

def tuned (dual onA : Bool) (memory : Nat) := if dual && onA then 4 else memory

theorem settles (dual : Bool) (schedule : Nat) (n : Int) :
    pane false dual schedule n = tuned dual false (turn dual n (delivered dual schedule n)) := by
  simp [pane, tuned]
theorem aHopIsAllowed (m : Nat) : tuned true true m = 4 := rfl
theorem oneLostCanChangeType :
    pane true true 3 17 = 8 ∧ pane false true 3 17 = 7 := by decide

def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut bad := 0
  for dual in [false,true] do
    for sched in [:4] do
      for n in ([0,1,-1,3,8,9,-9,15,16,-16,17,-17] : List Int) do
        let k := delivered dual sched n
        let actual := turn dual n k
        let shown := pane fault dual sched n
        if shown != actual then bad := bad + 1
        let lost := submitted dual sched n - k
        IO.println s!"CASE {dual.toNat} {sched} {n} {turn dual n n.natAbs} {shown} {actual} {lost} {k + dual.toNat}"
  IO.println s!"queue fault={fault} cases=96 violations={bad}"
  pure (if bad == 0 then 0 else 1)
