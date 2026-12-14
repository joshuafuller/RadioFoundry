-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Channel default 201, followed by two distinct listen-list entries.
def step (down : Bool) := if down then 3100 else 9
def afterHold (extra down save : Bool) :=
  step (if extra && save then !down else down)
def resolveSave (lost save : Bool) (target : Nat) :=
  if save && !lost then target else 201

theorem dialogPreserves (down save : Bool) :
    afterHold false down save = step down := by simp [afterHold]
theorem holdCommits (down : Bool) :
    resolveSave false true (afterHold false down true) = step down := by
  simp [resolveSave, afterHold]
theorem temporaryClears (n : Nat) : resolveSave false false n = 201 := rfl
theorem extraVisible (d : Bool) : afterHold true d true ≠ step d := by
  cases d <;> decide

def main (args : List String) : IO UInt32 := do
  let extra := args.contains "extra"
  let lost := args.contains "lost"
  let mut bad := 0
  for layout in [:3] do
    for down in [false,true] do
      for dialog in [:6] do
        for save in [false,true] do
          let chosen := step down
          let now := afterHold extra down save
          let later := resolveSave lost save now
          let power := if dialog >= 4 && save then 0 else 2
          if now != chosen || later != (if save then chosen else 201) then
            bad := bad + 1
          IO.println s!"CASE {layout} {down.toNat} {dialog} {save.toNat} {chosen} {now} {later} {power}"
  IO.println s!"dialogs extra={extra} lost={lost} cases=72 violations={bad}"
  pure (if bad == 0 then 0 else 1)
