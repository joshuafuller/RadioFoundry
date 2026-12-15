---- MODULE Silent ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Unrelated traffic is filtered out. For admitted encrypted calls, model
\* the distinction between an open stream and successful voice delivery.
EXTENDS Naturals
CONSTANT Fault
VARIABLES phase, enabled, match, timing, recovered, warning, target
vars == <<phase, enabled, match, timing, recovered, warning, target>>
Init == /\ phase = "header" /\ enabled \in BOOLEAN /\ match \in BOOLEAN
        /\ timing \in {"full", "385", "390", "420", "absent"}
        /\ recovered = FALSE /\ warning = FALSE /\ target = 201
HasPI == timing \in {"full", "385"}
Voice == /\ phase = "header" /\ phase' = "voice"
         /\ recovered' = (HasPI /\ (match \/ Fault = "anyKey"))
         /\ warning' = (~recovered' /\ Fault # "admissionHidesWarning")
         /\ UNCHANGED <<enabled, match, timing, target>>
Finish == /\ phase = "voice" /\ phase' = "ended"
          /\ target' = IF enabled /\ (recovered \/ Fault = "replyOnAdmission") THEN 9 ELSE 201
          /\ UNCHANGED <<enabled, match, timing, recovered, warning>>
Reset == /\ phase = "ended" /\ phase' = "expired" /\ target' = 201
         /\ UNCHANGED <<enabled, match, timing, recovered, warning>>
Next == Voice \/ Finish \/ Reset \/ (phase = "expired" /\ UNCHANGED vars)
Key == recovered => (match /\ HasPI)
MissingKey == (phase = "voice" /\ ~match /\ HasPI) => warning
Reply == target = (IF phase = "ended" /\ enabled /\ recovered THEN 9 ELSE 201)
====
