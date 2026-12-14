-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
namespace Battery
-- The channel row is permission; global is the master enable.
def shown (noEco : Bool) : Bool := !noEco
def effective (global noEco : Bool) : Bool := global && shown noEco
theorem globalOff (n : Bool) : effective false n = false := by cases n <;> rfl
theorem channelVeto (g : Bool) : effective g true = false := by cases g <;> rfl
theorem bothRequired (g n : Bool) : effective g n = true ↔ g = true ∧ n = false := by
  cases g <;> cases n <;> simp [effective, shown]
-- Deliberate fault: treating channel permission as an independent enable.
def fault (g n : Bool) := g || shown n
example : fault false false ≠ effective false false := by decide
end Battery
def main : IO Unit := do
  for g in [false, true] do
    for n in [false, true] do
      IO.println s!"{if g then 1 else 0} {if n then 1 else 0} {if Battery.shown n then 1 else 0} {if Battery.effective g n then 1 else 0}"
  if Battery.fault false false == Battery.effective false false then
    throw (IO.userError "fault was not detected")
