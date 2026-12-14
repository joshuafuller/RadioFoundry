-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- docs/spec/dmr-voice.md sections 1 and 5.1. Only a conventional group call
-- on a matching slot and color code with no active reply or temporary target.
structure Call where
  target : Bool
  listed : Bool
  monitor : Bool
  encrypted : Bool
  header : Bool
  loaded : Option Nat
  incoming : Nat

def accepts (c : Call) := c.monitor || c.target || c.listed
def playable (c : Call) :=
  accepts c && (!c.encrypted || (c.header && c.loaded == some c.incoming))

theorem requiresKey (c : Call) (h : c.encrypted = true) (p : playable c = true) :
    c.header = true ∧ c.loaded = some c.incoming := by
  simp [playable, h] at p
  exact p.2

theorem listedWithKey (c : Call) (l : c.listed = true) (h : c.header = true)
    (k : c.loaded = some c.incoming) : playable c = true := by
  simp [playable, accepts, l, h, k]

-- The fixture tunes B in every case. In Dual Watch B can be selected or visited.
-- The two decisions are checked separately in C, including RX with no voice.
def main : IO Unit := do
  for mode in [:3] do
    for group in [:3] do
      for monitor in [false, true] do
        for kind in [:6] do
          let c : Call := ⟨group == 1, group == 0, monitor, kind != 0,
            kind != 0 && kind != 3, if kind == 4 then none else some 7,
            if kind == 5 then 8 else 7⟩
          IO.println s!"{mode} {group} {monitor.toNat} {kind} {(accepts c).toNat} {(playable c).toNat}"
