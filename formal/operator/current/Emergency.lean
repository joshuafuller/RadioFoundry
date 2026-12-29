-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Conventional emergency rules from docs/spec/dmr-emergency.md, sections 2 and 3.
inductive Owner where
  | off | pending | automatic | held
  deriving BEq, DecidableEq

open Owner

def tick (o : Owner) (live : Bool) : Owner :=
  match o with
  | automatic => if live then automatic else off
  | other => other

def cancel : Owner → Owner
  | held => held
  | _ => off

def press : Owner → Owner
  | automatic => held
  | other => other

def release : Owner → Owner
  | held => off
  | other => other

theorem cancelStops (o : Owner) (h : o ≠ held) (live : Bool) :
    tick (cancel o) live = off := by
  cases o <;> simp_all [cancel, tick]

theorem takeover (live : Bool) : tick (press automatic) live = held := by rfl

theorem noResume (before after : Bool) :
    tick (release (tick (press automatic) before)) after = off := by rfl

-- Fault: treat the still-running timer as a fresh request to key.
def rearm (o : Owner) (live : Bool) : Owner :=
  if live && o == off then automatic else tick o live

theorem catchesRearm :
    rearm (release (press automatic)) true ≠ tick (release (press automatic)) true := by
  decide

def allSent : List Bool → Bool
  | [] => true
  | x :: xs => x && allSent xs

theorem anyFailure (pre post : List Bool) : allSent (pre ++ false :: post) = false := by
  induction pre with
  | nil => rfl
  | cons b bs ih => simp [allSent, ih]

theorem lastOnlyWrong : allSent [false, true, true] ≠ ([false, true, true].getLast?).getD false := by
  decide

def observe (mode ms : Nat) (o : Owner) : IO Unit := do
  let early := tick o (decide (ms + 30 < 4000))
  let late := tick early (decide (ms + 1000 < 4000))
  let keyed := (late != off && late != pending).toNat
  IO.println s!"operator {mode} {ms} | {(early == automatic).toNat} {keyed} {keyed}"

def main : IO Unit := do
  for a in [false, true] do
    for b in [false, true] do
      for c in [false, true] do
        let ok := allSent [a, b, c]
        IO.println s!"attempts {a.toNat} {b.toNat} {c.toNat} | {a.toNat + b.toNat + c.toNat} {ok.toNat} {(!ok).toNat}"
  -- Cancel before dispatch, during a call, or during the preceding alarm.
  observe 0 0 (cancel pending)
  observe 1 300 (cancel automatic)
  observe 2 4000 (tick automatic false)
  observe 3 300 (cancel pending)
  for ms in [500, 1000, 2500, 3990, 4000, 4010, 4300] do
    observe 4 ms (release (tick (press automatic) (decide (ms < 4000))))
