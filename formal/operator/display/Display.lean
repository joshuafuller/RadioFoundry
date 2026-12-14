-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
-- Bounded illumination policy, with a deliberately wrong dim-boundary transition.
def validated (v : Int) : Nat := (max 10 (min 100 v)).toNat
def applied (v : Int) : Nat := if 10 ≤ v && v ≤ 100 then v.toNat else 100
def light (fault : Bool) (b dim off idle : Nat) (low : Bool) : Nat :=
  if off != 0 && off*1000 ≤ idle then 0 else
  let p := if dim != 0 && (if fault then dim*1000 < idle else dim*1000 ≤ idle)
    then max 5 (b/5) else b
  if low then min p 30 else p
def intent (b dim off idle : Nat) (low : Bool) : Nat :=
  let phase := if off > 0 && idle ≥ off*1000 then 0
    else if dim > 0 && idle ≥ dim*1000 then max 5 (b/5) else b
  min phase (if low then 30 else 100)
def idleSince (keys radio : Nat) : Nat := min keys radio
def locked (timeout keys : Nat) (tx : Bool) : Bool := timeout != 0 && timeout*1000 ≤ keys && !tx

theorem requestedRetained (b dim off idle : Nat) (low : Bool) :
    (b, light false b dim off idle low).1 = b := by rfl
theorem activityResets (keys : Nat) : idleSince keys 0 = 0 := by simp [idleSince]
theorem invalidApply : applied 0 = 100 := by decide

def main (args : List String) : IO UInt32 := do
  let fault := args.contains "fault"
  let mut checks := 0
  let mut violations := 0
  for raw in [-1,0,3,10,20,30,50,100,101,250] do
    let b := validated raw
    for dim in [0,5,10,30,60,120] do
      for dimOnly in [false,true] do
        let off := if dimOnly then 0 else dim*4
        for keys in [0,1,4999,5000,5001,9999,10000,10001,19999,20000,20001,29999,30000,30001,119999,120000,120001,480000] do
          for radio in [0,4999,5000,20000,30000,120000,480000] do
            for low in [false,true] do
              for tx in [false,true] do
                let idle := idleSince keys radio
                let got := light fault b dim off idle low
                let expected := intent b dim off idle low
                -- Receive wake leaves auto-lock's key-only clock unchanged;
                -- receiver saver has no input into the illumination function.
                checks := checks+1
                if got != expected || b < 10 || b > 100 ||
                    locked 30 keys tx != (keys ≥ 30000 && !tx) then
                  violations := violations+1
  IO.println s!"display-model fault={fault} checks={checks} violations={violations}"
  pure (if violations == 0 then 0 else 1)
