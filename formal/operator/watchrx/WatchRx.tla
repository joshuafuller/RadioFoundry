---- MODULE WatchRx ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* A full call begins on B after an optional B -> A -> B round trip.
\* A has neither the common talkgroup nor the B key. No busy look or reply.
EXTENDS Naturals
CONSTANT Fault
VARIABLES mode, group, monitor, kind, phase, active, admitted, hasPI, frames
inputs == <<mode, group, monitor, kind>>
vars == <<inputs, phase, active, admitted, hasPI, frames>>
Init == /\ mode \in {"single", "selected", "visiting"}
        /\ group \in {"listed", "target", "excluded"}
        /\ monitor \in BOOLEAN
        /\ kind \in {"clear", "full", "short", "lost", "missing", "other"}
        /\ phase = "start" /\ active = "B"
        /\ admitted = FALSE /\ hasPI = FALSE /\ frames = 0
Tune == /\ phase \in {"start", "away"}
        /\ LET leave == phase = "start" /\ mode # "single"
           IN /\ active' = IF leave THEN "A" ELSE "B"
              /\ phase' = IF leave THEN "away" ELSE "header"
        /\ UNCHANGED <<inputs, admitted, hasPI, frames>>
Header == /\ phase = "header" /\ phase' = "privacy"
          /\ LET useB == active = "B" /\ ~(Fault = "followSelection" /\ mode = "visiting")
                 omit == Fault = "ignoreList" /\ mode = "single" /\ kind # "clear"
             IN admitted' = (group = "target" \/ (useB /\ (monitor \/ (group = "listed" /\ ~omit))))
          /\ UNCHANGED <<inputs, active, hasPI, frames>>
PI == /\ phase = "privacy" /\ phase' = "voice"
      /\ hasPI' = (kind # "lost" /\ kind # "clear")
      /\ UNCHANGED <<inputs, active, admitted, frames>>
Voice == /\ phase = "voice" /\ phase' = "done"
         /\ LET match == kind # "missing" /\ (kind # "other" \/ Fault = "anyKey")
                play == admitted /\ (kind = "clear" \/ (hasPI /\ match))
            IN frames' = IF play THEN 18 ELSE 0
         /\ UNCHANGED <<inputs, active, admitted, hasPI>>
Next == Tune \/ Header \/ PI \/ Voice \/ (phase = "done" /\ UNCHANGED vars)
Eligible == monitor \/ group \in {"listed", "target"}
Filter == phase \in {"privacy", "voice", "done"} => admitted = Eligible
Recovery == phase = "done" =>
    frames = (IF Eligible /\ kind \in {"clear", "full", "short"} THEN 18 ELSE 0)
====
