---- MODULE DeferredSave ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* docs/user/09-dmr.md 61-72. Use the existing hold, write, send and
\* ownership predicates unchanged. Initially the receiver and UI agree.
EXTENDS DualWatchState
VARIABLES choice, live, dst
extra == <<choice,live,dst>>
Start == Init /\ kind = "target" /\ choice = 0 /\ live = before /\ dst = 0
Queue == /\ Hold /\ live' = intent /\ UNCHANGED <<choice,dst>>
Choose(ch) ==
  /\ phase \in {"pending","saved"} /\ choice = 0
  /\ sel' = ch /\ owner' = ch /\ at' = ch
  /\ choice' = 888 /\ live' = choice'
  /\ UNCHANGED <<phase,kind,store,before,intent,job,tx,a,b,hz,dst>>
Complete ==
  /\ Write
  /\ live' = IF Fault = "clearNewer" \/ choice = 0 THEN store'[sel] ELSE live
  /\ UNCHANGED <<choice,dst>>
Call == /\ Send /\ dst' = live /\ UNCHANGED <<choice,live>>
Step == (Edit /\ UNCHANGED extra) \/ Queue \/ Complete \/ (\E ch \in Ch: Choose(ch))
        \/ Call \/ (phase = "sent" /\ UNCHANGED <<vars,extra>>)
Latest == phase = "sent" => dst = (IF choice # 0 THEN choice ELSE store[sel])
====
