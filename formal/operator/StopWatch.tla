---- MODULE StopWatch ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* docs/ux/dual-watch.md 16-21, 180-198 and tests/host/radioFeaturesTest.c 2620-2633.
\* Run both receiver phases for the same selected B, stop route and edit.
EXTENDS Naturals
CONSTANT Fault
VARIABLES route, kind, a, b, phase, result
vars == <<route,kind,a,b,phase,result>>
Sides == {"A","B"}
Init ==
  /\ route \in {"keys","link"} /\ kind \in {"monitor","target","power"}
  /\ phase = "watch" /\ result = [s \in Sides |-> 0]
  /\ a = CASE kind = "monitor" -> 1 [] kind = "target" -> 201 [] OTHER -> 2
  /\ b = CASE kind = "monitor" -> 0 [] kind = "target" -> 9 [] OTHER -> 0
OnStop(at) ==
  CASE Fault = "transfer" /\ kind = "monitor" /\ at = "A" -> a
    [] Fault = "discardEarly" /\ kind # "monitor" /\ route = "link" /\ at = "A" -> a
    [] Fault = "discardBoth" /\ kind # "monitor" -> a
    [] OTHER -> b
Stop == /\ phase = "watch" /\ phase' = "stopped"
        /\ result' = [s \in Sides |-> OnStop(s)] /\ UNCHANGED <<route,kind,a,b>>
Next == Stop \/ (phase = "stopped" /\ UNCHANGED vars)
Separate == (phase = "stopped" /\ kind = "monitor") => \A s \in Sides: result[s] = 0
Independent == phase = "stopped" => result["A"] = result["B"]
\* Existing host test's keep-selected policy. Independent also applies to a drop-both policy.
Retain == phase = "stopped" => \A s \in Sides: result[s] = b
====
