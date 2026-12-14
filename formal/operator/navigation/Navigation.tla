---- MODULE Navigation ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
EXTENDS Naturals
CONSTANT Fault
VARIABLES phase, layout, locked, draft, live, depth, finish
vars == <<phase, layout, locked, draft, live, depth, finish>>
Init == /\ phase = "edit" /\ layout \in {"160x120", "128x64"}
        /\ locked = FALSE /\ draft = 50 /\ live = 100 /\ depth = 3
        /\ finish \in {"confirm", "escape"}
Idle == /\ phase = "edit" /\ phase' = "locked" /\ locked' = TRUE
        /\ UNCHANGED <<layout, draft, live, depth, finish>>
Blocked == /\ phase = "locked" /\ phase' = "blocked"
           /\ draft' = IF Fault = "inputLeaks" THEN 59 ELSE draft
           /\ UNCHANGED <<layout, locked, live, depth, finish>>
Unlock == /\ phase = "blocked" /\ phase' = "unlocked"
          /\ locked' = (Fault = "trapped")
          /\ UNCHANGED <<layout, draft, live, depth, finish>>
Finish == /\ phase = "unlocked" /\ phase' = "done"
          /\ live' = IF finish = "confirm" THEN draft ELSE live
          /\ depth' = 0
          /\ UNCHANGED <<layout, locked, draft, finish>>
Next == Idle \/ Blocked \/ Unlock \/ Finish \/ (phase = "done" /\ UNCHANGED vars)
DraftSafe == draft = 50 /\ (phase # "done" => live = 100)
Accessible == phase \in {"unlocked", "done"} => ~locked
Exit == phase = "done" => depth = 0 /\ live = (IF finish = "confirm" THEN 50 ELSE 100)
====
