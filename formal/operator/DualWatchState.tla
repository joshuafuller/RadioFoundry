---- MODULE DualWatchState ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* docs/ux/dual-watch.md 1 and 4. Two panes, one receiver, talk back off.
\* The UI's selected channel is 4 (B). Channel 1 (A) can receive during B's save.
EXTENDS Integers
CONSTANT Fault
VARIABLES at, sel, phase, kind, store, before, intent, job, tx, a, b, hz, owner
vars == <<at,sel,phase,kind,store,before,intent,job,tx,a,b,hz,owner>>
Ch == {1,4}
Init == /\ at = 4 /\ sel = 4 /\ phase = "home" /\ a = 1 /\ b = 4 /\ hz = 0
        /\ kind \in {"power","target"} /\ before = IF kind = "power" THEN 2 ELSE 201
        /\ intent = IF kind = "power" THEN 0 ELSE 9
        /\ store = [i \in Ch |-> before] /\ job = 0 /\ tx = -1 /\ owner = 4
Listen == /\ phase \in {"home","editing","pending","saved","zoned"}
          /\ at' = 5-at
          /\ UNCHANGED <<sel,phase,kind,store,before,intent,job,tx,a,b,hz,owner>>
Edit == /\ phase = "home" /\ phase' = "editing"
        /\ UNCHANGED <<at,sel,kind,store,before,intent,job,tx,a,b,hz,owner>>
Hold ==
  /\ phase = "editing" /\ phase' = "pending"
  \* take_channel snapshots the raw radio view before a later request can retune it.
  /\ job' = IF Fault = kind THEN at ELSE sel
  /\ UNCHANGED <<at,sel,kind,store,before,intent,tx,a,b,hz,owner>>
Write ==
  /\ phase = "pending" /\ phase' = "saved"
  /\ store' = [store EXCEPT ![job] = IF kind = "power" /\ job # sel THEN before ELSE intent]
  /\ UNCHANGED <<at,sel,kind,before,intent,job,tx,a,b,hz,owner>>
\* A zone menu tunes the first row, selecting A if that channel was A. The zone key skips A.
Zone(path) ==
  /\ phase = "home" /\ phase' = "zoned"
  /\ owner' = IF path = "menu" THEN 1 ELSE 4
  /\ sel' = IF path = "menu" \/ Fault = "skip" THEN 1 ELSE 4
  /\ b' = CASE path = "key" -> 6 [] path = "third" -> 7 [] path = "vfo" -> 0 [] OTHER -> b
  /\ hz' = IF path = "vfo" /\ Fault # "digits" THEN 146550000 ELSE 0
  /\ UNCHANGED <<at,kind,store,before,intent,job,tx,a>>
Send ==
  /\ phase \in {"zoned","saved"}
  /\ tx' = IF Fault = "wrongPTT" THEN at ELSE sel
  /\ phase' = "sent"
  /\ UNCHANGED <<at,sel,kind,store,before,intent,job,a,b,hz,owner>>
Next == Listen \/ Edit \/ Hold \/ Write \/ (\E path \in {"menu","key","third","vfo"}: Zone(path))
        \/ Send \/ (phase = "sent" /\ UNCHANGED vars)
Ownership == (phase \in {"saved","sent"} /\ job # 0 => store[4] = intent /\ store[1] = before /\ job = 4)
ZoneRule == a = 1 /\ b # a /\ sel = owner /\ (b = 0 => hz = 146550000)
Destination == (phase = "sent" => tx = owner)
====
