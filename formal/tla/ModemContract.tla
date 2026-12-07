---- MODULE ModemContract ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* The common hal_dmr_modem contract implemented by the HR_C5000/6000 and HR_C7000 slot engines. Register timing is
\* outside the model. Receive reports, reverse-channel qualification, the receive-tap de-duplication, and the TX
\* queue are the observable driver state. The two tap bursts are valid CC 2 RC commands 4 and 5 whose real 12-byte
\* hard-tap records have the same 32-bit FNV-1a value, 0xa5b8ab42 (formal/probes/modem_rc_tap_collision.c).
EXTENDS FiniteSets, Naturals, Sequences
CONSTANTS FixTapHash, Mutant

Engines == {"6000", "7000"}
RxBursts == {"header", "voice", "term"}
RxKind == [header |-> "header", voice |-> "voice", term |-> "term"]
RxSlot == [header |-> 1, voice |-> 1, term |-> 2]
TapBursts == {"rc4", "rc5"}
TxKinds == {"header", "voice", "data"}
Cap == 2

TapHash(b) == IF FixTapHash THEN b ELSE "a5b8ab42"
Event(ev, kind, source) == [event |-> ev, kind |-> kind, source |-> source]
TxInit == [q |-> <<>>, phase |-> "ours", active |-> TRUE, endReq |-> FALSE, done |-> FALSE,
           last |-> "none", trace |-> <<>>,
           underruns |-> 0, attempts |-> 0, accepted |-> 0, rejected |-> 0, taken |-> 0,
           steps |-> 0, hadAir |-> FALSE, listened |-> FALSE, orderOk |-> TRUE, gapOk |-> TRUE]

VARIABLES pc, rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx
vars == <<pc, rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx>>

Init ==
  /\ pc = 0
  /\ rxSeen = [e \in Engines |-> {}]
  /\ rxOut = [e \in Engines |-> <<>>]
  /\ fSeen = [e \in Engines |-> {}]
  /\ rcOut = [e \in Engines |-> <<>>]
  /\ tapSeen = [e \in Engines |-> {}]
  /\ tapLast = [e \in Engines |-> "none"]
  /\ tapOut = [e \in Engines |-> <<>>]
  /\ tx = [e \in Engines |-> TxInit]

\* A chip report and any duplicate report are handled in one driver step. The HR_C6000's duplicate EMB report is
\* swallowed; the HR_C7000 has one deframe report. In either case the HAL gets one normalized burst.
Receive(b) ==
  /\ b \in RxBursts
  /\ \A e \in Engines : b \notin rxSeen[e]
  /\ rxSeen' = [e \in Engines |-> rxSeen[e] \cup {b}]
  /\ rxOut' = [e \in Engines |-> Append(rxOut[e], [id |-> b, kind |-> RxKind[b], slot |-> RxSlot[b]])]
  /\ pc' = pc + 1
  /\ UNCHANGED <<fSeen, rcOut, tapSeen, tapLast, tapOut, tx>>

\* Burst F is an RC report only for LCSS 00 (single fragment). The known-answer mutant accepts every LCSS.
ReceiveF(lcss) ==
  /\ lcss \in 0..3
  /\ \A e \in Engines : lcss \notin fSeen[e]
  /\ fSeen' = [e \in Engines |-> fSeen[e] \cup {lcss}]
  /\ rcOut' = [e \in Engines |->
       IF lcss = 0 \/ Mutant = "RcLcss" THEN Append(rcOut[e], [from |-> "F", lcss |-> lcss]) ELSE rcOut[e]]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, tapSeen, tapLast, tapOut, tx>>

\* A different valid burst with the same FNV identity is new air traffic, not a stale tap read. The C behavior drops
\* it. Fixed identity compares the complete tap record (represented here by b).
Tap(b) ==
  /\ b \in TapBursts
  /\ \A e \in Engines : b \notin tapSeen[e]
  /\ tapSeen' = [e \in Engines |-> tapSeen[e] \cup {b}]
  /\ tapLast' = [e \in Engines |-> TapHash(b)]
  /\ tapOut' = [e \in Engines |->
       IF TapHash(b) = tapLast[e] THEN tapOut[e] ELSE Append(tapOut[e], b)]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tx>>

QueueOne(d, k) ==
  IF Len(d.q) < Cap
  THEN [d EXCEPT !.q = Append(@, k), !.attempts = @ + 1, !.accepted = @ + 1]
  ELSE [d EXCEPT !.attempts = @ + 1, !.rejected = @ + 1]

Queue(k) ==
  /\ k \in TxKinds
  /\ \A e \in Engines : tx[e].attempts < 8
  /\ tx' = [e \in Engines |-> QueueOne(tx[e], k)]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut>>

Emit(d, kind, source) ==
  LET normal == Append(Append(d.trace, Event("start", kind, source)), Event("air", kind, source))
      mutant == Append(Append(d.trace, Event("air", kind, source)), Event("start", kind, source))
  IN [d EXCEPT
       !.trace = IF Mutant = "AirFirst" THEN mutant ELSE normal,
       !.hadAir = TRUE,
       !.listened = FALSE,
       !.orderOk = @ /\ Mutant # "AirFirst",
       !.gapOk = @ /\ (~d.hadAir \/ d.listened)]

Tick(d) == [d EXCEPT !.trace = Append(@, Event("tick", "none", "clock"))]

OurSlot(d) ==
  IF Len(d.q) > 0
  THEN LET k == Head(d.q) IN
       [Emit(d, k, "queued") EXCEPT !.q = Tail(d.q), !.last = k, !.taken = @ + 1,
                                         !.phase = "listen", !.steps = @ + 1]
  ELSE IF d.endReq
       THEN [d EXCEPT !.active = FALSE, !.done = TRUE, !.steps = @ + 1]
       ELSE IF d.last = "voice"
       THEN [Emit(d, "voice", "silence") EXCEPT !.underruns = @ + 1, !.phase = "listen", !.steps = @ + 1]
       ELSE IF d.last = "header"
            THEN [Emit(d, "header", "repeat") EXCEPT !.underruns = @ + 1, !.phase = "listen", !.steps = @ + 1]
            ELSE [d EXCEPT !.phase = "listen", !.steps = @ + 1]

SlotOne(d) ==
  IF d.phase = "listen"
  THEN [Tick(d) EXCEPT !.phase = "ours", !.listened = @ \/ d.hadAir, !.steps = @ + 1]
  ELSE OurSlot(Tick(d))

Slot ==
  /\ \A e \in Engines : tx[e].active /\ tx[e].steps < 16
  /\ tx' = [e \in Engines |-> SlotOne(tx[e])]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut>>

End ==
  /\ tx' = [e \in Engines |-> [tx[e] EXCEPT !.endReq = TRUE]]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut>>

\* One bounded contract script. It includes each receive kind, non-RC and RC burst F, the real tap collision, header
\* and voice underruns, a full-queue rejection, a data burst, a listen slot between every transmitted burst, and a
\* drain after tx_end. Keeping their order fixed removes irrelevant interleavings; none of the invariants depends on it.
Next == CASE pc = 0 -> Receive("header")
           [] pc = 1 -> Receive("voice")
           [] pc = 2 -> Receive("term")
           [] pc = 3 -> ReceiveF(1)
           [] pc = 4 -> ReceiveF(0)
           [] pc = 5 -> Tap("rc4")
           [] pc = 6 -> Tap("rc5")
           [] pc = 7 -> Queue("header")
           [] pc \in 8..10 -> Slot
           [] pc = 11 -> Queue("voice")
           [] pc \in 12..15 -> Slot
           [] pc = 16 -> Queue("header")
           [] pc = 17 -> Queue("voice")
           [] pc = 18 -> Queue("data")
           [] pc \in 19..22 -> Slot
           [] pc = 23 -> Queue("data")
           [] pc \in 24..25 -> Slot
           [] pc = 26 -> End
           [] pc \in 27..28 -> Slot
           [] OTHER -> FALSE
Spec == Init /\ [][Next]_vars

RxContract == \A e \in Engines :
  /\ Len(rxOut[e]) = Cardinality(rxSeen[e])
  /\ \A i \in DOMAIN rxOut[e] :
       /\ rxOut[e][i].id \in rxSeen[e]
       /\ rxOut[e][i].kind = RxKind[rxOut[e][i].id]
       /\ rxOut[e][i].slot = RxSlot[rxOut[e][i].id]

RcSingleFragment == \A e \in Engines : \A i \in DOMAIN rcOut[e] : rcOut[e][i].lcss = 0
TapNoDuplicate == \A e \in Engines : Len(tapOut[e]) = Cardinality({tapOut[e][i] : i \in DOMAIN tapOut[e]})
TapComplete == \A e \in Engines : {tapOut[e][i] : i \in DOMAIN tapOut[e]} = tapSeen[e]

TxContract == \A e \in Engines :
  /\ Len(tx[e].q) <= Cap
  /\ tx[e].attempts = tx[e].accepted + tx[e].rejected
  /\ tx[e].accepted = Len(tx[e].q) + tx[e].taken
  /\ tx[e].orderOk
  /\ tx[e].gapOk
  /\ Cardinality({i \in DOMAIN tx[e].trace : tx[e].trace[i].event = "tick"}) = tx[e].steps
  /\ \A i \in DOMAIN tx[e].trace : tx[e].trace[i].event = "air" =>
       i > 2 /\ tx[e].trace[i - 1].event = "start" /\ tx[e].trace[i - 2].event = "tick"
  /\ \A i \in DOMAIN tx[e].trace :
       tx[e].trace[i].source = "silence" => tx[e].trace[i].kind = "voice"
  /\ \A i \in DOMAIN tx[e].trace :
       tx[e].trace[i].source = "repeat" => tx[e].trace[i].kind = "header"
  /\ tx[e].done => tx[e].last = "data"

EngineAgreement == tx["6000"] = tx["7000"] /\ rxOut["6000"] = rxOut["7000"]
                   /\ rcOut["6000"] = rcOut["7000"] /\ tapOut["6000"] = tapOut["7000"]
====
