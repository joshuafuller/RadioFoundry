---- MODULE BsOutbound ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* core/dmr/bsOutbound.c: Push, SetShortLc and Next; core/hotspot/hotspotSplit.c:
\* net_burst, tx_feed and tx_poll.  A slot step is one 30 ms outbound opportunity.
EXTENDS Integers, Sequences, FiniteSets
CONSTANTS Scenario, FixDrain, BreakTc, BreakEpoch

Slots == 1..2
Other(s) == 3 - s
Cases == IF Scenario = "all" THEN {"at", "idle", "hang", "slc", "lc", "drop", "epoch", "align"} ELSE {Scenario}
LCSS(i) == CASE i % 4 = 0 -> "first" [] i % 4 = 3 -> "last" [] OTHER -> "cont"
Mask(a) == (IF a[1] THEN 1 ELSE 0) + (IF a[2] THEN 2 ELSE 0)
Abs(a) == IF a >= 0 THEN a ELSE -a
Div0(a, b) == IF a >= 0 THEN a \div b ELSE -((-a) \div b)
Round30(a) == IF a >= 0 THEN (a + 15) \div 30 ELSE -((-a + 15) \div 30)

Burst(k, call, index, emb) == [kind |-> k, call |-> call, index |-> index, emb |-> emb]
Idle == Burst("idle", 0, 0, 0)
Header(c) == Burst("header", c, 0, 0)
Voice(c, i, emb) == Burst("voice", c, i, emb)
Term(c) == Burst("term", c, 0, 0)

VARIABLES case, pc, keyed, stopReq, nextTs, coreQ, driverQ, air, dropped,
          activity, atAuto, n, headerLc, voiceOpen, timedOut, netCache,
          slcCur, slcNew, slcNext, slcPending, slcQueued, switchS, snapshots, epoch, align
vars == <<case, pc, keyed, stopReq, nextTs, coreQ, driverQ, air, dropped,
          activity, atAuto, n, headerLc, voiceOpen, timedOut, netCache,
          slcCur, slcNew, slcNext, slcPending, slcQueued, switchS, snapshots, epoch, align>>
alignVars == <<case, stopReq, nextTs, coreQ, driverQ, air, dropped, activity, atAuto, n,
               headerLc, voiceOpen, timedOut, netCache, slcCur, slcNew, slcNext, slcPending,
               slcQueued, switchS, snapshots, epoch>>

EmptyQ == [s \in Slots |-> <<>>]
FalseSlots == [s \in Slots |-> FALSE]
ZeroSlots == [s \in Slots |-> 0]

Init == /\ case \in Cases /\ pc = 0 /\ keyed = FALSE /\ stopReq = FALSE /\ nextTs = 1
        /\ coreQ = EmptyQ /\ driverQ = EmptyQ /\ air = <<>> /\ dropped = <<>>
        /\ activity = FalseSlots /\ atAuto = FalseSlots /\ n = ZeroSlots
        /\ headerLc = ZeroSlots /\ voiceOpen = FalseSlots /\ timedOut = FalseSlots /\ netCache = ZeroSlots
        /\ slcCur = 0 /\ slcNew = 0 /\ slcNext = 0 /\ slcPending = FALSE /\ slcQueued = FALSE
        /\ switchS = 0 /\ snapshots = {0}
        /\ epoch = [valid |-> FALSE, track |-> 0, avg |-> 0, records |-> <<>>, sets |-> 0]
        /\ align = [base |-> FALSE, phase |-> 7, keyedBeforeBase |-> FALSE, records |-> <<>>]

NextIndex(s) == 2 * n[s] + s - 1
SwitchBoundary ==
  LET s1 == NextIndex(1)
      s2 == NextIndex(2)
      m1 == IF n[1] > 0 THEN s1 - 1 ELSE 0
      m2 == IF n[2] > 0 THEN s2 - 1 ELSE 0
      m == IF m1 > m2 THEN m1 ELSE m2
  IN ((m + 3) \div 4) * 4

\* slc_row first commits a set which both per-slot producers have passed.  A third
\* DMR_SHORTLC received after one producer crossed the switch is queued behind it.
SlcBefore ==
  LET ready == slcPending /\ NextIndex(1) >= switchS /\ NextIndex(2) >= switchS
      cur == IF ready THEN slcNew ELSE slcCur
      pend == IF ready THEN slcQueued ELSE slcPending
      new == IF ready /\ slcQueued THEN slcNext ELSE slcNew
      sw == IF ready /\ slcQueued THEN SwitchBoundary ELSE switchS
  IN [cur |-> cur, pending |-> pend, new |-> new, switch |-> sw,
      queued |-> IF ready THEN FALSE ELSE slcQueued]

NextBurst(s) ==
  IF Len(coreQ[s]) > 0 THEN Head(coreQ[s])
  ELSE IF voiceOpen[s] THEN IF timedOut[s] THEN Term(headerLc[s]) ELSE Voice(headerLc[s], 0, 0)
  ELSE Idle

Entry(s) ==
  LET b == NextBurst(s)
      i == NextIndex(s)
      ss == SlcBefore
      slc == IF ss.pending /\ i >= ss.switch THEN ss.new ELSE ss.cur
      aa == [atAuto EXCEPT ![s] = b.kind # "idle"]
      tc == IF BreakTc THEN Other(s) ELSE s
      lc == IF b.kind = "voice" /\ b.index = 0 THEN IF b.emb # 0 THEN b.emb ELSE headerLc[s] ELSE 0
  IN [slot |-> s, burst |-> b, lc |-> lc, idleInfo |-> IF b.kind = "idle" THEN "D2" ELSE "-",
      dataType |-> IF b.kind = "idle" THEN "idle" ELSE b.kind,
      cach |-> [tc |-> tc, at |-> activity[Other(s)] \/ aa[Other(s)],
                 wantAt |-> activity[Other(s)], lcss |-> LCSS(i), row |-> i % 4,
                 slc |-> slc, index |-> i]]

\* One bsOutboundNext, either handed straight to air by the abstract driver or
\* retained in its per-slot queue.  Header/voice/terminator state changes here,
\* as in the C, when the burst is handed to the modem rather than when it airs.
Produce(s, toDriver) ==
  LET b == NextBurst(s)
      e == Entry(s)
      ss == SlcBefore
      had == Len(coreQ[s]) > 0
  IN /\ keyed
     /\ coreQ' = IF had THEN [coreQ EXCEPT ![s] = Tail(@)] ELSE coreQ
     /\ driverQ' = IF toDriver THEN [driverQ EXCEPT ![s] = Append(@, e)] ELSE driverQ
     /\ air' = IF toDriver THEN air ELSE Append(air, e)
     /\ nextTs' = IF toDriver THEN nextTs ELSE Other(s)
     /\ atAuto' = [atAuto EXCEPT ![s] = b.kind # "idle"]
     /\ n' = [n EXCEPT ![s] = @ + 1]
     /\ headerLc' = IF b.kind = "header" THEN [headerLc EXCEPT ![s] = b.call] ELSE headerLc
     /\ voiceOpen' = IF b.kind \in {"header", "voice"} THEN [voiceOpen EXCEPT ![s] = TRUE]
                       ELSE IF b.kind = "term" THEN [voiceOpen EXCEPT ![s] = FALSE] ELSE voiceOpen
     /\ timedOut' = IF b.kind = "term" THEN [timedOut EXCEPT ![s] = FALSE] ELSE timedOut
     /\ slcCur' = ss.cur /\ slcPending' = ss.pending /\ slcNew' = ss.new
     /\ switchS' = ss.switch /\ slcQueued' = ss.queued
     /\ UNCHANGED <<case, stopReq, keyed, dropped, activity, netCache, slcNext, snapshots, epoch>>

Setup == /\ pc = 0 /\ keyed' = (case # "align") /\ pc' = 1
  /\ coreQ' = (CASE case = "at" -> [coreQ EXCEPT ![1] = <<Header(1)>>]
                  [] case = "hang" -> [coreQ EXCEPT ![1] = <<Header(1), Voice(1, 0, 0)>>]
                  [] case = "drop" -> [coreQ EXCEPT ![1] = <<Header(1), Voice(1, 0, 0), Term(1)>>]
                  [] OTHER -> coreQ)
  /\ activity' = (IF case \in {"at", "hang", "lc", "drop"} THEN [s \in Slots |-> s = 1] ELSE activity)
  /\ netCache' = (IF case = "lc" THEN [netCache EXCEPT ![1] = 2] ELSE netCache)
  /\ epoch' = (IF case = "epoch"
       THEN [valid |-> TRUE, track |-> 0, avg |-> 0, records |-> <<>>, sets |-> 1]
       ELSE epoch)
  /\ UNCHANGED <<case, stopReq, nextTs, driverQ, air, dropped, atAuto, n, headerLc,
                  voiceOpen, timedOut, slcCur, slcNew, slcNext, slcPending, slcQueued, switchS, snapshots>>

AtSteps == case = "at" /\ pc \in 1..2 /\ LET s == pc IN Produce(s, FALSE) /\ pc' = pc + 1

IdleSteps == case = "idle" /\ pc \in 1..8 /\ Produce(nextTs, FALSE) /\ pc' = pc + 1

HangSteps == case = "hang" /\
  CASE pc \in 1..5 -> /\ Produce(nextTs, FALSE) /\ pc' = pc + 1
    [] pc = 6 -> /\ timedOut' = [timedOut EXCEPT ![1] = TRUE] /\ pc' = 7
                  /\ UNCHANGED <<case, keyed, stopReq, nextTs, coreQ, driverQ, air, dropped, activity,
                                  atAuto, n, headerLc, voiceOpen, netCache, slcCur, slcNew, slcNext,
                                  slcPending, slcQueued, switchS, snapshots, epoch>>
    [] pc \in 7..10 -> /\ Produce(nextTs, FALSE) /\ pc' = pc + 1
    [] OTHER -> FALSE

SlcSet(v, nextPc) ==
  /\ activity' = [s \in Slots |-> IF v = 0 THEN FALSE ELSE s = 1]
  /\ pc' = nextPc
  /\ IF slcPending /\ (NextIndex(1) >= switchS \/ NextIndex(2) >= switchS)
        THEN /\ slcNext' = v /\ slcQueued' = TRUE
             /\ UNCHANGED <<slcNew, switchS, slcPending>>
        ELSE /\ slcNew' = v /\ switchS' = SwitchBoundary /\ slcPending' = TRUE
             /\ UNCHANGED <<slcNext, slcQueued>>
  /\ snapshots' = snapshots \cup {v}
  /\ UNCHANGED <<case, keyed, stopReq, nextTs, coreQ, driverQ, air, dropped,
                  atAuto, n, headerLc, voiceOpen, timedOut, netCache, slcCur, epoch>>

\* The activity update starts at index 4.  A Null update arriving after index 4
\* is queued and begins at index 8, so neither four-CACH PDU is mixed.
SlcSteps == case = "slc" /\
  CASE pc \in 1..3 -> /\ Produce(nextTs, FALSE) /\ pc' = pc + 1
    [] pc = 4 -> SlcSet(1, 5)
    [] pc \in 5..6 -> /\ Produce(nextTs, FALSE) /\ pc' = pc + 1
    [] pc = 7 -> SlcSet(0, 8)
    [] pc \in 8..14 -> /\ Produce(nextTs, FALSE) /\ pc' = pc + 1
    [] OTHER -> FALSE

\* hotspotSplit.net_burst clears the previous assembled LC on a new header.
LcSteps == case = "lc" /\
  CASE pc = 1 -> /\ coreQ' = [coreQ EXCEPT ![1] = Append(@, Header(1))]
                   /\ netCache' = [netCache EXCEPT ![1] = 0] /\ pc' = 2
                   /\ UNCHANGED <<case, keyed, stopReq, nextTs, driverQ, air, dropped, activity, atAuto, n,
                                   headerLc, voiceOpen, timedOut, slcCur, slcNew, slcNext, slcPending,
                                   slcQueued, switchS, snapshots, epoch>>
    [] pc = 2 -> /\ coreQ' = [coreQ EXCEPT ![1] = Append(@, Voice(1, 0, netCache[1]))] /\ pc' = 3
                   /\ UNCHANGED <<case, keyed, stopReq, nextTs, driverQ, air, dropped, activity, atAuto, n,
                                   headerLc, voiceOpen, timedOut, netCache, slcCur, slcNew, slcNext,
                                   slcPending, slcQueued, switchS, snapshots, epoch>>
    [] pc = 3 -> /\ Produce(1, FALSE) /\ pc' = 4
    [] pc = 4 -> /\ Produce(2, FALSE) /\ pc' = 5
    [] pc = 5 -> /\ Produce(1, FALSE) /\ pc' = 6
    [] OTHER -> FALSE

DropSteps == case = "drop" /\
  CASE pc \in 1..3 -> /\ Produce(1, TRUE) /\ pc' = pc + 1
    [] pc = 4 -> /\ stopReq' = TRUE /\ pc' = 5
                  /\ UNCHANGED <<case, keyed, nextTs, coreQ, driverQ, air, dropped, activity, atAuto, n,
                                  headerLc, voiceOpen, timedOut, netCache, slcCur, slcNew, slcNext,
                                  slcPending, slcQueued, switchS, snapshots, epoch>>
    [] OTHER -> FALSE

DriverAir == case = "drop" /\ pc = 5 /\ keyed /\ FixDrain /\
  LET s == nextTs
      q == driverQ[s]
      e == IF Len(q) > 0 THEN Head(q)
           ELSE [slot |-> s, burst |-> Idle, lc |-> 0, idleInfo |-> "D2", dataType |-> "idle",
                 cach |-> [tc |-> IF BreakTc THEN Other(s) ELSE s, at |-> activity[Other(s)],
                            wantAt |-> activity[Other(s)],
                            lcss |-> LCSS(Len(air)), row |-> Len(air) % 4, slc |-> 0, index |-> Len(air)]]
  IN /\ Len(driverQ[1]) + Len(driverQ[2]) > 0
     /\ air' = Append(air, e) /\ driverQ' = [driverQ EXCEPT ![s] = IF Len(@) > 0 THEN Tail(@) ELSE @]
     /\ nextTs' = Other(s)
     /\ UNCHANGED <<case, pc, keyed, stopReq, coreQ, dropped, activity, atAuto, n, headerLc,
                     voiceOpen, timedOut, netCache, slcCur, slcNew, slcNext, slcPending,
                     slcQueued, switchS, snapshots, epoch>>

StopPoll == case = "drop" /\ pc = 5 /\ keyed /\ stopReq
  /\ (~FixDrain \/ (Len(driverQ[1]) + Len(driverQ[2]) = 0))
  /\ keyed' = FALSE /\ pc' = 6
  /\ dropped' = dropped \o driverQ[1] \o driverQ[2] /\ driverQ' = EmptyQ
  /\ UNCHANGED <<case, stopReq, nextTs, coreQ, air, activity, atAuto, n, headerLc,
                  voiceOpen, timedOut, netCache, slcCur, slcNew, slcNext, slcPending,
                  slcQueued, switchS, snapshots, epoch>>

\* slotEpochSet/Label/Track/Clear with a 30 ms period. Samples alternate 12 ms after/before their ideal boundary;
\* Label rounds to the nearest slot and Track moves the anchor gradually without changing the slot parity.
EpochSteps == case = "epoch" /\
  CASE pc \in 1..8 ->
    LET dt == 30 * (pc - 1) + (IF pc % 2 = 1 THEN 12 ELSE -12) - epoch.track
        slot == Round30(dt)
        residual == dt - 30 * slot
        avg == epoch.avg + residual - Div0(epoch.avg, 8)
        wanted == epoch.track + Div0(avg, 64)
        nextTrack == IF wanted > 14 THEN 14 ELSE IF wanted < -14 THEN -14 ELSE wanted
        step == nextTrack - epoch.track
        label == IF BreakEpoch THEN IF slot % 2 = 0 THEN 2 ELSE 1
                 ELSE IF slot % 2 = 0 THEN 1 ELSE 2
    IN /\ epoch' = [epoch EXCEPT
                      !.track = nextTrack,
                      !.avg = avg - 8 * step,
                      !.records = Append(@, [slot |-> slot, residual |-> residual, label |-> label])]
       /\ pc' = pc + 1
       /\ UNCHANGED <<case, keyed, stopReq, nextTs, coreQ, driverQ, air, dropped, activity, atAuto, n,
                       headerLc, voiceOpen, timedOut, netCache, slcCur, slcNew, slcNext, slcPending,
                       slcQueued, switchS, snapshots>>
    [] pc = 9 ->
       /\ epoch' = [epoch EXCEPT !.valid = FALSE, !.track = 0, !.avg = 0, !.records = <<>>]
       /\ pc' = 10
       /\ UNCHANGED <<case, keyed, stopReq, nextTs, coreQ, driverQ, air, dropped, activity, atAuto, n,
                       headerLc, voiceOpen, timedOut, netCache, slcCur, slcNew, slcNext, slcPending,
                       slcQueued, switchS, snapshots>>
    [] OTHER -> FALSE

\* hotspotSplit's slot_clock/grid_phase/snap/slew and role transitions choose when scheduled slot counters reach air.
\* The abstract clock must acquire its base before key-up, preserve even=TS1/odd=TS2, and unkey when a role ends.
AlignSteps == case = "align" /\
  CASE pc = 1 ->
       /\ align' = [align EXCEPT !.base = TRUE, !.phase = 0]
       /\ pc' = 2
       /\ UNCHANGED keyed
       /\ UNCHANGED alignVars
    [] pc = 2 ->
       /\ keyed' = TRUE
       /\ align' = [align EXCEPT !.keyedBeforeBase = ~align.base]
       /\ pc' = 3
       /\ UNCHANGED alignVars
    [] pc = 3 ->
       LET counter == 10
           slot == IF BreakEpoch THEN 2 ELSE 1
       IN /\ align' = [align EXCEPT !.records = Append(@, [counter |-> counter, slot |-> slot,
                                                           phase |-> align.phase])]
          /\ pc' = 4
          /\ UNCHANGED keyed
          /\ UNCHANGED alignVars
    [] pc = 4 ->
       /\ keyed' = FALSE
       /\ align' = [align EXCEPT !.base = FALSE, !.phase = 9]
       /\ pc' = 5
       /\ UNCHANGED alignVars
    [] pc = 5 ->
       /\ align' = [align EXCEPT !.base = TRUE, !.phase = 0]
       /\ pc' = 6
       /\ UNCHANGED keyed
       /\ UNCHANGED alignVars
    [] pc = 6 ->
       /\ keyed' = TRUE
       /\ align' = [align EXCEPT !.keyedBeforeBase = @ \/ ~align.base]
       /\ pc' = 7
       /\ UNCHANGED alignVars
    [] pc = 7 ->
       LET counter == 11
           slot == IF BreakEpoch THEN 1 ELSE 2
       IN /\ align' = [align EXCEPT !.records = Append(@, [counter |-> counter, slot |-> slot,
                                                           phase |-> align.phase])]
          /\ pc' = 8
          /\ UNCHANGED keyed
          /\ UNCHANGED alignVars
    [] OTHER -> FALSE

StableDriverAir == DriverAir /\ UNCHANGED align
StableStopPoll == StopPoll /\ UNCHANGED align
LegacyNext == Setup \/ AtSteps \/ IdleSteps \/ HangSteps \/ SlcSteps \/ LcSteps \/ DropSteps \/
              StableDriverAir \/ StableStopPoll \/ EpochSteps
Next == (LegacyNext /\ UNCHANGED align) \/ AlignSteps
Spec == Init /\ [][Next]_vars /\ WF_vars(StableDriverAir) /\ WF_vars(StableStopPoll)

Alternates == \A i \in 2..Len(air) : air[i].slot = Other(air[i - 1].slot)
StartsOnTs1 == Len(air) = 0 \/ air[1].slot = 1
TcLabelsFollowing == \A i \in DOMAIN air : air[i].cach.tc = air[i].slot
AtMatchesAlignedInbound == \A i \in DOMAIN air : air[i].cach.at = air[i].cach.wantAt
IdleIsD2 == \A i \in DOMAIN air : air[i].burst.kind = "idle" =>
                 air[i].dataType = "idle" /\ air[i].idleInfo = "D2"
ContinuousWhileKeyed == \A i \in DOMAIN air : air[i].burst.kind # "gap"

LcssSequence == \A i \in DOMAIN air : air[i].cach.lcss = LCSS(air[i].cach.index)
ShortLcWhole == \A i, j \in DOMAIN air :
  air[i].cach.index \div 4 = air[j].cach.index \div 4 => air[i].cach.slc = air[j].cach.slc
ShortLcIsActivitySnapshot == \A i \in DOMAIN air : air[i].cach.slc \in snapshots

EpochLabels == \A i \in DOMAIN epoch.records :
  epoch.records[i].label = IF epoch.records[i].slot % 2 = 0 THEN 1 ELSE 2
EpochResiduals == \A i \in DOMAIN epoch.records : Abs(epoch.records[i].residual) <= 15
EpochTrackBound == Abs(epoch.track) <= 14
EpochClearPreservesSets == case = "epoch" /\ pc = 10 => ~epoch.valid /\ epoch.sets = 1

AlignBeforeKey == ~align.keyedBeforeBase
AlignedSchedule == \A i \in DOMAIN align.records :
  /\ align.records[i].phase = 0
  /\ align.records[i].slot = IF align.records[i].counter % 2 = 0 THEN 1 ELSE 2
RoleEndUnkeys == case = "align" /\ pc \in 5..6 => ~keyed

HeaderOwnsVoiceLc == \A i \in DOMAIN air :
  air[i].burst.kind = "voice" /\ air[i].burst.emb = 0 => air[i].lc = air[i].burst.call
TerminatorCloses == \A i \in DOMAIN air : air[i].burst.kind = "term" =>
  LET prior == {j \in 1..(i - 1) : air[j].slot = air[i].slot}
  IN \E j \in prior : /\ \A k \in prior : k <= j
                       /\ air[j].burst.kind = "voice"
                       /\ air[i].burst.call = air[j].burst.call

GracefulStopDropsNothing == stopReq => dropped = <<>>
StopEventually == stopReq ~> ~keyed
====
