-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Finite abstraction of detect.locate and open.fromBundle at a known nonzero board base.
inductive Layout where
  | blank | unknown | openfw | stock
  deriving DecidableEq, Repr
inductive Result where
  | reject | rf | stock
  deriving DecidableEq, Repr
open Layout
-- locate's nonzero short-region branch discards raw classifier evidence.
def observed (short : Bool) (raw : Layout) : Layout :=
  if short then blank else raw
-- fromBundle: SPI present, board has a nonzero base, RF current firmware.
def fallback (found : Layout) (stockAtZero : Bool) : Result :=
  if found == openfw then .rf
  else if found == blank && stockAtZero then .stock
  else .reject
-- The PR's guard proves its intended condition only after locate has classified the region.
theorem unknown_refused (s : Bool) : fallback unknown s = .reject := by
  cases s <;> rfl
-- With enough bytes, corrupt raw evidence remains unknown, so it is refused.
theorem full_unknown_refused (s : Bool) :
    fallback (observed false unknown) s = .reject := by
  cases s <;> rfl
-- Short input destroys that implication, even if the partial bytes already prove corruption.
theorem partial_unknown_stock :
    fallback (observed true unknown) true = .stock := by rfl
-- A readable partial RF region also loses to stale stock.
theorem partial_readable_stock :
    fallback (observed true openfw) true = .stock := by rfl
-- Exhaustive characterization over the two booleans and four classifier outputs.
theorem stock_iff (short s : Bool) (raw : Layout) :
    fallback (observed short raw) s = .stock ↔
      s = true ∧ (short = true ∨ raw = blank) := by
  cases short <;> cases s <;> cases raw <;> decide
-- Sensitivity: raw evidence must remain relevant to reject incomplete nonblank regions.
def conservative (short : Bool) (raw : Layout) (s : Bool) : Result :=
  if short && raw != blank then .reject else fallback raw s
theorem conservative_unknown_never_stock (short s : Bool) :
    conservative short unknown s ≠ .stock := by
  cases short <;> cases s <;> decide
#check stock_iff
#check partial_unknown_stock
