-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- A bounded operator contract, independent of the C implementation.
def percent (step : Nat) : Nat := (step * 100 + 8) / 16
def threshold (sql : Nat) : Nat := 67 - sql * 3
def sqlOpen (sql noise : Nat) : Bool := sql == 0 || noise < threshold sql
structure Intent where
  digital : Bool
  wanted : Bool
  monitor : Bool
  transmitting : Bool
  modemVoice : Bool
  sql : Nat
  noise : Nat
  step : Nat
  deriving Repr
structure Route where
  speaker : Bool
  pcm : Bool
  audible : Bool
  deriving BEq, Repr
def decision (s : Intent) : Route := Id.run do
  let heard := if s.digital then s.wanted || s.monitor else sqlOpen s.sql s.noise || s.monitor
  let active := heard && !s.transmitting
  let speaker := active && (!s.digital || s.modemVoice)
  let pcm := active && s.digital && !s.modemVoice
  return ⟨speaker, pcm, (speaker || pcm) && s.step != 0⟩
-- The mutation incorrectly treats every detected digital call as playable.
def implementation (fault : Bool) (s : Intent) : Route :=
  decision (if fault && s.digital then {s with wanted := true} else s)
def volume (soft : Bool) (stored knob : Nat) (override held : Option Nat) : Nat :=
  if soft then percent stored else
    match override with
    | some step => percent step
    | none => held.getD knob
def hop (base : Nat) (_temporary : Nat) : Nat := base
 theorem muted (s : Intent) (h : s.step = 0) : (decision s).audible = false := by
  simp [decision, h]
 theorem channelRestores (base temporary : Nat) : hop base temporary = base := by rfl
 theorem modelControl (s : Intent) : implementation false s = decision s := by
  simp [implementation]
 theorem overrideWins (stored knob step held : Nat) :
    volume false stored knob (some step) (some held) = percent step := by rfl
-- Reference rounding uses an explicit lookup rather than the candidate formula.
def expectedPercent : List Nat := [0,6,13,19,25,31,38,44,50,56,63,69,75,81,88,94,100]
def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut checks := 0
  let mut failures := 0
  for step in List.range 17 do
    checks := checks + 1
    if percent step != expectedPercent[step]! then failures := failures + 1
    for digital in [false,true] do
      for wanted in [false,true] do
        for monitor in [false,true] do
          for tx in [false,true] do
            for modem in [false,true] do
              for sql in [0,1,5,9] do
                for noise in [0,39,40,41,51,52,53,63,64,65,120,255] do
                  let s : Intent := ⟨digital,wanted,monitor,tx,modem,sql,noise,step⟩
                  checks := checks + 1
                  if implementation fault s != decision s then
                    failures := failures + 1
                    if failures == 1 then IO.println s!"counterexample {reprStr s}: unrelated digital call routed"
    for knob in [0,1,20,50,99,100] do
      for held in [none,some 0,some 50,some 100] do
        for override in [none,some 0,some 8,some 16] do
          checks := checks + 1
          let expected := match override with
            | some n => expectedPercent[n]!
            | none => held.getD knob
          if volume false step knob override held != expected then failures := failures + 1
          if volume true step knob override held != expectedPercent[step]! then failures := failures + 1
  IO.println s!"audio-model fault={fault} checks={checks} violations={failures}"
  pure (if failures == 0 then 0 else 1)
