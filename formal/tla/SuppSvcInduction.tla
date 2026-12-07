---- MODULE SuppSvcInduction ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
EXTENDS SuppSvcSignal, Apalache, FiniteSets

SignalSetup ==
  /\ Horizon \in Nat
  /\ SignalCount \in Nat
  /\ OtherCount \in Nat
  /\ Loss \in BOOLEAN
  /\ Fixed = TRUE
  /\ Broken = FALSE

Init == \E lane \in SignalLanes : s = SignalInit(lane)
Next == SignalNext

SignalShape ==
  /\ s.lane \in SignalLanes
  /\ s.phase \in {"idle", "queued", "wait", "ok", "fail"}
  /\ s.echo \in {"none", "received", "sent"}
  /\ s.id >= 0 /\ s.t >= s.lastTx
  /\ s.id = 0 => s.phase = "idle" /\ s.pending = {}
  /\ s.id > 0 => s.peer \in Peers /\ s.kind \in Kinds
  /\ s.phase = "wait" => s.t = s.lastTx /\ s.due = s.t + 1
  /\ s.tries \in 0..Tries
  /\ Cardinality(s.pending) <= s.tries + (IF s.echo = "sent" THEN 1 ELSE 0)
  /\ \A r \in s.pending :
        /\ r.expires > s.t /\ r.expires <= s.lastTx + Retention
        /\ r.id = s.id \/ r.src = Us

SignalInvariant == SignalShape /\ AckAnswersRequest
\* At most one answer per try plus one echo, as checked by SignalShape.
SignalIndInv == s = Gen(Tries + 1) /\ SignalInvariant
====
