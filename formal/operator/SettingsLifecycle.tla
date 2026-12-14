---- MODULE SettingsLifecycle ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* docs/user/17-settings.md lines 11-19,72,80 and docs/spec/dmr-voice.md line 78.
\* One idle radio. Save commits before another action. No channel switch during TX.
EXTENDS Integers
CONSTANT Fault
VARIABLES chosen, mode, own, stored, view, call, pref, latch, cleared, lastTx
vars == <<chosen,mode,own,stored,view,call,pref,latch,cleared,lastTx>>
Times == {0,30,60,180}
Limit(t) == IF own = 0 THEN t ELSE own
Init == /\ mode \in {"DMR","FM"} /\ own \in {0,45}
        /\ chosen = 180 /\ stored = 180 /\ view = Limit(180) /\ call = view /\ lastTx = -1
        /\ pref = FALSE /\ latch = FALSE /\ cleared = FALSE
Change(t) ==
  /\ chosen' = t /\ stored' = IF Fault = "lostInput" THEN stored ELSE t
  /\ view' = IF Fault = "ignoreOverride" THEN t ELSE Limit(stored')
  \* use_settings does not refresh the DMR call config for an isolated TOT change.
  /\ call' = IF Fault = "staleDMR" /\ mode = "DMR" THEN call ELSE view'
  /\ lastTx' = -1
  /\ UNCHANGED <<mode,own,pref,latch,cleared>>
Select(reboot) ==
  /\ view' = Limit(stored) /\ call' = view' /\ lastTx' = -1
  /\ cleared' = FALSE
  /\ latch' = (mode = "DMR" /\ pref /\ ~(reboot /\ Fault = "loseMonitor"))
  /\ UNCHANGED <<chosen,mode,own,stored,pref>>
Enable ==
  /\ mode = "DMR" /\ ~pref
  /\ pref' = TRUE /\ latch' = TRUE /\ cleared' = FALSE
  /\ UNCHANGED <<chosen,mode,own,stored,view,call,lastTx>>
Back ==
  /\ latch /\ latch' = FALSE /\ cleared' = TRUE
  /\ UNCHANGED <<chosen,mode,own,stored,view,call,pref,lastTx>>
Ptt == /\ lastTx' = IF mode = "DMR" THEN call ELSE view
       /\ UNCHANGED <<chosen,mode,own,stored,view,call,pref,latch,cleared>>
Next == (\E t \in Times: Change(t)) \/ Select(FALSE) \/ Select(TRUE) \/ Enable \/ Back \/ Ptt
Timeout == view = Limit(stored) /\ (lastTx = -1 \/ lastTx = Limit(stored))
Monitor == latch = (mode = "DMR" /\ pref /\ ~cleared)
Accepted == stored = chosen
====
