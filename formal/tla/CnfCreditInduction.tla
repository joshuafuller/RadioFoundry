---- MODULE CnfCreditInduction ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* One arbitrary response is watched. A transmission can replace it or leave it in flight.
\* Other responses are represented by nondeterministic completion or N(S) resynchronization.
\* The corrected sender waits out a response lifetime after its last on-air attempt before a
\* new request. Delays can exceed a retry interval, not that lifetime. IDs are observers.
EXTENDS Naturals, Apalache, CnfResponse
CONSTANTS
  \* @type: Int;
  Lifetime
VARIABLES
  \* @type: {id: Int, ns: Int, st: Str, t: Int, lastTx: Int, credit: Int,
  \*         ack: {origin: Int, seq: Int, expires: Int}};
  d

CreditSetup == Lifetime \in Nat /\ Lifetime > 0
Init == d = [id |-> 0, ns |-> 0, st |-> "idle", t |-> 0, lastTx |-> 0, credit |-> 0,
             ack |-> [origin |-> 0, seq |-> 0, expires |-> 0]]

Start ==
  /\ d.st = "idle"
  /\ d.id = 0 \/ d.t >= d.lastTx + Lifetime
  /\ \E ns \in 0..7 :
       d' = [d EXCEPT !.id = @ + 1, !.ns = ns, !.st = "wait", !.credit = 0]
Attempt ==
  /\ d.st = "wait"
  /\ \E watch \in BOOLEAN :
       d' = [d EXCEPT !.lastTx = d.t,
                      !.ack = IF watch THEN [origin |-> d.id, seq |-> d.ns, expires |-> d.t + Lifetime] ELSE @]
Consume ==
  /\ d.ack.origin > 0 /\ d.t < d.ack.expires
  /\ LET received == IF LinkAck(d.st, d.ns, "ack", d.ack.seq)
                     THEN [d EXCEPT !.st = "idle", !.credit = d.ack.origin]
                     ELSE d
     IN d' = [received EXCEPT !.ack.origin = 0]
Time == d' = [d EXCEPT !.t = @ + 1]
Close == d.st = "wait" /\ d' = [d EXCEPT !.st = "idle"]
Resync == d.st = "wait" /\ \E ns \in 0..7 : d' = [d EXCEPT !.ns = ns]
Next == Start \/ Attempt \/ Consume \/ Time \/ Close \/ Resync

CreditMatchesRequest == d.credit = 0 \/ d.credit = d.id
CreditInvariant ==
  /\ CreditMatchesRequest
  /\ d.id >= 0 /\ d.ns \in 0..7 /\ d.ack.seq \in 0..7
  /\ d.st \in {"wait", "idle"}
  /\ d.st = "wait" => d.id > 0
  /\ d.t >= d.lastTx
  /\ d.ack.expires <= d.lastTx + Lifetime
  /\ d.ack.origin > 0 /\ d.t < d.ack.expires => d.ack.origin = d.id

CreditIndInv == d = Gen(1) /\ CreditInvariant
====
