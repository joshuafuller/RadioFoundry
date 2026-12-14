-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- In this fixture each sender always uses the same destination.
-- Incoming group 9 has sender 9992222. All other callers call privately.
def target (source : Nat) : Nat :=
  if source == 0 then 0 else if source == 9992222 then 9 else 16777216 + source

def push (source : Nat) (history : List Nat) : List Nat :=
  (source :: history.filter (· != source)).take 12

def atRow (xs : List Nat) (i : Nat) := target (xs[i]?.getD 0)

def publish (stale : Bool) (old fresh : List Nat) (i : Nat) :=
  atRow (if stale then old else fresh) i

theorem display_agrees (old fresh : List Nat) (i : Nat) :
    publish false old fresh i = atRow fresh i := rfl
theorem can_redirect_private_to_group :
    publish true [9992222] (push 9991234 [9992222]) 0 = 9 ∧
    atRow (push 9991234 [9992222]) 0 = 16777216 + 9991234 := by decide

def initial (m : Nat) : List Nat :=
  if m == 10 then ((List.range 12).map (9997000 + ·)).reverse
  else if m >= 9 then []
  else if m == 1 || m == 3 then [9992222]
  else if m == 4 || m == 5 then [9992222,9991234]
  else [9991234]

def arrival (m : Nat) : Nat :=
  if [3,5,9].contains m then 9991234
  else if [4,10].contains m then 9993333
  else if [2,6,7,8].contains m then 9992222
  else 0

def main (args : List String) : IO UInt32 := do
  let stale := args.contains "fault"
  let mut bad := 0
  for m in [:12] do
    let before := initial m
    let src := arrival m
    let after := if src == 0 then before else push src before
    let i := if m == 4 then 1 else if m == 10 then 11 else 0
    let shown := atRow after i
    let cached := publish (stale && m != 6) before after i
    for w in [0,10] do
      -- Moving away and back refreshes the cache. OK reads the current row.
      -- With no focused target, PTT falls back to a live reply or the channel.
      let fallback := if w != 0 then target src else 201
      let air := if m == 11 || m == 7 then shown else if cached == 0 then fallback else cached
      if air != shown then bad := bad + 1
      let sources := String.intercalate " " (after.map toString)
      IO.println s!"ROW {m} {w} {i} {shown} {cached} {air} {sources}"
  IO.println s!"recent stale={stale} checks=24 violations={bad}"
  pure (if bad == 0 then 0 else 1)
