-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import Std

-- Projection of confirmedBlock: valid same-rate, unflagged serials only.
-- CRC validity and payload identity are separately exercised by the C harness.
structure Rx where
  count : Nat
  expected : Nat
  good : List Nat
  active : Bool
  deriving DecidableEq, Repr

def step (dedup : Bool) (s : Rx) (serial : Nat) : Rx :=
  if !s.active || (dedup && s.good.contains serial) then s else
  { s with count := s.count + 1,
           good := if s.good.contains serial then s.good else serial :: s.good,
           active := s.count + 1 < s.expected }

def run (dedup : Bool) (s : Rx) (trace : List Nat) : Rx :=
  trace.foldl (step dedup) s

-- Invariant required by duplicate tolerance: after all three valid serials have
-- arrived, none is still missing. An extra identical block must not defeat it.
def complete (s : Rx) : Bool :=
  [0, 1, 2].all s.good.contains

def first : Rx := ⟨0, 3, [], true⟩
def retry : Rx := ⟨0, 2, [0], true⟩

theorem controls_complete :
    complete (run false first [0, 1, 2]) = true ∧
    complete (run false retry [1, 2]) = true := by decide

theorem duplicate_counterexamples :
    complete (run false first [0, 0, 1, 2]) = false ∧
    complete (run false retry [0, 1, 2]) = false ∧
    (run false first [0, 0, 1, 2]).active = false ∧
    (run false retry [0, 1, 2]).active = false := by decide

theorem sensitivity_control :
    complete (run true first [0, 0, 1, 2]) = true ∧
    complete (run true retry [0, 1, 2]) = true := by decide
