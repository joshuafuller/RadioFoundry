---- MODULE SuppSvcSignal ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Outbound conventional signaling lanes shared with SuppSvc.
EXTENDS Integers
CONSTANTS
  \* @type: Int;
  Horizon,
  \* @type: Int;
  SignalCount,
  \* @type: Int;
  OtherCount,
  \* @type: Bool;
  Loss,
  \* @type: Bool;
  Fixed,
  \* @type: Bool;
  Broken
VARIABLES
  \* @typeAlias: ack = {id: Int, opcode: Str, src: Str, dst: Str, expires: Int};
  \* @typeAlias: signal = {lane: Str, phase: Str, id: Int, peer: Str, kind: Str, tries: Int,
  \*                       t: Int, due: Int, lastTx: Int, canTx: Bool, pending: Set($ack),
  \*                       echo: Str, noise: Bool, credit: $ack};
  \* @type: $signal;
  s

Us == "us"
Peers == {"A", "B"}
Kinds == {"check", "alert"}
Tries == 3
SignalLanes == {"signal", "stall", "echo"}
ReplyKind(k) == IF k = "check" THEN "check-answer" ELSE "alert-ack"

\* Signal time is in 1.5 s answer windows. The hotspot can retain a response for three windows.
\* Fixed waits out that lifetime before starting another request. This includes A, B, A reuse.
\* The echo variant rejects swapped answers, including legitimate ones (radio check uses FID 0 here).
Retention == 3
Ack(id, k, from, to, expiry) ==
  [id |-> id, opcode |-> ReplyKind(k), src |-> from, dst |-> to, expires |-> expiry]
NoAck == Ack(0, "check", "", "", 0)
SignalInit(l) ==
  [lane |-> l, phase |-> "idle", id |-> 0, peer |-> "", kind |-> "", tries |-> 0,
   t |-> 0, due |-> 0, lastTx |-> 0, canTx |-> TRUE, pending |-> {},
   echo |-> "none", noise |-> FALSE, credit |-> NoAck]

SignalStart ==
  /\ s.phase \in {"idle", "ok", "fail"} /\ s.canTx
  /\ s.id < (IF s.lane = "signal" THEN SignalCount ELSE OtherCount)
  /\ s.t <= Horizon - (Tries + Retention + 7)
  /\ \E peer \in Peers, k \in Kinds :
    /\ ~(Fixed /\ s.id > 0 /\ s.t < s.lastTx + Retention)
    /\ s' = [s EXCEPT !.phase = "queued", !.id = @ + 1, !.peer = peer, !.kind = k,
                     !.tries = 0, !.credit = NoAck, !.echo = "none"]

\* On a progressing channel collapse queueTx plus TxDone into one outbound opportunity.
\* A lost request cannot produce an ACK. A heard request can, even if its ACK then expires.
SignalTx ==
  /\ s.phase = "queued" /\ s.canTx /\ s.tries < Tries /\ s.t + Retention <= Horizon
  /\ \E heard \in (IF Loss THEN BOOLEAN ELSE {TRUE}) :
    s' = [s EXCEPT !.phase = "wait", !.tries = @ + 1, !.due = s.t + 1, !.lastTx = s.t,
           !.pending = IF heard THEN @ \cup {Ack(s.id, s.kind, s.peer, Us, s.t + Retention)} ELSE @]

SignalTime ==
  /\ s.t < Horizon /\ (s.phase \in {"idle", "ok", "fail"} \/ s.phase = "wait" \/ ~s.canTx)
  /\ (s.id < SignalCount \/ s.pending # {} \/ s.phase \in {"wait", "queued"})
  /\ (Loss \/ \A r \in s.pending : r.id # s.id)
  /\ LET t == s.t + 1 IN
     s' = [s EXCEPT !.t = t, !.pending = {r \in s.pending : r.expires > t},
            !.phase = IF s.phase = "wait" /\ s.due <= t
                      THEN IF s.tries = Tries THEN "fail" ELSE "queued"
                      ELSE IF Fixed /\ s.lane = "stall" /\ ~s.canTx /\ s.phase = "queued" /\ t >= s.due + 7
                           THEN "fail" ELSE @]

ToRxOnly ==
  /\ s.lane = "stall" /\ Loss /\ s.canTx /\ s.phase = "wait" /\ s.tries < Tries
  /\ s' = [s EXCEPT !.canTx = FALSE]

SignalRunning == s.phase = "wait" \/ (s.phase = "queued" /\ s.tries > 0)
\* @type: ($ack) => Bool;
Matches(r) ==
  /\ r.opcode = ReplyKind(s.kind)
  /\ \/ r.src = s.peer /\ (r.dst = Us \/ Broken)
     \/ ~Fixed /\ r.src = Us /\ r.dst = s.peer

\* @type: ($ack) => $signal;
ReceiveAck(r) ==
  IF SignalRunning /\ Matches(r)
  THEN [s EXCEPT !.phase = "ok", !.credit = r]
  ELSE s

SignalRx ==
  \E r \in s.pending :
    LET next == ReceiveAck(r) IN s' = [next EXCEPT !.pending = @ \ {r}]

\* Ordinary response to another radio's request. No forged IDs and no extra local TX.
Overhear ==
  /\ SignalRunning /\ ~s.noise
  /\ LET r == Ack(0, s.kind, s.peer, CHOOSE p \in Peers : p # s.peer, 0)
         next == ReceiveAck(r)
     IN s' = [next EXCEPT !.noise = TRUE]

\* Opposite-direction requests, but not simultaneous transmissions: the peer asks us after our
\* burst, we answer it, and a repeater/hotspot can return our answer.
CrossRequest ==
  /\ s.lane = "echo" /\ Loss /\ s.phase = "wait" /\ s.echo = "none"
  /\ s' = [s EXCEPT !.echo = "received"]
EchoAnswerTx ==
  /\ s.lane = "echo" /\ s.echo = "received" /\ s.phase = "wait"
  /\ s' = [s EXCEPT !.echo = "sent",
                     !.pending = @ \cup {Ack(0, s.kind, Us, s.peer, s.t + Retention)}]

SignalNext ==
  SignalStart \/ SignalTx \/ SignalTime \/ ToRxOnly \/ SignalRx \/ Overhear \/ CrossRequest \/ EchoAnswerTx

\* TS 102 361-1 §7.2.0 note 1: "Source ID and Destination ID"; §9.3.32: "facility set identified by the FID".
\* dmr-data.md §4: "only from the radio we are checking while the check runs". Same attempt or earlier retry is OK.
AckAnswersRequest ==
  (s.lane \in SignalLanes /\ s.phase = "ok") =>
    /\ s.credit.id = s.id /\ s.credit.src = s.peer /\ s.credit.dst = Us /\ s.credit.opcode = ReplyKind(s.kind)

====
