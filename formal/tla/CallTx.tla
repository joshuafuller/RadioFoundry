---- MODULE CallTx ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Conventional MS voice over on one slot. core/dmr/call/dmr_call.c: tx_start_voice (including tx_begin),
\* tx_fill/tx_put, tx_superframe_lc, tx_inflight, tx_ptt_released, tx_tail_hold, tx_poll, tx_terminate, tx_deny,
\* tx_finished.
\* The modem drains a FIFO at one burst per 60 ms. Burst A owns the whole PDU selected for its B-E; the
\* copy/arm handoff is TxEmbLc's scope. No PI, access/wake-up signaling, or receiver-side burst loss here.
EXTENDS Naturals, Sequences
CONSTANTS
  \* @type: Str;
  Scenario,
  \* @type: Bool;
  Inband,
  \* @type: Bool;
  Losses,
  \* @type: Bool;
  Fixed,
  \* @type: Bool;
  BreakRekey
\* @typeAlias: lc = {tag: Str, body: Str};
\* @typeAlias: burst = {kind: Str, idx: Int, sync: Str, lcss: Str, lc: $lc, burstF: Str};
Headers == 3      \* DMR_CALL_TX_HEADERS (one terminator, DMR_CALL_TX_TERMINATORS)
Ahead == 4        \* DMR_CALL_TX_MAX_INFLIGHT; the HAL queue holds at least eight
TailHolds == 3    \* DMR_CALL_TX_TAIL_HOLDS
\* The model only compares LCs for equality and reads their kind.
Lc(tag, body) == [tag |-> tag, body |-> body]
VoiceLc(n) == Lc("call", IF n = 1 THEN "0/0/0/9997041/91" ELSE "3/0/0/9997041/9997031")
NoLc == Lc("none", "")
\* @type: Seq($lc);
Rotation == IF Inband THEN <<Lc("alias", "1"), Lc("alias", "2"), Lc("GPS", "1")>> ELSE <<>>
\* @type: (Int) => Str;
ExpectedLcss(i) == CASE i = 1 -> "first"
                         [] i \in {2, 3} -> "continuation"
                         [] i = 4 -> "last"
                         [] OTHER -> "single"
VoiceLcss(i) == IF Scenario = "late-bad-lcss" /\ i = 4 THEN "continuation" ELSE ExpectedLcss(i)
\* @type: (Str, Int, Str, Str, $lc, Str) => $burst;
Burst(k, i, sync, lcss, lc, burstF) ==
  [kind |-> k, idx |-> i, sync |-> sync, lcss |-> lcss, lc |-> lc, burstF |-> burstF]
Header(lc) == Burst("H", 0, "data", "single",
                   IF Scenario = "late-bad-header" THEN Lc("alias", "bad") ELSE lc, "none")
Term(lc) == Burst("T", 0, "data", "single",
                 IF Scenario = "late-bad-term" THEN Lc("GPS", "bad") ELSE lc, "none")
Voice(i, lc, burstF) == Burst("V", i, IF i = 0 THEN "voice" ELSE "none", VoiceLcss(i),
                              IF i \in 1..4 THEN lc ELSE NoLc, IF i = 5 THEN burstF ELSE "none")
OverKinds == {"clear", "basic", "aes"}
OverChoices == CASE Scenario = "burst-f-main" -> {"clear"}
                    [] Scenario = "burst-f-fixed" -> OverKinds
                    [] OTHER -> {"clear"}
BurstF(over) == IF over = "aes" THEN "privacy" ELSE IF Fixed THEN "zero" ELSE "chip"
EmptyAir == [h |-> 0, v |-> 0, t |-> 0, header |-> NoLc, frag |-> NoLc,
             last |-> Burst("-", 0, "none", "single", NoLc, "none"), prevInband |-> FALSE,
             inband |-> FALSE, termF |-> FALSE]
NewCall(n, busy, warm, oldEmb, over) ==
  [phase |-> "on", n |-> n, ptt |-> TRUE, stop |-> "", busy |-> busy, warm |-> warm,
   holds |-> 0, due |-> FALSE, limit |-> 0,
   tot |-> FALSE, lateTail |-> FALSE, h |-> Headers, i |-> 0, sf |-> 0, want |-> 0, lc |-> VoiceLc(n),
   emb |-> IF BreakRekey /\ n = 2 THEN oldEmb ELSE VoiceLc(n),
   miss |-> 0, drop |-> FALSE, stalled |-> FALSE, over |-> over]
VARIABLES
  \* @type: {phase: Str, n: Int, ptt: Bool, stop: Str, busy: Bool, warm: Bool, holds: Int,
  \*          due: Bool, limit: Int, tot: Bool, lateTail: Bool, h: Int, i: Int, sf: Int, want: Int,
  \*          lc: $lc, emb: $lc, miss: Int, drop: Bool, stalled: Bool, over: Str};
  c,
  \* @type: Seq($burst);
  q,
  \* @type: {h: Int, v: Int, t: Int, header: $lc, frag: $lc, last: $burst, prevInband: Bool,
  \*          inband: Bool, termF: Bool};
  air
vars == <<c, q, air>>
Init == c = [NewCall(0, FALSE, FALSE, NoLc, "clear") EXCEPT !.phase = "idle", !.ptt = FALSE] /\
        q = <<>> /\ air = EmptyAir

Start == (c.phase = "idle" \/ (Scenario = "control" /\ c.phase = "done" /\ c.n = 1 /\ c.ptt))
         /\ \E busy \in (IF Scenario = "control" THEN BOOLEAN ELSE {Scenario = "tot-tail"}),
               warm \in (IF Scenario = "control" THEN BOOLEAN ELSE {TRUE}), over \in OverChoices :
              c' = NewCall(c.n + 1, busy, warm, c.emb, over) /\ air' = EmptyAir /\ UNCHANGED q

\* Three headers, then A-F at 200, 260, ... ms from tx_start_voice. The 1 s TOT falls between B and C
\* of superframe 3 (980 and 1040 ms). The 30 s TOT falls between E and F of superframe 83 (29960 and 30020 ms).
TotDue == c.phase = "on" /\ Len(q) = Ahead /\ ~c.due /\
          CASE Scenario \in {"tot", "tot-tail"} -> air.v = 14
            [] Scenario = "tot-ahead" -> air.v = 497
            [] OTHER -> FALSE
Expire == TotDue /\
          LET limit == ((air.v + 5) \div 6) * 6
              trim == Scenario = "tot-ahead" /\ Fixed
          IN c' = [c EXCEPT !.due = TRUE, !.limit = limit, !.tot = (c.stop = "" \/ Fixed),
                   !.stop = IF c.stop = "" \/ Fixed THEN "tot" ELSE c.stop, !.i = IF trim THEN 0 ELSE @]
             /\ q' = (IF trim THEN SubSeq(q, 1, limit - air.v) ELSE q) /\ UNCHANGED air
LateScenario == Scenario \in {"late-control", "late-bad-header", "late-bad-lcss",
                              "late-bad-return", "late-bad-rotation", "late-bad-term"}
Bound == IF Scenario = "long" THEN 257 * 6 ELSE IF LateScenario THEN 7 * 6 ELSE 5 * 6
ForcedRelease == c.phase = "on" /\ c.stop = "" /\
                 ((air.v = Bound /\ Scenario # "tot-ahead") \/ (Scenario = "tot-tail" /\ air.v = 13))
Release == c.phase = "on" /\ c.ptt /\ c.h = 0 /\ ~TotDue /\
           (ForcedRelease \/ Scenario = "control") /\
           c' = [c EXCEPT !.ptt = FALSE, !.stop = IF c.stop = "" THEN "ptt" ELSE c.stop]
           /\ UNCHANGED <<q, air>>
TailDone == c.phase = "on" /\ Scenario = "control" /\ c.stop = "ptt" /\ c.busy
            /\ c' = [c EXCEPT !.busy = FALSE] /\ UNCHANGED <<q, air>>
Rekey == c.phase \in {"on", "drain"} /\ Scenario = "control" /\ c.n = 1 /\ ~c.ptt
         /\ c' = [c EXCEPT !.ptt = TRUE] /\ UNCHANGED <<q, air>>

TailAllowed == ~c.tot /\ c.stop = "ptt" /\ c.holds < TailHolds /\ c.busy
HasVoice == air.v > 0 \/ \E j \in DOMAIN q : q[j].kind = "V"
AtEnd == c.stop # "" /\ c.i = 0 /\ ~TailAllowed /\ (~Fixed \/ HasVoice)
\* In the fault-free control also exercise a starved source: tx_fill waits if more than one burst is queued.
CanFill == Len(q) < Ahead /\ (c.h > 0 \/ AtEnd \/ c.warm \/ Len(q) <= 1)
RotationWant(sf) == IF Len(Rotation) > 0 /\ sf % 2 = 1 THEN 1 + ((sf \div 2) % Len(Rotation)) ELSE 0
Want == IF Scenario = "late-bad-return" /\ c.sf = 2 THEN 1
        ELSE IF Scenario = "late-bad-rotation" /\ c.sf = 5 THEN 1
        ELSE RotationWant(c.sf)
Select(w) == IF w = c.want THEN c.emb ELSE IF w = 0 THEN c.lc ELSE Rotation[w]
NextSf == IF Scenario = "long" /\ Fixed THEN (c.sf + 1) % (2 * Len(Rotation))
          ELSE IF c.sf < 255 THEN c.sf + 1 ELSE c.sf
End(dropped) == q' = Append(q, Term(c.lc))
                /\ c' = [c EXCEPT !.phase = "drain", !.drop = dropped] /\ UNCHANGED air
DropDue == c.phase = "on" /\ c.miss = 4 /\ Len(q) = Ahead /\ c.stop = "" /\ c.ptt /\ ~c.drop
Poll == c.phase = "on" /\ ~TotDue /\ ~ForcedRelease /\
        IF DropDue
        THEN IF Fixed THEN c' = [c EXCEPT !.stop = "drop", !.drop = TRUE] /\ UNCHANGED <<q, air>>
             ELSE End(TRUE)
        ELSE /\ CanFill
             /\ IF c.h > 0 THEN q' = Append(q, Header(c.lc)) /\ c' = [c EXCEPT !.h = @ - 1] /\ UNCHANGED air
                ELSE IF AtEnd THEN End(c.drop)
                ELSE LET w == IF c.i = 0 THEN Want ELSE c.want
                         lc == Select(w)
                         tail == c.i = 0 /\ c.stop = "ptt"
                     IN q' = Append(q, Voice(c.i, lc, BurstF(c.over))) /\ UNCHANGED air /\
                        c' = [c EXCEPT !.i = (@ + 1) % 6, !.want = w, !.emb = lc,
                              !.sf = IF c.i = 0 THEN NextSf ELSE @,
                              !.holds = IF tail THEN @ + 1 ELSE @, !.lateTail = @ \/ (tail /\ c.due)]

\* Split RX loses the repeater's outbound bursts while our own slot clock still runs. Four missed
\* intervals of 60 ms model the 240 ms DMR_CALL_TX_DROP_MS (we do not inject a modem rejection mid-over).
LoseRepeater == Scenario = "drop" /\ Losses /\ c.phase = "on" /\ c.stop = "" /\ c.miss = 0
                /\ air.v \in 1..6 /\ Len(q) = Ahead
                /\ c' = [c EXCEPT !.miss = 1] /\ UNCHANGED <<q, air>>
\* @type: ($burst) => {h: Int, v: Int, t: Int, header: $lc, frag: $lc, last: $burst,
\*                      prevInband: Bool, inband: Bool, termF: Bool};
OnAir(b) == [air EXCEPT !.last = b,
             !.termF = IF b.kind = "T" THEN air.last.kind = "V" /\ air.last.idx = 5 ELSE @,
             !.h = IF b.kind = "H" THEN @ + 1 ELSE @,
             !.header = IF b.kind = "H" /\ air.h = 0 THEN b.lc ELSE @,
             !.v = IF b.kind = "V" THEN @ + 1 ELSE @,
             !.t = IF b.kind = "T" THEN @ + 1 ELSE @,
             !.frag = IF b.kind = "V" /\ b.idx = 1 THEN b.lc ELSE @,
             !.prevInband = IF b.kind = "V" /\ b.idx = 4 THEN air.inband ELSE @,
             !.inband = IF b.kind = "V" /\ b.idx = 4 THEN b.lc.tag # "call" ELSE @]
Slot == Len(q) > 0 /\ (c.phase = "drain" \/ (c.phase = "on" /\ ~CanFill))
        /\ ~TotDue /\ ~ForcedRelease /\ ~DropDue
        /\ air' = OnAir(Head(q)) /\ q' = Tail(q)
        /\ c' = IF c.miss \in 1..3 THEN [c EXCEPT !.miss = @ + 1] ELSE c
Finish == c.phase = "drain" /\ q = <<>> /\ c' = [c EXCEPT !.phase = "done"] /\ UNCHANGED <<q, air>>
\* A dead modem cannot drain even one more slot; collapse the 1.5 s without progress into its abort.
Stall == Scenario = "stall" /\ c.phase = "on" /\ air.v > 0 /\ Len(q) = Ahead
         /\ c' = [c EXCEPT !.phase = "done", !.stalled = TRUE] /\ q' = <<>> /\ UNCHANGED air
Progress == Poll \/ Slot \/ Finish
Next == Start \/ Expire \/ Release \/ TailDone \/ Rekey \/ LoseRepeater \/ Stall \/ Progress
        \/ (c.phase = "done" /\ UNCHANGED vars)
\* PTT chatter cannot starve the call poll or a working modem's slots.
Spec == Init /\ [][Next]_vars /\ WF_vars(Next) /\ WF_vars(Progress)

\* TS 102 361-1 5.1.2.2: "The voice message begins with a voice LC header burst".
\* TS 102 361-2 5.2.1.1/5.2.2.1 require the header before voice; three is RadioFoundry's count.
HeaderRun == air.h <= Headers /\
             (air.last.kind = "H" => air.v = 0 /\ air.t = 0) /\
             (air.v + air.t > 0 => air.h = Headers)

\* TS 102 361-1 5.1.2.1: "Burst A ... always contains a voice SYNC pattern"; B-F carry embedded signaling.
VoiceOrder == air.last.kind = "V" =>
  air.last.idx = (air.v - 1) % 6 /\ air.t = 0 /\
  air.last.sync = (IF (air.v - 1) % 6 = 0 THEN "voice" ELSE "none")

\* TS 102 361-1 7.1.3.2 and D.1: inbound burst F is the all-zero Null message. Clause 7.1.3.0
\* permits privacy-related information in its place; an MS never sends the outbound RC filler here.
InboundBurstFNull == air.last.kind = "V" /\ air.last.idx = 5 =>
  /\ air.last.burstF \in {"zero", "privacy"}
  /\ (air.last.burstF = "privacy" => c.over = "aes")

\* TS 102 361-1 5.1.2.3: data SYNC in "the burst immediately following the end of a voice superframe".
\* TS 102 361-2 5.2.1.1/5.2.2.1 and 5.2.1.3.3.6: send the entire last superframe "through voice burst F".
TermAfterF == air.last.kind = "T" => air.v % 6 = 0 /\ air.last.sync = "data"
TermFollowsBurstF == TermAfterF /\ (air.last.kind = "T" => air.termF)

\* TS 102 361-2 5.2.1.1: "then sending the Group Voice Channel User ... LC Message" (5.2.2.1 for individual).
\* One terminator is the firmware contract when the modem can drain; a hard stall is an abort, not an EOT.
TermOnDrain == air.t <= 1 /\ (c.phase = "done" /\ ~c.stalled => air.t = 1 /\ air.last.kind = "T")

\* TS 102 361-2 5.2.1.1/5.2.2.1 use the voice channel user PDU for addressing, late entry and EOT.
\* TS 102 361-1 7.1.3.0: "The LC starts on the first non-SYNC (burst B)"; all four fragments use one SF.
\* TS 102 361-2 5.4.2/5.4.3 permit separate GPS/alias PDUs, not changes to the call's voice LC.
SameCallLc ==
  /\ (c.phase # "idle" => c.lc = VoiceLc(c.n))
  /\ (air.last.kind \in {"H", "T"} => air.last.lc = air.header /\ air.header = VoiceLc(c.n))
  /\ (air.last.kind = "V" =>
        IF air.last.idx \in 1..4
        THEN air.last.lc = air.frag /\
             (air.frag = air.header \/ (air.v > 6 /\ \E i \in 1..Len(Rotation) : air.frag = Rotation[i]))
        ELSE air.last.lc = NoLc)

\* TS 102 361-2 5.2.1.1/5.2.2.1: the header identifies the group or individual voice call.
VoiceHeaderLc == air.last.kind = "H" => air.last.lc = VoiceLc(c.n)

\* TS 102 361-1 7.1.3.0: A and F have LCSS single; one LC spans B-E as first, continuation,
\* continuation, last. That complete LC is what a receiver uses for late entry.
EmbeddedLcLayout == air.last.kind = "V" =>
  /\ air.last.lcss = ExpectedLcss(air.last.idx)
  /\ IF air.last.idx \in 1..4 THEN air.last.lc = air.frag ELSE air.last.lc = NoLc

\* TS 102 361-2 5.2 and 5.4: alias/GPS alternate with voice LC superframes, so a late-entry
\* receiver always gets call addressing in the next superframe.
LateEntryVoiceReturn == air.last.kind = "V" /\ air.last.idx \in 1..4 =>
  LET sf == (air.v - 1) \div 6
  IN sf % 2 = 0 => air.last.lc = VoiceLc(c.n)

\* The intervening embedded PDUs rotate through the alias blocks and GPS in order.
LateEntryInbandRotation == air.last.kind = "V" /\ air.last.idx \in 1..4 =>
  LET sf == (air.v - 1) \div 6
      want == RotationWant(sf)
  IN sf % 2 = 1 /\ Len(Rotation) > 0 => air.last.lc = Rotation[want]

\* TS 102 361-2 5.2.1.1/5.2.2.1: EOT repeats the call's voice-channel-user LC.
TerminatorVoiceLc == air.last.kind = "T" => air.last.lc = VoiceLc(c.n)

\* TS 102 361-2 5.4.1: "max occurrence frequency of inband data during a voice call is 1 every 2 superframes".
InbandRate == ~(air.inband /\ air.prevInband)

\* TS 102 361-2 6.1: "the MS will stop transmitting" at expiry or after the current SF plus one burst.
\* A new tail hold after expiry conflicts with the timer; the cap of three holds on voluntary dekey is local policy.
TailBound == c.holds <= TailHolds /\ ~c.lateTail

\* TS 102 361-2 6.1: stop by "the end of the current superframe plus one burst" (here the LC terminator).
TotAirBound == c.due => air.v <= c.limit

\* TS 102 361-2 5.2.1.3.3.6: after dekey the MS "shall pad out the superframe" and send the terminator.
StopsFinish == (c.phase = "on" /\ c.stop # "" ~> c.phase # "on") /\ (c.phase = "drain" ~> c.phase = "done")
====
