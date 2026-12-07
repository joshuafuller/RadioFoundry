---- MODULE CallTxInduction ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
EXTENDS CallTx, Apalache, FiniteSets

CallSetup ==
  /\ Scenario \in {"control", "drop", "long", "tot", "tot-tail", "tot-ahead", "stall"}
  /\ Inband \in BOOLEAN
  /\ Scenario = "long" => Inband
  /\ Losses \in BOOLEAN
  /\ Fixed = TRUE
  /\ BreakRekey \in BOOLEAN

\* The existing modem lead is four. The counters, unlike the FIFO, are not bounded by Gen.
CallState == c = Gen(1) /\ q = Gen(Ahead) /\ air = Gen(1)

VoiceBefore(i) == Cardinality({j \in DOMAIN q : j < i /\ q[j].kind = "V"})

CallShape ==
  /\ c.phase \in {"idle", "on", "drain", "done"}
  /\ Len(q) <= Ahead
  /\ c.phase \in {"idle", "done"} => q = <<>>
  /\ air.v >= 0
  /\ air.v > 0 => air.last.kind \in {"V", "T"}
  /\ air.last.kind = "V" => air.v > 0 /\ air.last.idx = (air.v - 1) % 6
  /\ air.last.kind = "T" => c.phase \in {"drain", "done"} /\ q = <<>>
  /\ c.phase = "on" /\ c.h > 0 => air.v = 0 /\ (\A j \in DOMAIN q : q[j].kind = "H")
  /\ c.phase = "on" => c.i = (air.v + VoiceBefore(Len(q) + 1)) % 6
  /\ \A j \in DOMAIN q :
       CASE q[j].kind = "H" -> air.v = 0 /\ \A k \in DOMAIN q : k < j => q[k].kind = "H"
         [] q[j].kind = "V" -> q[j].idx = (air.v + VoiceBefore(j)) % 6
         [] q[j].kind = "T" -> /\ c.phase = "drain" /\ j = Len(q) /\ q[j].sync = "data"
                              /\ air.v + VoiceBefore(j) > 0 /\ (air.v + VoiceBefore(j)) % 6 = 0
         [] OTHER -> FALSE

BoundaryInvariant == CallShape /\ TermFollowsBurstF
BoundaryIndInv == CallState /\ BoundaryInvariant

\* While draining, exactly one terminator is either the FIFO's last burst or already on air.
CountInvariant ==
  /\ CallShape
  /\ TermOnDrain
  /\ air.t >= 0
  /\ (air.t = 1) <=> (air.last.kind = "T")
  /\ c.phase = "drain" =>
       IF q = <<>> THEN air.t = 1 ELSE q[Len(q)].kind = "T"

CountIndInv == CallState /\ CountInvariant
====
