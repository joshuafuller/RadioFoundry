---- MODULE CallRx ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* dmr_call_poll -> handle_event -> rx_burst -> rx_header_lc, rx_lc, rx_late_entry, rx_embedded, rx_end,
\* including cc_known, ts_known and le_reset.
\* Poll/Expired follows elapsed/fade_ms; reply state follows set_reply, reply_window_s, reply_running and effective_target.
\* This is the receive side of hal_dmr_modem_t. The modem reports a complete embedded LC with voice F after B-E
\* (TS 102 361-1 7.1.3.0: "All four bursts of one LC message shall be carried within a single voice superframe.").
\* dmr_call.c does not call dmr_emb_rx_push or dmr_emb_lc_decode_bits. The software reassembler is on the hotspot host
\* path (EmbRx.tla), not this path. No stale chip RAM, undetected bit errors, or out-of-order reports are injected.
EXTENDS Naturals, Sequences
CONSTANTS Scenario, Losses, FixGap, FixDataEnd, BreakAllCall, BreakEarly, BreakAccept, BreakFade, BreakReply
None == <<>>
Alpha == <<9997030, 91, "group">>
Bravo == IF Scenario = "handoff" THEN <<9997031, 91, "group">> ELSE <<9997031, 9997041, "private">>
Charlie == <<9997032, 92, "group">>
Echo == <<9997041, 91, "group">>
HighGroup == <<9997033, 16777200, "group">> \* 0xFFFFF0 is an ordinary ID in the non-partitioned scheme.
AllGroup == <<9997034, 16777215, "group">>
AllUnit == <<9997035, 16777215, "private">>
Burst(k, lc, i) == [kind |-> k, lc |-> lc, idx |-> i]
SF(lc) == [i \in 1..6 |-> Burst("voice", lc, i - 1)]
H(lc) == Burst("header", lc, 0)
T(lc) == Burst("term", lc, 0)
Quiet == Burst("quiet", None, 0)
\* One burst opportunity on the selected slot every 60 ms. Voice headers and the terminator each occupy a burst.
\* "handoff" is one continuous repeater outbound stream, with a new source at the next superframe, not two MS overs.
\* "data" is repeater outbound data sync directly after F, then the rest of an unconfirmed data packet.
\* 361-2 6.1 allows transmit timeout to stop without a terminator. "timeout" takes that branch after F.
Separate == Scenario \in {"normal", "timeout", "fade"}
Air == <<H(Alpha)>> \o SF(Alpha) \o
       CASE Scenario = "handoff" -> SF(Bravo) \o <<T(Bravo)>>
         [] Scenario = "data" -> <<Burst("data head", None, 0)>> \o
                                 [i \in 1..7 |-> Burst("data block", None, 0)]
         [] Scenario = "filter" -> <<T(Alpha), H(Charlie)>> \o SF(Charlie) \o <<T(Charlie), H(Echo)>> \o
                                    SF(Echo) \o <<T(Echo), H(HighGroup)>> \o SF(HighGroup) \o
                                    <<T(HighGroup), H(AllGroup)>> \o SF(AllGroup) \o
                                    <<T(AllGroup), H(AllUnit)>> \o SF(AllUnit) \o
                                    <<T(AllUnit), H(Bravo)>> \o SF(Bravo) \o <<T(Bravo)>>
         [] Scenario = "monitor" -> <<T(Alpha), H(Charlie)>> \o SF(Charlie) \o <<T(Charlie)>>
         [] Scenario = "timeout" -> <<H(Bravo)>> \o SF(Bravo) \o <<T(Bravo)>>
         [] Scenario = "fade" -> <<>>
         [] OTHER -> <<T(Alpha), H(Bravo)>> \o SF(Bravo) \o <<T(Bravo)>>
Fade == 7  \* default 390 ms, first expired sample on this grid is 420 ms (7 same-slot opportunities)
End == Len(Air) + Fade + (IF Scenario = "fade" THEN 4 ELSE 0)
At(n) == IF n \in 1..Len(Air) THEN Air[n] ELSE Quiet
NoLate == [last |-> 0, idx |-> 0, pair |-> FALSE, held |-> None]
NoRx == [lc |-> None, play |-> FALSE, last |-> 0, le |-> NoLate, term |-> None, termAt |-> 0]
NoReply == [target |-> None, until |-> 0]
VARIABLES t, rx, frags, headers, complete, heard, lastVoice, monitor, reply
vars == <<t, rx, frags, headers, complete, heard, lastVoice, monitor, reply>>
Init == t = 0 /\ rx = NoRx /\ frags = {} /\ headers = {} /\ complete = {} /\ heard = FALSE /\
        lastVoice = 0 /\ monitor = FALSE /\ reply = NoReply

Expired(n, since) == IF BreakFade THEN n - since > Fade ELSE n - since >= Fade
ReplyWindow(lc) == IF lc[3] = "private" THEN 3 ELSE 2
ReplyRunning(n, r) == r.target # None /\ (IF BreakReply THEN n <= r.until ELSE n < r.until)
EffectiveTarget(n, r) == IF ReplyRunning(n, r) THEN r.target ELSE Charlie

\* dmr_call.c group_listened/own_echo/rx_accept. Group 91 is selected/listed, 9997041 is this MS,
\* and Echo is the recent repeater copy of this MS's own over. Digital monitor widens addressing, not echo policy.
CurrentEligible(lc, mon) == lc # None /\ lc # Echo /\
  IF lc[3] = "group" THEN mon \/ lc[2] \in {91, 16777215}
  ELSE mon \/ lc[2] \in {9997041, 16777215}
RequiredEligible(lc, mon) == lc # None /\ lc # Echo /\
  IF lc[3] = "group" THEN mon \/ lc[2] \in {91, 16777215}
  ELSE mon \/ lc[2] \in {9997041, 16777215}
FirmwareAccept(lc, mon) == BreakAccept \/ (CurrentEligible(lc, mon) /\
  (~BreakAllCall \/ lc[2] # 16777215))

Close(r) == [r EXCEPT !.lc = None, !.play = FALSE, !.le = NoLate]
Take(r, lc, n) == [r EXCEPT !.lc = lc, !.play = FirmwareAccept(lc, monitor), !.last = n, !.le = NoLate]
Late(r, b, lc, n) ==
    LET prev == IF Expired(n, r.le.last) THEN NoLate ELSE r.le
        follows == prev.last # 0 /\ b.idx = (prev.idx + 1) % 6
        pair == prev.pair \/ follows
        from == IF lc # None THEN lc ELSE IF follows THEN prev.held ELSE None
        valid == from # None /\ (from # r.term \/ n - r.termAt >= Fade)
    IN IF pair /\ valid THEN Take(r, from, n)
       ELSE [r EXCEPT !.le = [last |-> n, idx |-> b.idx, pair |-> pair,
                             held |-> IF valid THEN from ELSE None]]
CloseIfOpen(r) == IF r.lc = None THEN r ELSE Close(r)
Voice(r, b, lc, n) ==
    \* Variant: one missing slot can be a new header (6.1 can omit the old terminator), so re-acquire.
    IF r.lc = None \/ (FixGap /\ n - r.last >= 2)
    THEN Late(CloseIfOpen(r), b, lc, n)
    ELSE IF lc # None /\ lc # r.lc THEN Take(r, lc, n)
    ELSE [r EXCEPT !.last = n]

Deliver(r, b, lc, n) ==
    CASE b.kind = "header" -> Take(r, b.lc, n)
      [] b.kind = "term" -> IF r.lc # None /\ (Separate \/ b.lc = r.lc)
                            THEN [Close(r) EXCEPT !.term = r.lc, !.termAt = n] ELSE r
      [] b.kind = "voice" -> Voice(r, b, lc, n)
      [] OTHER -> IF r.lc = None THEN r
                  ELSE IF FixDataEnd THEN Close(r) ELSE [r EXCEPT !.last = n]
Poll(r, n) ==
    IF r.lc # None /\ Expired(n, r.last) THEN Close(r)
    ELSE IF Expired(n, r.le.last) THEN [r EXCEPT !.le = NoLate] ELSE r

Step(got) ==
    /\ t < End
    /\ LET n == t + 1
           b == At(n)
           voice == b.kind = "voice"
           finished == got /\ voice /\ b.idx = 5 /\ frags = 1..4
           \* Known-answer break: report a full voice LC on B with only its first fragment.
           decoded == IF finished \/ (BreakEarly /\ got /\ voice /\ b.idx = 1) THEN b.lc ELSE None
           \* With 10-25 ms polls, the 390 ms deadline has already been checked at the 420 ms opportunity.
           before == Poll(rx, n)
           after == IF got THEN Deliver(before, b, decoded, n) ELSE before
           closed == rx.lc # None /\ rx.play /\ after.lc = None
       IN /\ t' = n
          /\ heard' = got
          /\ frags' = IF ~voice \/ b.idx \in {0, 5} THEN {}
                       ELSE IF got THEN frags \cup {b.idx} ELSE frags
          /\ headers' = IF got /\ b.kind = "header" THEN headers \cup {b.lc} ELSE headers
          /\ complete' = IF finished THEN complete \cup {b.lc} ELSE complete
          /\ lastVoice' = IF got /\ (voice \/ b.kind = "header") THEN n ELSE lastVoice
          /\ rx' = after
          /\ reply' = IF closed THEN [target |-> rx.lc, until |-> n + ReplyWindow(rx.lc)] ELSE reply
          /\ UNCHANGED monitor

Receive == t < Len(Air) /\ Step(TRUE)
Lose == (t >= Len(Air) \/ Losses) /\ Step(FALSE)
\* dmr_call_configure -> rx_recheck: widening filters starts an already identified RXC_OTHER call.
EnableMonitor ==
    /\ Scenario = "monitor" /\ ~monitor
    /\ monitor' = TRUE
    /\ rx' = IF rx.lc # None /\ ~rx.play /\ FirmwareAccept(rx.lc, TRUE)
             THEN [rx EXCEPT !.play = TRUE] ELSE rx
    /\ UNCHANGED <<t, frags, headers, complete, heard, lastVoice, reply>>
Next == Receive \/ Lose \/ EnableMonitor \/ (t = End /\ UNCHANGED vars)
Spec == Init /\ [][Next]_vars

\* TS 102 361-2 7.1.1.1/7.1.1.2 (tables 7.1/7.2): one PDU carries the LC opcode, destination and source.
WholeLc == rx.lc \in {None, Alpha, Bravo}
\* 361-2 5.2.1.1/5.2.2.1: "The first voice burst is preceded by a Voice LC Header" (group service).
HeaderReplaces == (heard /\ At(t).kind = "header") => rx.lc = At(t).lc
\* 361-2 5.2.1.3.3.7: "The CCL sends an End_of_RX primitive, which mutes the speaker".
MatchingTermEnds == (heard /\ At(t).kind = "term" /\ (Separate \/ At(t).lc \in complete)) =>
                    rx.lc = None
\* 361-2 5.2.1.3.3.5 fig. 5.16: "Receive PDU in 4 bursts"; 5.2.2.1 uses UU_V_Ch_Usr for late entry.
LateEntryEvidence == rx.lc # None => rx.lc \in headers \cup complete
\* 361-2 5.2.1.3.3.9: a new address can come from a "Voice_LC_Header or an Embedded_LC containing a voice call PDU".
\* Apply at the LC report on a continuous outbound handoff, not before the new source can be known.
EmbeddedReplaces == (heard /\ At(t).kind = "voice" /\ At(t).idx = 5 /\ At(t).lc \in complete) =>
                    rx.lc = At(t).lc
\* 361-2 5.2.2.0: "voice service between one individual user and another individual user".
\* On a distinct new over, stale group attribution must not cause playback of the next private call to someone else.
NewOverIdentity == (Separate /\ heard /\ At(t).kind = "voice") => rx.lc \in {None, At(t).lc}
\* 361-1 5.1.2.3: "any general data burst shall work as a terminator message" (outbound data sync after F).
DataEnds == (heard /\ At(t).kind = "data head") => rx.lc = None
\* 361-2 5.2.1.3.3.10: "The CCL ends the call and transitions to the Out_of_Sync state". Fade is local policy,
\* not ETSI call hangtime. Test the configured bound from the last voice or voice header, not from unrelated data.
FadeBound == t - lastVoice >= Fade => rx.lc = None
\* Product reply timer: the heard group/private target wins only strictly before its configured deadline.
ReplyTimer == reply.target = None \/
  (IF t < reply.until THEN EffectiveTarget(t, reply) = reply.target ELSE EffectiveTarget(t, reply) = Charlie)
\* 361-2 5.2.1/5.2.2 addressing: only selected/listed group calls, all calls, and individual calls to this MS play.
OnlyEligiblePlays == ~rx.play \/ RequiredEligible(rx.lc, monitor)
\* 361-1 Annex A: in a non-partitioned system, only 0xFFFFFF addresses every MS.
AddressedPlays == rx.lc = None \/ ~RequiredEligible(rx.lc, monitor) \/ rx.play
\* Product digital-monitor behavior: widening the filter rechecks the current identified call without a retune.
MonitorRechecks == Scenario # "monitor" \/ ~monitor \/ rx.lc = None \/ ~RequiredEligible(rx.lc, TRUE) \/ rx.play
====
