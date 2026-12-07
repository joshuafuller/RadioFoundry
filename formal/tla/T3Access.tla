---- MODULE T3Access ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* One MS, one TSCC slot per 60 ms frame. Slot decision first, then one downlink.
\* t3_ms.c: confirm/set_reg, start_access, permitted/ra_slot, t3_ms_slot/sent/poll,
\* on_tscc/on_ack/on_ahoy, registered, finish, on_move and t3_ms_deregister.
\* t3_pdu.c: t3_csbk_build/parse project C_ALOHA, C_RAND, C_ACKD/U, C_AHOY and C_MOVE onto their relevant fields.
\* A queued transmit goes on air immediately here. Only responses to a received request are scheduled.
\* The UDT scenario follows t3_ms.c udt_rx: a new header replaces an incomplete assembly.
EXTENDS Naturals, FiniteSets
CONSTANTS Scenario, Fix, Loss, Break, Limit
VARIABLES f, ms, air, rx, tx, udt
vars == <<f, ms, air, rx, tx, udt>>

NWait(n) == IF n = 14 THEN 15 ELSE IF n = 15 THEN 24 ELSE n
Backoff(b) == <<1, 1, 2, 3, 4, 5, 8, 11, 15, 20, 26, 33, 41, 50, 70, 100>>[b + 1]
MaxTries(emergency) == IF emergency THEN 10 ELSE 6
TC == 167   \* first 60 ms slot decision at or after RadioFoundry's 10 s TRand_TC
Aloha(n, b, mask, match, fn) == [wait |-> n, backoff |-> b, mask |-> mask, match |-> match, fn |-> fn]
Quiet == Aloha(6, 1, 0, TRUE, 0)
Barring == Scenario \in {"blocked", "deadline"}
Advert(n) ==
  CASE Scenario = "blocked" -> Aloha(6, 6, IF n = 1 THEN 24 ELSE 0, n # 1, 0)
    [] Scenario = "deadline" -> Aloha(6, 1, IF n < TC THEN 24 ELSE 0, n >= TC, 0)
    [] Scenario = "retry" -> Aloha(0, 1, 0, TRUE, 0)
    [] Scenario = "hunt" -> Aloha(6, IF n < 5 THEN 1 ELSE 2, 0, TRUE, 0)
    [] OTHER -> Quiet

Pdu(kind, svc, dst, src, at) == [kind |-> kind, svc |-> svc, dst |-> dst, src |-> src, at |-> at]
NoPdu == Pdu("-", "-", "-", "-", 0)
NoChoice == [last |-> 0, draw |-> 0, target |-> 0]
Init ==
  /\ f = 1 /\ air = {} /\ rx = NoPdu /\ tx = "-"
  /\ ms = [site |-> 1, camp |-> FALSE, ad |-> Quiet, service |-> "-", emergency |-> FALSE,
           phase |-> "idle", tries |-> 0, next |-> 0, deadline |-> 0, until |-> 0,
           area |-> 0, reg |-> FALSE, confirmedBy |-> 0, off |-> FALSE, result |-> "-",
           chosen |-> NoChoice, blocked |-> 0, eligible |-> TRUE,
           authSent |-> FALSE, authDue |-> FALSE, credited |-> "-", statusSent |-> FALSE,
           travel |-> 0]
  /\ udt = [phase |-> 0, open |-> FALSE, owner |-> "-", service |-> "-",
             need |-> 0, got |-> {}, delivered |-> FALSE, mixed |-> FALSE]

Registration(s) == s \in {"reg", "dereg"}
ServiceAllowed(s, fn) == fn = 0 \/ Registration(s) \/
                         (IF s = "voice" THEN fn = 1 ELSE fn = 2)
Allowed(m, at) ==
  /\ m.camp /\ at = "free"
  /\ (m.ad.match \/ (m.emergency /\ m.ad.mask < 24))
  /\ (m.emergency \/ ServiceAllowed(m.service, m.ad.fn))
Start(m, svc) ==
  [m EXCEPT !.service = svc, !.phase = "slot", !.tries = 0, !.next = f,
            !.deadline = f + TC, !.result = "pending", !.credited = "-",
            !.eligible = TRUE, !.chosen = NoChoice, !.blocked = 0]
Finish(m, result) == [m EXCEPT !.phase = "idle", !.result = result]
NoAnswer(m) ==
  LET x == Finish(m, "no-answer") IN
  IF Fix = "hunt" /\ m.service = "reg" THEN [x EXCEPT !.camp = FALSE] ELSE x

\* The operator can power off while a status access is waiting. t3_ms_deregister cancels it locally.
\* A real network may still be forwarding that status, so its reply stays in the air schedule.
BeforeSlot(m) ==
  CASE m.camp /\ m.phase = "idle" /\ ~m.reg /\ ~m.off /\ m.result \in {"-", "moved"}
    -> Start(m, "reg")
    [] Scenario = "dereg" /\ m.reg /\ m.phase = "idle" /\ ~m.statusSent -> Start(m, "status")
    [] Scenario = "dereg" /\ m.reg /\ m.service = "status" /\ m.phase = "answer" -> Start(m, "dereg")
    [] OTHER -> m
AT == IF ms.authDue THEN "busy" ELSE "free"

TrySlot(m, draw) ==
  IF Allowed(m, AT) \/ Break THEN
    [m EXCEPT !.phase = "answer", !.tries = @ + 1, !.until = f + NWait(m.ad.wait) + 1,
              !.reg = IF m.service = "reg" \/ (m.service = "dereg" /\ Fix = "clear") THEN FALSE ELSE @,
              !.area = IF m.service = "reg" \/ (m.service = "dereg" /\ Fix = "clear") THEN 0 ELSE @,
              !.eligible = Allowed(m, AT), !.blocked = 0,
              !.statusSent = @ \/ m.service = "status"]
  ELSE [m EXCEPT !.blocked = f, !.next = IF Fix = "blocked" THEN f + draw ELSE @]

\* The C leaves answer state at the first tick after the last response frame.
\* Its backoff counter is draw minus one, but WAIT_SLOT starts at the next tick.
\* The schedule variant can use the first slot after the window when draw = 1.
AfterWindow(m, draw) ==
  LET dst == f + draw - (IF Fix = "retry" THEN 1 ELSE 0)
      choose == [m EXCEPT !.phase = "slot", !.next = dst,
                          !.chosen = [last |-> m.until, draw |-> draw, target |-> dst]]
  IN IF m.tries = MaxTries(m.emergency) THEN NoAnswer(m)
     ELSE IF dst = f THEN TrySlot(choose, draw) ELSE choose
OnSlot(m, draw) ==
  CASE m.authDue -> [m EXCEPT !.authDue = FALSE, !.authSent = TRUE]
    [] m.phase \in {"slot", "answer"} /\ f >= m.deadline /\
       ~(Fix = "deadline" /\ m.phase = "answer" /\ f <= m.until) -> Finish(m, "timeout")
    [] m.phase = "progress" /\ f >= m.deadline -> Finish(m, "timeout")
    [] m.phase = "answer" /\ f > m.until -> AfterWindow(m, draw)
    [] m.phase = "slot" /\ f >= m.next -> TrySlot(m, draw)
    [] OTHER -> m

\* REGI is on the wire for normal registration; the peer's address is on the mirrored status ACK.
\* No hidden transaction ID is available to the corrected receiver.
Matches(m, p) ==
  CASE m.service = "reg" -> p.src = "REGI" /\ p.kind \in {"accept", "wait", "refused", "denied"}
    [] m.service = "dereg" -> p.src = "REGI" /\ p.kind = "accept"
    [] m.service = "status" -> p.src = "peer" /\ p.kind = "status-ok"
    [] OTHER -> FALSE
OnAck(m, p) ==
  IF m.phase \notin {"answer", "progress"} \/ p.dst # "own" \/ (Fix = "reply" /\ ~Matches(m, p))
  THEN m
  ELSE CASE p.kind = "wait" ->
              [m EXCEPT !.phase = "progress", !.deadline = f + TC, !.credited = p.svc]
         [] p.kind \in {"refused", "denied"} ->
              [Finish(m, "refused") EXCEPT !.camp = FALSE, !.credited = p.svc]
         [] m.service = "reg" /\ p.kind = "accept" ->
              [Finish(m, "done") EXCEPT !.reg = TRUE, !.area = m.site, !.confirmedBy = m.site, !.credited = p.svc]
         [] m.service = "reg" -> m
         [] m.service = "dereg" ->
              [Finish(m, "done") EXCEPT !.reg = FALSE, !.off = TRUE, !.credited = p.svc]
         [] OTHER -> [Finish(m, "done") EXCEPT !.credited = p.svc]
OnRx(m, p) ==
  CASE p.kind = "aloha" ->
         [m EXCEPT !.camp = TRUE, !.ad = Advert(f), !.reg = m.area = m.site /\ ~m.off]
    [] p.kind = "move" ->
         [Finish(m, "moved") EXCEPT !.site = 2, !.camp = FALSE, !.travel = f + 3, !.credited = "-"]
    [] p.kind = "challenge" /\ p.dst = "own" /\ m.phase = "answer" ->
         [m EXCEPT !.phase = "progress", !.deadline = f + TC, !.authDue = TRUE, !.credited = p.svc]
    [] p # NoPdu -> OnAck(m, p)
    [] OTHER -> m

\* The loss scenarios lose the request or its answer before another request is sent. No stored uplink.
\* In dereg, the peer has already heard the status. Its mirrored ACK arrives after the dereg request.
Responses(m, sent) ==
  CASE sent = "auth" -> {Pdu("accept", "reg", "own", "REGI", f + 1)}
    [] sent = "status" -> {Pdu("status-ok", "status", "own", "peer", f + 2)}
    [] sent = "dereg" -> {Pdu("accept", "dereg", "own", "REGI", f + 2)}
    [] sent = "reg" /\ Scenario = "control" /\ m.site = 1 ->
         {Pdu("challenge", "reg", "own", "challenge", f + 2)}
    [] sent = "reg" /\ Scenario = "control" /\ m.site = 2 ->
         {Pdu("wait", "reg", "own", "REGI", f + 1), Pdu("accept", "reg", "own", "REGI", f + 3)}
    [] sent = "reg" /\ Scenario \in {"deadline", "dereg"} ->
         {Pdu("accept", "reg", "own", "REGI", f + 2)}
    [] OTHER -> {}
Down(m) ==
  IF Scenario = "control" /\ m.site = 1 /\ m.reg /\ m.phase = "idle"
  THEN Pdu("move", "-", "own", "TSCC", f)
  ELSE IF (m.camp \/ (m.result \in {"-", "moved"} /\ f >= m.travel)) /\ ~m.off
       THEN Pdu("aloha", "-", "-", "TSCC", f) ELSE NoPdu

Frame ==
  /\ f <= Limit
  /\ LET ready == BeforeSlot(ms) IN
     \E draw \in 1..Backoff(ready.ad.backoff) :
       LET sent == OnSlot(ready, draw)
           kind == IF ready.authDue THEN "auth"
                   ELSE IF sent.tries > ready.tries THEN ready.service ELSE "-"
           due == {p \in air : p.at = f}
       IN /\ Cardinality(due) <= 1
          /\ \E p \in IF due = {} THEN {Down(sent)} ELSE due \cup
                                   (IF Loss THEN {NoPdu} ELSE {}) :
               /\ tx' = kind /\ rx' = p
               /\ air' = (air \ due) \cup Responses(ready, kind)
               /\ ms' = OnRx(sent, p)
               /\ f' = f + 1
FrameStep == Frame /\ UNCHANGED udt

UdtNext(u) == /\ udt' = u /\ UNCHANGED <<f, ms, air, rx, tx>>
\* 6.5.1 and 6.6.4: one header owns its consecutive appended blocks. The
\* known-answer break keeps A's first block when B's header replaces A.
UdtStep ==
  /\ Scenario = "udt" /\ udt.phase \in 0..4
  /\ CASE udt.phase = 0 ->
            UdtNext([udt EXCEPT !.phase = 1, !.open = TRUE, !.owner = "A",
                                  !.service = "short", !.need = 2, !.got = {}])
       [] udt.phase = 1 -> UdtNext([udt EXCEPT !.phase = 2, !.got = {"A1"}])
       [] udt.phase = 2 ->
            UdtNext([udt EXCEPT !.phase = 3, !.open = TRUE, !.owner = "B",
                                  !.service = "dgna", !.need = 2,
                                  !.got = IF Break THEN @ ELSE {}])
       [] udt.phase = 3 ->
            LET g == udt.got \cup {"B1"}
            IN UdtNext([udt EXCEPT !.phase = 4, !.got = g,
                                     !.delivered = Cardinality(g) = 2,
                                     !.mixed = @ \/ (Cardinality(g) = 2 /\ "A1" \in g)])
       [] udt.phase = 4 ->
            LET g == udt.got \cup {"B2"}
            IN UdtNext([udt EXCEPT !.phase = 5, !.open = FALSE, !.got = g,
                                     !.delivered = TRUE,
                                     !.mixed = @ \/ "A1" \in g])

Next == (IF Scenario = "udt" THEN UdtStep ELSE FrameStep) \/
        (Scenario # "udt" /\ f > Limit /\ UNCHANGED vars) \/
        (Scenario = "udt" /\ udt.phase = 5 /\ UNCHANGED vars)
Spec == Init /\ [][Next]_vars

\* 6.2.1.1.1-.3: "An MS shall not choose a slot for random access unless ... invited";
\* 6.4.3: "An MS shall not make any attempt at random access until TSCC confirmation has been achieved."
Eligible == tx \in {"reg", "dereg", "status", "voice"} => ms.eligible
\* 6.2.1.1.6: "shall invoke the random backoff procedures" if inhibited by Mask, service, or withdrawn slot.
BlockedBackoff == ms.blocked = 0 \/ ms.next > ms.blocked
\* 6.2.1.1.6, figures 6.6/6.7: "after TDMA frame [B] ... chooses one of the slots 1, 2, 3, 4".
RetryBackoff == ms.chosen.draw = 0 \/ ms.chosen.target = ms.chosen.last + ms.chosen.draw
\* 6.2.1.1.7 and Annex A table A.6: "shall abandon its access attempt if it has sent the maximum permitted number".
RetryLimit == ms.tries <= MaxTries(ms.emergency)
\* 6.2.1.1.7(b): "will complete the Nwait+1 TDMA-frames before abandoning its random access".
FinishWindow == ~(ms.result = "timeout" /\ ms.tries > 0 /\ f - 1 <= ms.until /\ ms.credited = "-")
\* 6.4.4.1.0 and 6.2.1.2: ACK target is "MS individual address"; only an "applicable TSCC response" starts a timer.
\* 6.4.6: "The only valid TSCC response ... shall be C_ACKD(Reason = Reg_Accepted)."
RightResponse == ms.credited = "-" \/ ms.credited = ms.service
\* 6.4.4.1.2: "successful on receipt of ACK(Reason = Reg_Accepted)"; 6.4.3(c): register for the verified SYS_AREA.
ConfirmedArea == (ms.reg => ms.area = ms.confirmedBy) /\
                 (ms.reg /\ ms.camp => ms.area = ms.site)
\* 6.4.6: "Immediately upon sending ... shall discard its current SYS_AREA code".
DeregClearsArea == ms.service # "dereg" \/ ms.tries = 0 \/ ms.area = 0
\* 6.3.3.1(h): "return to hunting procedures" after NRand_NR or TRand_TC during registration.
HuntOnNoAnswer == (ms.service = "reg" /\ ms.result = "no-answer") => ~ms.camp
\* 6.4.4.1.5: the auth response precedes the "final C_ACKD or C_NACKD".
ControlCompletes == f <= Limit \/ (ms.site = 2 /\ ms.reg /\ ms.authSent /\ ms.result = "done")
\* 6.2.1.1.7: bounded loss-case coverage check that the exhausted access reported its result.
ExhaustionReported == f <= Limit \/ (ms.tries = 6 /\ ms.result = "no-answer")
\* 6.4.6: "If the acknowledgement is received, the MS shall complete the switch off or change of network."
DeregCompletes == f <= Limit \/ (ms.off /\ ms.credited = "dereg")
\* 6.5.1.1-.3: an accepted UDT contains only the blocks following its own header.
UdtAssemblyCoherent == ~udt.mixed
====
