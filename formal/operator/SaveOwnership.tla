---- MODULE SaveOwnership ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* A=1, B=4. B is selected at key time. An editor has an explicit record.
\* A valid capture uses that identity. An unavailable selection may safely
\* decline. A completion addresses its job, independent of the receiver.
EXTENDS Integers
CONSTANT Fault
VARIABLES phase, path, at, sample, sel, posted, job, clear, loaded
vars == <<phase,path,at,sample,sel,posted,job,clear,loaded>>
Pane == {1,4}
Editor == path \in {"editA","editB"}
Owner == IF path = "editA" THEN 1 ELSE 4
Init == /\ phase = "sample" /\ sel = 4 /\ at \in Pane
        /\ path \in {"target","power","editA","editB"}
        /\ sample \in IF at = 1 /\ ~Editor THEN {"projected","unavailable"} ELSE {"ready"}
        /\ posted = 0 /\ job = 0 /\ clear = 0 /\ loaded = 0
Post ==
    /\ phase = "sample" /\ phase' = "pending"
    /\ at' \in IF sample = "ready" /\ path = "target" /\ at = 4 THEN Pane ELSE {at}
    /\ posted' = at'
    /\ job' = IF Editor THEN Owner
              ELSE IF sample = "unavailable" THEN (IF Fault = "fallback" THEN at ELSE 0)
              ELSE IF Fault = "resample" /\ at' # at THEN at' ELSE sel
    /\ UNCHANGED <<path,sample,sel,clear,loaded>>
Delay ==
    /\ phase = "pending" /\ phase' = "worker"
    /\ \/ /\ sel' = sel /\ at' \in Pane
       \/ /\ sel' = 1 /\ at' = at
    /\ UNCHANGED <<path,sample,posted,job,clear,loaded>>
Finish ==
    /\ phase = "worker" /\ phase' = "done"
    /\ clear' = IF job = 0 \/ path = "editA" THEN 0
                ELSE IF Fault = "follow" \/ (Fault = "powerSwitch" /\ path = "power" /\ posted = 4)
                     THEN sel ELSE job
    /\ loaded' = IF Fault = "reload" /\ path = "editA" THEN at ELSE job
    /\ UNCHANGED <<path,at,sample,sel,posted,job>>
Next == Post \/ Delay \/ Finish \/ (phase = "done" /\ UNCHANGED vars)
BoundWrite == job = 0 \/ job = Owner
BoundClear == clear = 0 \/ clear = job
Edited == (Editor /\ phase = "done") => loaded = Owner
====
