---- MODULE ChanAccess ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Conventional DMR, one selected slot. From dmr_call.c: rx_burst/cc_other, voice_channel_busy, tx_access,
\* tx_start_voice/rx_end, dmr_call_channel_clear, dmr_call_data_tx/data_end, tx_poll, tx_fill/tx_tail_hold,
\* tx_finished. From dmrDataService.c: canTransmit, dmrDataServiceIsBusy, queueTx, ipTick, dmrDataServiceTick.
\* The lower modem's IMPOLITE after a software listen-before-talk decision is not an impolite admission policy.
EXTENDS Integers
CONSTANTS Scenario, Policies, Channels, Losses, FixCc, FixIp, FixTot, FixReply, BreakAdmit, Permit, ReleaseTail
VARIABLES a, ip, v
vars == <<a, ip, v>>

Wait == 3  \* Three 60 ms opportunities, a positive access_wait_ms.
Limit == 10  \* Seconds; room between events, not the 10 ms service scheduling quantum.
Tot == 250  \* 15 s, in selected-slot opportunities of 60 ms.
DataTot == 3  \* A configured data T_TO, shortened for the bounded trace.
Lead == 2   \* Voice bursts queued ahead in this run; C allows up to four inflight.
FirstA == Permit + 4  \* Three LC headers, then burst A.
LastAllowed == Tot + (5 - ((Tot - FirstA) % 6)) + 1

Init ==
  /\ a \in {[policy |-> p, air |-> c, heard |-> c, gap |-> 0, lost |-> FALSE, rx |-> c = "ownVoice",
             voice |-> "idle", ptt |-> FALSE, waited |-> 0,
             data |-> IF Scenario = "data-tot" THEN "tx" ELSE "idle",
             left |-> IF Scenario = "data-tot" THEN 64 ELSE 0, age |-> 0, ask |-> "none",
             grant |-> "none", on |-> "quiet", override |-> FALSE, replyPolled |-> FALSE, allowed |-> ok]
            : p \in Policies, c \in Channels, ok \in (IF Scenario = "access" THEN BOOLEAN ELSE {TRUE})}
  /\ ip \in {[t |-> 0, stage |-> "queued", staged |-> 0, freeAt |-> free]
            : free \in (IF Scenario = "ip" THEN {8, 30} ELSE {8})}
  /\ v = [t |-> 0, ptt |-> TRUE, phase |-> "voice", hit |-> FALSE, tail |-> 0,
          last |-> -1, burst |-> "none", released |-> FALSE]

\* Start with one qualified observation; optionally lose one later burst of that same over, not the whole over.
\* At EndOther there has been a real end and the relevant quiet/fade interval has passed.
Lose == /\ Losses /\ a.air # "quiet" /\ ~a.lost /\ a.voice # "tx" /\ a.data # "tx"
        /\ a' = [a EXCEPT !.lost = TRUE, !.gap = 1]
HearAgain == /\ a.gap = 1 /\ a.voice # "tx" /\ a.data # "tx"
             /\ a' = [a EXCEPT !.gap = 0]
EndOther == /\ a.air # "quiet" /\ a.voice # "tx" /\ a.data # "tx"
            /\ a' = [a EXCEPT !.air = "quiet", !.heard = "quiet", !.rx = FALSE, !.gap = 0]
Press == /\ ~a.ptt
         /\ a' = [a EXCEPT !.ptt = TRUE]
Release == /\ a.ptt
           /\ a' = [a EXCEPT !.ptt = FALSE,
                  !.voice = IF @ \in {"access", "busy"} THEN "idle" ELSE @]
PttRequest == /\ a.ptt /\ a.voice = "idle" /\ a.data # "tx"
              /\ a' = [a EXCEPT !.voice = "access", !.waited = 0]
VoiceBusy ==
  CASE a.policy = "own" -> a.rx \/ (FixCc /\ a.heard = "ownData")
    [] a.policy = "all" -> a.rx \/ (a.heard # "quiet" /\ a.gap < 2)
    [] OTHER -> FALSE
VoicePoll ==
  /\ a.voice = "access"
  /\ IF VoiceBusy /\ ~BreakAdmit
     THEN IF a.waited + 1 = Wait
          THEN a' = [a EXCEPT !.waited = Wait, !.voice = "busy"]
          ELSE a' = [a EXCEPT !.waited = @ + 1]
     ELSE /\ a.data # "tx"
          /\ a' = [a EXCEPT !.voice = "tx", !.rx = FALSE,
                   !.grant = "voice", !.on = a.air, !.override = (a.policy = "impolite" \/ BreakAdmit)]
VoiceDone == /\ a.voice = "tx" /\ ~a.ptt /\ a' = [a EXCEPT !.voice = "idle"]

\* IP uses the service's own-CC LBT, not the voice admit selection. One lost repeat is still within RMO LBT.
\* allowed is canTransmit (channel permission and nonzero own ID); the modem also owns a single TX state.
QueueIp == /\ a.data = "idle" /\ a.allowed
           /\ a' = [a EXCEPT !.data = "pending", !.ask = "ip"]
DataClear == a.heard \notin {"ownVoice", "ownData"} \/ a.gap >= 3
DataGrant(n, bypass) ==
  a' = [a EXCEPT !.data = "tx", !.left = n, !.age = 0, !.grant = a.ask, !.on = a.air,
        !.override = bypass, !.replyPolled = (a.ask = "reply")]
DataStart ==
  /\ a.data = "pending" /\ a.voice = "idle" /\ ~a.ptt /\ a.allowed /\ DataClear
  /\ \E n \in {1, 64} : DataGrant(n, FALSE)
DataTick ==
  /\ a.data = "tx"
  /\ LET expires == Scenario = "data-tot" /\ FixTot /\ a.age + 1 >= DataTot
     IN a' = [a EXCEPT !.age = @ + 1, !.left = IF expires THEN @ ELSE @ - 1,
              !.data = IF expires \/ a.left = 1 THEN "idle" ELSE @,
              !.ask = IF expires \/ a.left = 1 THEN "none" ELSE @]
Access == (Lose \/ HearAgain \/ EndOther \/ Press \/ Release \/ PttRequest \/ VoicePoll \/ VoiceDone
           \/ QueueIp \/ DataStart \/ DataTick) /\ UNCHANGED <<ip, v>>

\* RMO: the last block solicited a link response. The channelClear callback still sees recent activity;
\* keep this separate from genuinely owning the local TX slot, which dmr_call_data_tx also checks.
Reply ==
  /\ a.allowed /\ a.voice = "idle" /\ ~a.ptt /\ ~a.replyPolled
  /\ CASE a.data = "idle" ->
          a' = [a EXCEPT !.air = "quiet", !.data = "pending", !.ask = "reply"]
       [] a.data = "pending" ->
          IF FixReply \/ DataClear THEN DataGrant(1, FixReply)
          ELSE a' = [a EXCEPT !.replyPolled = TRUE]
       [] OTHER -> FALSE
  /\ UNCHANGED <<ip, v>>

\* A previous list owns the service until second 8 (it was queued before the IP request), or stays unavailable. Air remains
\* busy until second 12. ipTick can move the IP request into queueTx, stamping a fresh txPendingSince.
IpPoll ==
  /\ ip.stage \in {"queued", "pending"}
  /\ LET t == ip.t + 1 IN
     ip' = [ip EXCEPT !.t = t,
            !.stage = CASE FixIp /\ t >= Limit -> "failed"
                        [] @ = "queued" /\ t >= ip.freeAt -> "pending"
                        [] @ = "queued" /\ t > Limit -> "failed"
                        [] @ = "pending" /\ t >= 12 -> "sent"
                        [] @ = "pending" /\ t - ip.staged > Limit -> "failed"
                        [] OTHER -> @,
            !.staged = IF ip.stage = "queued" /\ t = ip.freeAt THEN t ELSE @]
  /\ UNCHANGED <<a, v>>

\* Successful starts only. The clock is from PTT. Stock times from keying (after the permit hold) and
\* only sets tot_hit if stop_req is not already set. Tail stays busy for a short tone after release.
\* Model correction aborts the queue immediately on expiry, an allowed alternative to sending a terminator.
VoiceTick ==
  /\ v.phase = "voice"
  /\ LET t == v.t + 1
         held == v.ptt /\ ~(ReleaseTail /\ t >= Tot - 1)
         hit == v.hit \/ (t >= (IF FixTot THEN Tot ELSE Tot + Permit) /\ (FixTot \/ held))
         atA == t + Lead >= FirstA /\ (t + Lead - FirstA) % 6 = 0
         tail == ~held /\ ~hit /\ t < Tot + 6 /\ v.tail < 3
         queueTerm == atA /\ (~held \/ hit) /\ ~tail /\ v.last = -1
         last == IF queueTerm THEN t + Lead ELSE v.last
         done == (FixTot /\ hit) \/ t = last
     IN v' = [v EXCEPT !.t = t, !.ptt = held, !.hit = hit, !.last = last, !.released = ~held,
               !.tail = IF atA /\ tail /\ last = -1 THEN @ + 1 ELSE @,
               !.phase = IF done THEN IF hit /\ held THEN "denied" ELSE "idle" ELSE @,
               !.burst = CASE FixTot /\ hit -> "none"
                            [] t = last -> "term"
                            [] t >= FirstA -> "voice"
                            [] OTHER -> "none"]
  /\ UNCHANGED <<a, ip>>
\* tx_finished denies a held PTT after TOT. Release clears denial; only a fresh press starts a new over.
AfterTot ==
  /\ v.phase \in {"idle", "denied"}
  /\ IF v.ptt THEN v' = [v EXCEPT !.ptt = FALSE, !.phase = "idle", !.burst = "none", !.released = TRUE]
              ELSE v' = [v EXCEPT !.ptt = TRUE, !.phase = "rekey", !.burst = "none"]
  /\ UNCHANGED <<a, ip>>

Next == CASE Scenario = "access" -> Access
          [] Scenario = "ip" -> IpPoll
          [] Scenario = "reply" -> Reply
          [] Scenario = "tot" -> VoiceTick \/ AfterTot
          [] Scenario = "data-tot" -> DataTick /\ UNCHANGED <<ip, v>>
Spec == Init /\ [][Next]_vars /\ (IF Scenario = "access" THEN WF_vars(VoicePoll /\ UNCHANGED <<ip, v>>) ELSE TRUE)

\* TS 102 361-1 5.2.1.6: "shall refrain from transmitting ... while the channel state is CS_Busy".
PoliteVoice == a.grant # "voice" \/
  CASE a.policy = "own" -> a.on \notin {"ownVoice", "ownData"}
    [] a.policy = "all" -> a.on = "quiet"
    [] OTHER -> TRUE

\* TS 102 361-1 5.2.1.6: "subscribers shall be configurable" (including impolite voice and solicited responses).
\* TS 102 361-3 5.3.0/5.4.0: IP "shall use a Polite Type"; 5.4.0 allows an impolite solicited link reply.
AllowedImpolite == a.override => (a.grant = "voice" /\ a.policy = "impolite") \/ a.grant = "reply"
\* TS 102 361-3 5.4.0: in repeater mode the MS "shall send the response with an impolite channel access mechanism".
RepeaterReplyImpolite == a.replyPolled => (a.data = "tx" /\ a.override)
\* TS 102 361-3 5.3.0/5.4.0: IP "shall use a Polite Type". This service uses own-CC LBT.
PoliteIp == a.grant # "ip" \/ a.on \notin {"ownVoice", "ownData"}

\* TS 102 361-1 5.2.2.2.5–6/Figs. 5.34–35: "will deny or queue the transmission if the channel access policy is polite".
\* This invariant checks the firmware's finite voice wait and its busy result (the duration is not an ETSI value).
BusyAtLimit == (a.voice = "access" => a.waited < Wait) /\ (a.voice = "busy" => a.waited = Wait)
AccessResolves == (a.voice = "access") ~> (a.voice # "access")

\* TS 102 361-3 5.3.2/Fig. 5.4: when T_DataTxLmt expires, "it shall abort the data transmission".
\* Allow the end-of-limit sample; by the next poll interval it must no longer be pending or start late.
IpAtLimit == ip.t <= Limit \/ ip.stage = "failed"

\* TS 102 361-2 6.1: set T_TO "whenever the PTT key is pressed"; stop by the "current superframe plus one burst".
VoiceAtTot == v.t < LastAllowed \/ v.burst = "none" \/ (v.t = LastAllowed /\ v.burst = "term")
\* TS 102 361-2 6.1: "may not re-transmit until PTT has been released and pressed again".
TotLockout == ~(v.hit /\ v.ptt /\ v.phase = "idle") /\ (v.phase = "rekey" => v.released)

\* TS 102 361-2 6.1: during data "the MS will stop transmitting immediately" when T_TO expires.
DataAtTot == Scenario # "data-tot" \/ a.age < DataTot \/ a.data # "tx"
\* The longest supported list also fits beneath the model's ordinary 15 s setting when it keeps progressing.
ProgressingDataFits == a.age < Tot
\* TS 102 361-1 5.1.2 and 5.1.3.1/Fig. 5.9 put voice and single-slot data in the selected burst opportunity.
SameSlotExclusive == ~(a.voice = "tx" /\ a.data = "tx")
====
