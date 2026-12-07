---- MODULE CnfData ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Confirmed data, stop and wait (TS 102 361-3 5.4; TS 102 361-1 9.3.24, table 8.3), our radio sending NMsg messages to
\* one receiver. Any packet or response can be lost; a response can come late (through a hotspot), a packet cannot
\* (one transmission is received or lost before the next goes). Sender rules from the C (core/dmr/dmrDataService.c):
\*   ipStart queues, ipTransmit sends, ipTxDone begins the wait, ipResponse matches the answer, ipRetry resends, and
\*   ipFinish records the result. The bit-exact direct-mode terminator is checked separately by PACKET.
\*   N(S) per peer, stepped after an ACK (nsSet in ipResponse); after a failure (all tries used, ipFinish) it is NOT
\*   stepped unless StepOnFail; a NACK "out of sequence" (type 101, status VI) resyncs N(S) to VI + 1 and counts as a try.
\* Receiver, RxSpec = TRUE: 9.3.24 as written, the receiver other makes' radios run: N(S) = VI is a duplicate (ACKed,
\*   not passed on), N(S) = VI + 1 is the next packet, anything else is refused (NACK out of sequence, status VI).
\* Receiver, RxSpec = FALSE: ours (rxDuplicate): a duplicate needs the same N(S) AND the same data, within 20 s
\*   (Expire lets the window run out) and while the 4-entry peer table still holds the sender (Evict drops it).
\* Properties: a message is passed on at most once; a message we report delivered was passed on.
EXTENDS Naturals, Sequences, CnfResponse
CONSTANTS NMsg, SameText, MaxTries, StepOnFail, RxSpec, Expire, Evict
Data(m) == IF SameText THEN "a" ELSE m
VARIABLES next, ns, st, tries, pkt, resp, rxUsed, vi, rxData, fresh, delivered, result
vars == <<next, ns, st, tries, pkt, resp, rxUsed, vi, rxData, fresh, delivered, result>>
rxv == <<rxUsed, vi, rxData, fresh, delivered>>
None == [id |-> 0, ns |-> 0, data |-> 0]
Init == next = 1 /\ ns = 0 /\ st = "idle" /\ tries = 0 /\ pkt = None /\ resp = {}
        /\ rxUsed = FALSE /\ vi = 0 /\ rxData = 0 /\ fresh = FALSE /\ delivered = <<>> /\ result = [i \in 1..NMsg |-> "none"]
Send == pkt = None /\ pkt' = [id |-> next, ns |-> ns, data |-> Data(next)]
SendNew == st = "idle" /\ next <= NMsg /\ Send /\ st' = "wait" /\ tries' = 1
           /\ UNCHANGED <<next, ns, resp, result>> /\ UNCHANGED rxv
Retry == st = "wait" /\ tries < MaxTries /\ Send /\ tries' = tries + 1
         /\ UNCHANGED <<next, ns, st, resp, result>> /\ UNCHANGED rxv
GiveUp == st = "wait" /\ tries = MaxTries /\ pkt = None /\ st' = "idle" /\ next' = next + 1
          /\ result' = [result EXCEPT ![next] = "fail"] /\ ns' = (IF StepOnFail THEN (ns + 1) % 8 ELSE ns)
          /\ UNCHANGED <<tries, pkt, resp>> /\ UNCHANGED rxv
Pass(p) == rxUsed' = TRUE /\ vi' = p.ns /\ rxData' = p.data /\ fresh' = TRUE /\ delivered' = Append(delivered, p.id)
Receive == pkt # None /\ pkt' = None /\ UNCHANGED <<next, ns, st, tries, result>> /\
  LET p == pkt IN
  IF RxSpec
  THEN (IF rxUsed /\ p.ns = vi
        THEN resp' = resp \cup {[k |-> "ack", n |-> p.ns]} /\ UNCHANGED rxv
        ELSE IF rxUsed /\ p.ns # (vi + 1) % 8
        THEN resp' = resp \cup {[k |-> "nseq", n |-> vi]} /\ UNCHANGED rxv
        ELSE resp' = resp \cup {[k |-> "ack", n |-> p.ns]} /\ Pass(p))
  ELSE (IF rxUsed /\ p.ns = vi /\ p.data = rxData /\ fresh
        THEN resp' = resp \cup {[k |-> "ack", n |-> p.ns]} /\ fresh' = TRUE /\ UNCHANGED <<rxUsed, vi, rxData, delivered>>
        ELSE resp' = resp \cup {[k |-> "ack", n |-> p.ns]} /\ Pass(p))
GetResp == \E r \in resp : resp' = resp \ {r} /\ UNCHANGED <<pkt>> /\ UNCHANGED rxv /\
  IF LinkAck(st, ns, r.k, r.n)
  THEN st' = "idle" /\ ns' = (ns + 1) % 8 /\ result' = [result EXCEPT ![next] = "ok"] /\ next' = next + 1 /\ UNCHANGED tries
  ELSE IF st = "wait" /\ r.k = "nseq"
  THEN ns' = (r.n + 1) % 8 /\ UNCHANGED <<next, st, tries, result>>
  ELSE UNCHANGED <<next, ns, st, tries, result>>
Lose == \/ pkt # None /\ pkt' = None /\ UNCHANGED <<next, ns, st, tries, resp, result>> /\ UNCHANGED rxv
        \/ \E r \in resp : resp' = resp \ {r} /\ UNCHANGED <<next, ns, st, tries, pkt, result>> /\ UNCHANGED rxv
WindowEnds == Expire /\ fresh /\ fresh' = FALSE /\ UNCHANGED <<next, ns, st, tries, pkt, resp, rxUsed, vi, rxData, delivered, result>>
Evicted == Evict /\ rxUsed /\ rxUsed' = FALSE /\ UNCHANGED <<next, ns, st, tries, pkt, resp, vi, rxData, fresh, delivered, result>>
Next == SendNew \/ Retry \/ GiveUp \/ Receive \/ GetResp \/ Lose \/ WindowEnds \/ Evicted
Spec == Init /\ [][Next]_vars
AtMostOnce == \A i, j \in 1..Len(delivered) : i # j => delivered[i] # delivered[j]
OkMeansDelivered == \A m \in 1..NMsg : result[m] = "ok" => \E i \in 1..Len(delivered) : delivered[i] = m
====
