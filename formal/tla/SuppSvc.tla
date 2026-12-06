---- MODULE SuppSvc ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Conventional DMR, one color code and slot. One transmission is received or lost before the next.
\* dmrDataService.c: signalStart/Transmit/Tick/TxDone/Finish, signalRunning, handleRadioCheck/CSBK,
\*   dmrDataServiceTick (CSBK answer staging and channel-clear gate), emergencyTick/TxDone/Finish/Cancel.
\* dmrData.c: dmrDataRadioCheckKind and dmrDataBuildCSBKAnswer (decoded opcodes and logical addresses).
\* dmr_emergency.c: start, tick, begin_call, heard, set_state, stop.
\* Frames are CRC-valid and decoded. Sequence identities below are observers, never wire fields.
\* The supplied editions standardize CSBK framing and emergency voice options, not these conventional
\* exchanges. Service semantics are from docs/spec/dmr-data.md §4 and dmr-emergency.md §§2–4.
EXTENDS Naturals, Integers, Sequences

CONSTANTS Lane, Loss, Fixed, Broken
VARIABLE s
Us == "us"
Peers == {"A", "B"}
Kinds == {"check", "alert"}
Tries == 3
SignalLanes == {"signal", "stall", "echo"}
Lanes == SignalLanes \cup {"reply", "emergency", "heard"}
ReplyKind(k) == IF k = "check" THEN "check-answer" ELSE "alert-ack"

\* Signal time is in 1.5 s answer windows. The hotspot can retain a response for three windows.
\* Fixed uses that assumed bound, not a generation field: hold off reissuing the same tuple.
\* The echo variant rejects swapped answers, including legitimate ones (radio check uses FID 0 here).
Horizon == 24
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
  /\ s.id < (IF s.lane = "signal" THEN 2 ELSE 1)
  /\ s.t <= Horizon - (Tries + Retention + 7)
  /\ \E peer \in Peers, k \in Kinds :
    /\ ~(Fixed /\ s.lane = "signal" /\ s.id > 0 /\ peer = s.peer /\ k = s.kind /\ s.t < s.lastTx + Retention)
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
  /\ (s.id < 2 \/ s.pending # {} \/ s.phase \in {"wait", "queued"})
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
Matches(r) ==
  /\ r.opcode = ReplyKind(s.kind)
  /\ \/ r.src = s.peer /\ (r.dst = Us \/ Broken)
     \/ ~(Fixed /\ s.lane = "echo") /\ r.src = Us /\ r.dst = s.peer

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

\* First response can be in the TX list, while the second occupies csbkAnswerPending. Incoming
\* requests arrive on successive slots while the RF activity hold still prevents the local reply.
Request(k, from, to) == [kind |-> k, src |-> from, dst |-> to]
Requests == <<Request("check", "B", "A"), Request("alert", "A", Us),
              Request("check", "B", Us), Request("alert", IF Loss THEN "C" ELSE "A", Us)>>
ReplyInit == [lane |-> "reply", rx |-> 0, pending |-> <<>>, tx |-> 0, sent |-> <<>>,
              lastAlert |-> "", recent |-> FALSE, delay |-> FALSE, rings |-> 0]
ReplyRx ==
  /\ s.rx < Len(Requests)
  /\ (IF Loss THEN s.tx # 0 \/ s.pending = <<>> ELSE s.pending = <<>> /\ s.tx = 0)
  /\ LET i == s.rx + 1
         r == Requests[i]
         ours == r.dst = Us
         alert == ours /\ r.kind = "alert"
     IN s' = [s EXCEPT !.rx = i,
        !.pending = IF ours /\ Len(@) < (IF Fixed THEN 2 ELSE 1) THEN Append(@, i) ELSE @,
        !.lastAlert = IF alert THEN r.src ELSE @, !.recent = @ \/ alert,
        !.rings = IF alert /\ (~s.recent \/ r.src # s.lastAlert) THEN @ + 1 ELSE @]
ReplyStage ==
  /\ s.tx = 0 /\ s.pending # <<>>
  /\ s' = [s EXCEPT !.tx = Head(s.pending), !.pending = Tail(s.pending)]
ReplyTx ==
  /\ s.tx # 0 /\ (~Loss \/ s.rx = Len(Requests))
  /\ LET r == Requests[s.tx] IN
     s' = [s EXCEPT !.tx = 0, !.sent = Append(@, Ack(s.tx, r.kind, Us, r.src, 0))]
RingWindowExpires ==
  /\ ~Loss /\ s.recent /\ ~s.delay /\ s.rx < Len(Requests) /\ s.tx = 0 /\ s.pending = <<>>
  /\ s' = [s EXCEPT !.recent = FALSE, !.delay = TRUE]  \* strictly over CALL_ALERT_REPEAT_MS (10 s)
ReplyNext == ReplyRx \/ ReplyStage \/ ReplyTx \/ RingWindowExpires

\* One emergency episode. Queue/TxDone are separate so cancel can happen with a committed list.
\* Each gap represents the 1,000 ms from the preceding completion. No alarm ACK is sent/awaited.
EmInit == [lane |-> "emergency", mode |-> "", state |-> "idle", hot |-> FALSE, emEvent |-> "",
           phase |-> "start", attempts |-> <<>>, left |-> Tries, tx |-> FALSE, t |-> 0,
           failed |-> FALSE, canceled |-> FALSE, ack |-> Loss]
EmCall(mode, hot) == IF mode # "alarm" /\ hot THEN "hot-mic" ELSE "active"
EmStart ==
  /\ s.phase = "start"
  /\ \E mode \in {"alarm", "alarm-call", "call"}, hot \in BOOLEAN, allowed \in BOOLEAN :
    s' = [s EXCEPT !.mode = mode, !.hot = hot,
       !.state = IF ~allowed THEN "failed" ELSE IF mode = "call" THEN EmCall(mode, hot) ELSE "alarm",
       !.phase = IF ~allowed \/ mode = "call" THEN "off" ELSE "ready"]
EmQueue ==
  /\ s.state = "alarm" /\ s.phase = "ready" /\ s.left > 0 /\ ~s.tx
  /\ s' = [s EXCEPT !.phase = "sending", !.tx = TRUE, !.attempts = Append(@, s.t)]
EmDone ==
  /\ s.tx
  /\ IF s.canceled THEN s' = [s EXCEPT !.tx = FALSE]
     ELSE \E ok \in (IF Loss THEN BOOLEAN ELSE {TRUE}) :
       s' = [s EXCEPT !.tx = FALSE, !.left = @ - 1, !.failed = @ \/ ~ok,
          !.phase = IF s.left = 1 THEN "off" ELSE "gap",
          !.emEvent = IF s.left > 1 THEN "" ELSE IF ok /\ ~(Fixed /\ s.failed) THEN "sent" ELSE "failed"]
EmUnavailable ==
  /\ Loss /\ s.state = "alarm" /\ s.phase = "ready"
  /\ s' = [s EXCEPT !.phase = "off", !.failed = TRUE, !.emEvent = "failed"]
EmGap == s.phase = "gap" /\ s' = [s EXCEPT !.phase = "ready", !.t = @ + 1000]
EmHandoff ==
  /\ s.state = "alarm" /\ s.phase = "off"
  /\ s' = [s EXCEPT !.state = EmCall(s.mode, s.hot)]
\* The configured nonzero hot mic timer expires, or the channel stops allowing TX.
EmMicEnds ==
  /\ s.state = "hot-mic" /\ s' = [s EXCEPT !.state = "active"]
EmCancel ==
  /\ s.state \in {"alarm", "active", "hot-mic"}
  /\ s' = [s EXCEPT !.state = "idle", !.phase = "off", !.canceled = TRUE]
EmLateAck == s.ack /\ s.canceled /\ s' = [s EXCEPT !.ack = FALSE]
EmNext == EmStart \/ EmQueue \/ EmDone \/ EmUnavailable \/ EmGap \/ EmHandoff \/ EmMicEnds \/ EmCancel \/ EmLateAck

\* Heard: A's first alarm, B's played emergency voice, then A's repeated alarm. The optional
\* gap is outside the 30 s window. Dismissal clears the banner, not the recent activity.
HeardInit == [lane |-> "heard", rx |-> 0, last |-> "", recent |-> {}, actual |-> 0, expected |-> 0,
              visible |-> FALSE, expired |-> FALSE]
HeardRx ==
  /\ s.rx < 3
  /\ LET src == IF Loss /\ s.rx = 1 THEN "B" ELSE "A"
         duplicate == src \in s.recent
         suppress == duplicate /\ (Fixed \/ src = s.last)
     IN s' = [s EXCEPT !.rx = @ + 1, !.last = src, !.recent = @ \cup {src},
           !.actual = IF suppress THEN @ ELSE @ + 1, !.expected = IF duplicate THEN @ ELSE @ + 1,
           !.visible = @ \/ ~suppress]
HeardDismiss == s.visible /\ s' = [s EXCEPT !.visible = FALSE]
HeardExpire ==
  /\ ~s.expired /\ s.rx \in {1, 2}
  /\ s' = [s EXCEPT !.recent = {}, !.expired = TRUE]
HeardNext == HeardRx \/ HeardDismiss \/ HeardExpire

Init ==
  \E l \in (IF Lane = "all" THEN Lanes ELSE {Lane}) :
    s = CASE l \in SignalLanes -> SignalInit(l)
          [] l = "reply" -> ReplyInit
          [] l = "emergency" -> EmInit
          [] l = "heard" -> HeardInit
Next ==
  CASE s.lane \in SignalLanes -> SignalNext
    [] s.lane = "reply" -> ReplyNext
    [] s.lane = "emergency" -> EmNext
    [] s.lane = "heard" -> HeardNext
Spec == Init /\ [][Next]_s /\ WF_s(Next)

\* TS 102 361-1 §7.2.0 note 1: "Source ID and Destination ID"; §9.3.32: "facility set identified by the FID".
\* dmr-data.md §4: "only from the radio we are checking while the check runs". Same attempt or earlier retry is OK.
AckAnswersRequest ==
  (s.lane \in SignalLanes /\ s.phase = "ok") =>
    /\ s.credit.id = s.id /\ s.credit.src = s.peer /\ s.credit.dst = Us /\ s.credit.opcode = ReplyKind(s.kind)

\* TS 102 361-1 §7.2.1: "can be carried in a single data burst". Neither it nor 361-3 §5.4
\* ("Confirmed data DLL bearer service") specifies a CSBK retry budget. dmr-data.md §4: "up to 3 tries".
RetryBound == s.lane \in SignalLanes => s.tries <= Tries
\* dmr-data.md §4: "events CALL_ALERT_ACKED / RADIO_CHECK_OK or ..._FAILED". A permanently
\* RX-only channel is a finite witness after seven 1.5 s windows queued (10.5 s, not an ETSI deadline).
NoQueuedHang ==
  (s.lane = "stall" /\ ~s.canTx /\ s.t >= s.due + 7) => s.phase # "queued"
SignalResolves ==
  (IF s.lane \in SignalLanes THEN s.phase \in {"queued", "wait"} ELSE FALSE)
    ~> (IF s.lane \in SignalLanes THEN s.phase \in {"ok", "fail"} ELSE FALSE)

\* TS 102 361-1 §7.2.0 note 1: "Source ID and Destination ID"; dmr-data.md §4: "Both are answered".
\* Receipt IDs count each received burst (including retries), not unique peer IDs and not ring events.
AddressedReplies ==
  s.lane = "reply" =>
    \A j \in 1..Len(s.sent) :
      LET a == s.sent[j]
          r == Requests[a.id]
      IN /\ r.dst = Us /\ a.src = Us /\ a.dst = r.src /\ a.opcode = ReplyKind(r.kind)
         /\ \A k \in 1..Len(s.sent) : j # k => s.sent[k].id # a.id
EveryReply ==
  (s.lane = "reply" /\ s.rx = Len(Requests) /\ s.pending = <<>> /\ s.tx = 0) =>
    \A i \in 1..Len(Requests) : Requests[i].dst = Us => \E j \in 1..Len(s.sent) : s.sent[j].id = i

\* TS 102 361-2 §7.2.1 table 7.11: "Emergency service". The conventional alarm sequence itself
\* is product policy: dmr-emergency.md §2 "at least ... (1 s) apart"; "FAILED when one couldn't be sent".
EmergencyTries ==
  s.lane = "emergency" =>
    /\ Len(s.attempts) <= Tries
    /\ \A i \in 2..Len(s.attempts) : s.attempts[i] >= s.attempts[i-1] + 1000
    /\ (s.emEvent = "sent" => (s.left = 0 /\ Len(s.attempts) = Tries))
EmergencyReports ==
  (s.lane = "emergency" /\ s.emEvent # "") => ((s.emEvent = "failed") = s.failed)
\* TS 102 361-2 §7.2.1 "Emergency service"; dmr-emergency.md §3: "until dmr_emergency_cancel()".
EmergencyStaysCleared ==
  (s.lane = "emergency" /\ s.canceled) => (s.state = "idle" /\ s.phase = "off")
\* dmr-emergency.md §3: "the alarm, then the emergency call" when configured.
EmergencyResolves ==
  (IF s.lane = "emergency" THEN s.state \in {"alarm", "hot-mic"} ELSE FALSE)
    ~> (IF s.lane = "emergency" THEN s.state \in {"active", "idle"} ELSE FALSE)
\* dmr-emergency.md §3: "the emergency call at once"; "with 0 the user keys it".
EmergencyMode ==
  s.lane = "emergency" => /\ (s.state = "hot-mic" => (s.hot /\ s.mode # "alarm"))
                         /\ (s.mode = "call" => Len(s.attempts) = 0)
\* TS 102 361-2 §7.2.1 "Emergency service"; dmr-emergency.md §4: "within ... (30 s) of its last activity".
OneEmergencyAlert == s.lane = "heard" => s.actual = s.expected
====
