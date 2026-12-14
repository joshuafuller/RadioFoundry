-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- The hop ends the previous channel's reply; a call on a different list must
-- not acquire HOLD merely because that old reply was still alive.
structure State where
  channel : Nat
  skipped : List Nat
  replyUntil : Nat
  phaseAt : Nat
  deriving Repr
def hop (fault : Bool) (s : State) (next now : Nat) : State :=
  {s with channel := next, replyUntil := if fault then s.replyUntil else 0, phaseAt := now}
def plays (member : Bool) (s : State) (now : Nat) : Bool :=
  member || (now < s.replyUntil)
def resumeDue (ended delay now : Nat) : Bool := ended + delay <= now
theorem noStaleReply (s : State) (next now : Nat) :
    plays false (hop false s next now) now = false := by simp [plays, hop]
theorem resumeBoundary (ended delay : Nat) : resumeDue ended delay (ended+delay) = true := by
  simp [resumeDue]
theorem skipRetained (s : State) (next now : Nat) (fault : Bool) :
    (hop fault s next now).skipped = s.skipped := by rfl
-- Compare independent operator intent with the implementation-side predicate
-- for independently varied scan delay, reply lifetime, skip and clock edges.
def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut checks := 0
  let mut failures := 0
  for delay in [0,2000,30000] do
    for reply in [0,1000,10000] do
      for skip in [false,true] do
        for elapsed in [0,1,999,1000,1001,9999,10000,10001,29999,30000,30001] do
          let now := if skip then elapsed else delay+elapsed
          let s : State := ⟨4, if skip then [4] else [],reply,0⟩
          let moved := hop fault s 6 now
          checks := checks+1
          if plays false moved now then
            failures := failures+1
            IO.println s!"counterexample delay={delay} reply={reply} skip={skip} now={now}: unwanted successor plays"
  IO.println s!"scan-model fault={fault} checks={checks} violations={failures}"
  pure (if failures == 0 then 0 else 1)
