-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Proposed recovery policy: only persistence advances the comparison copy.
-- Distinguish the original CC2 or absent record from the queued CC9 and a
-- newer CC7 edit. Equality of these CCs represents equality of our drafts.
def baseline (early success fresh : Bool) : Option Nat :=
  if success || early then some 9 else if fresh then none else some 2

def retry (early success fresh newer : Bool) : Bool :=
  baseline early success fresh != some (if newer then 7 else 9)

theorem failureKeepsDirty (fresh newer : Bool) :
    retry false false fresh newer = true := by cases fresh <;> cases newer <;> decide
theorem successClearsOnlyMatchingDraft (fresh newer : Bool) :
    retry false true fresh newer = newer := by cases fresh <;> cases newer <;> decide

def main (args : List String) : IO UInt32 := do
  let early := args.contains "fault"
  let mut bad := 0
  for layout in [:2] do
    for fresh in [false, true] do
      for order in [:3] do
        let newer := order == 2
        let queued := retry early false fresh newer
        let target := if fresh then 3 else 4
        IO.println s!"case-{layout}-{fresh.toNat}-1-{order}.log RETRY queued={queued.toNat} target={target} fresh={fresh.toNat} newer={newer.toNat}"
        if !queued then bad := bad + 1
  IO.println s!"retry early={early} cases=12 violations={bad}"
  pure (if bad == 0 then 0 else 1)
