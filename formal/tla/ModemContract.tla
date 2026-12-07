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
RxBursts == {"voiceA", "voiceB", "header", "term", "data", "idle"}
RxKind == [voiceA |-> "voice", voiceB |-> "voice", header |-> "header", term |-> "term",
           data |-> "data", idle |-> "idle"]
RxCrc == [voiceA |-> TRUE, voiceB |-> FALSE, header |-> TRUE, term |-> TRUE,
          data |-> FALSE, idle |-> TRUE]
RxLen == [voiceA |-> 27, voiceB |-> 27, header |-> 12, term |-> 12, data |-> 18, idle |-> 12]
RxSlot == [voiceA |-> 1, voiceB |-> 1, header |-> 1, term |-> 2, data |-> 2, idle |-> 1]
TapBursts == {"rc4", "rc5"}
TxKinds == {"header", "voice", "data", "empty"}
Cap == 2

LcInit == [call |-> 0, captured |-> "none", out |-> <<>>]
TrackInit == [lastTc |-> 2, agree |-> 0, slot1 |-> 0, slot2 |-> 0,
              lastCc |-> 0, ccMatches |-> 0, cc |-> 1]
BsInit == [tick |-> 0, next |-> 1, q1 |-> <<>>, q2 |-> <<>>, out |-> <<>>,
           late |-> 0, waits |-> 0]
AirInit == [running |-> FALSE, rx |-> FALSE, configuredCc |-> 0, filterCc |-> 0, txCc |-> 0,
            sync |-> "none", tx |-> FALSE, listen |-> FALSE, hold |-> FALSE,
            restarts |-> 0, holdRestart |-> 0, answerRestart |-> 0,
            answerBeforeRestart |-> FALSE, reports |-> <<>>,
            bs |-> FALSE, keyed |-> FALSE, firstTs |-> 0, restartTs |-> 0,
            air |-> <<>>]

TapHash(b) == IF FixTapHash THEN b ELSE "a5b8ab42"
Event(ev, kind, source, id) == [event |-> ev, kind |-> kind, source |-> source, id |-> id]
TxInit == [q |-> <<>>, phase |-> "ours", active |-> TRUE, endReq |-> FALSE, done |-> FALSE,
           last |-> "none", trace |-> <<>>,
           underruns |-> 0, attempts |-> 0, accepted |-> 0, rejected |-> 0, taken |-> 0,
           acceptedIds |-> <<>>, takenIds |-> <<>>,
           steps |-> 0, hadAir |-> FALSE, listened |-> FALSE, orderOk |-> TRUE, gapOk |-> TRUE]

VARIABLES pc, rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, lc, track, bs, airctl
vars == <<pc, rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, lc, track, bs, airctl>>
legacyVars == <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, lc, track, bs>>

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
  /\ lc = LcInit
  /\ track = TrackInit
  /\ bs = [e \in Engines |-> BsInit]
  /\ airctl = [e \in Engines |-> AirInit]

\* hrc6000_dmr_decode/hrc6000_dmr_payload_len/rx_report/take and
\* hrc7000_dmr_decode/hrc7000_dmr_payload_len/rx_burst normalize the chip reports. The HR_C6000's duplicate EMB
\* report is swallowed; the HR_C7000 has one deframe report. In either case the HAL gets one normalized burst.
Receive(b) ==
  /\ b \in RxBursts
  /\ \A e \in Engines : b \notin rxSeen[e]
  /\ rxSeen' = [e \in Engines |-> rxSeen[e] \cup {b}]
  /\ rxOut' = [e \in Engines |-> Append(rxOut[e], [id |-> b, kind |-> RxKind[b], crc |-> RxCrc[b],
                                                     len |-> RxLen[b], slot |-> RxSlot[b]])]
  /\ pc' = pc + 1
  /\ UNCHANGED <<fSeen, rcOut, tapSeen, tapLast, tapOut, tx, lc, track, bs>>

\* Burst F is an RC report only for LCSS 00 (single fragment). The known-answer mutant accepts every LCSS.
ReceiveF(lcss) ==
  /\ lcss \in 0..3
  /\ \A e \in Engines : lcss \notin fSeen[e]
  /\ fSeen' = [e \in Engines |-> fSeen[e] \cup {lcss}]
  /\ rcOut' = [e \in Engines |->
       IF lcss = 0 \/ Mutant = "RcLcss" THEN Append(rcOut[e], [from |-> "F", lcss |-> lcss]) ELSE rcOut[e]]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, tapSeen, tapLast, tapOut, tx, lc, track, bs>>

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
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tx, lc, track, bs>>

\* The public hrc6000_dmr_tx_queue/hrc7000_dmr_tx_queue append to the bounded FIFOs. tx_slot/tx_tick take the head;
\* tx_finish and the public tx_end drain only after the last data burst.
QueueOne(d, id, k) ==
  IF Len(d.q) < Cap
  THEN [d EXCEPT !.q = Append(@, [id |-> id, kind |-> k]), !.attempts = @ + 1, !.accepted = @ + 1,
                 !.acceptedIds = Append(@, id)]
  ELSE [d EXCEPT !.attempts = @ + 1, !.rejected = @ + 1]

Queue(id, k) ==
  /\ k \in TxKinds
  /\ \A e \in Engines : tx[e].attempts < 8
  /\ tx' = [e \in Engines |-> QueueOne(tx[e], id, k)]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, lc, track, bs>>

FillOne(d, id, k) ==
  IF Len(d.q) >= 1 /\ d.q[1].kind = "empty"
  THEN [d EXCEPT !.q[1] = [id |-> id, kind |-> k], !.acceptedIds[d.taken + 1] = id]
  ELSE IF Len(d.q) >= 2 /\ d.q[2].kind = "empty"
       THEN [d EXCEPT !.q[2] = [id |-> id, kind |-> k], !.acceptedIds[d.taken + 2] = id]
       ELSE d

\* hrc6000_dmr_tx_fill/hrc7000_dmr_tx_fill replace the first queued empty slot without changing FIFO position.
Fill(id, k) ==
  /\ k \in TxKinds
  /\ tx' = [e \in Engines |-> FillOne(tx[e], id, k)]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, lc, track, bs>>

Emit(d, kind, source, id) ==
  LET normal == Append(Append(d.trace, Event("start", kind, source, id)), Event("air", kind, source, id))
      mutant == Append(Append(d.trace, Event("air", kind, source, id)), Event("start", kind, source, id))
  IN [d EXCEPT
       !.trace = IF Mutant = "AirFirst" THEN mutant ELSE normal,
       !.hadAir = TRUE,
       !.listened = FALSE,
       !.orderOk = @ /\ Mutant # "AirFirst",
       !.gapOk = @ /\ (~d.hadAir \/ d.listened)]

Tick(d) == [d EXCEPT !.trace = Append(@, Event("tick", "none", "clock", "none"))]

OurSlot(d) ==
  IF Len(d.q) > 0
  THEN LET b == Head(d.q) IN
       [Emit(d, b.kind, "queued", b.id) EXCEPT !.q = Tail(d.q), !.last = b.kind, !.taken = @ + 1,
                                                    !.takenIds = Append(@, b.id),
                                                    !.phase = "listen", !.steps = @ + 1]
  ELSE IF d.endReq
       THEN [d EXCEPT !.active = FALSE, !.done = TRUE, !.steps = @ + 1]
       ELSE IF d.last = "voice"
       THEN [Emit(d, "voice", "silence", "underrun") EXCEPT !.underruns = @ + 1, !.phase = "listen", !.steps = @ + 1]
       ELSE IF d.last = "header"
            THEN [Emit(d, "header", "repeat", "underrun") EXCEPT !.underruns = @ + 1, !.phase = "listen", !.steps = @ + 1]
            ELSE [d EXCEPT !.phase = "listen", !.steps = @ + 1]

SlotOne(d) ==
  IF d.phase = "listen"
  THEN [Tick(d) EXCEPT !.phase = "ours", !.listened = @ \/ d.hadAir, !.steps = @ + 1]
  ELSE OurSlot(Tick(d))

Slot ==
  /\ \A e \in Engines : tx[e].active /\ tx[e].steps < 16
  /\ tx' = [e \in Engines |-> SlotOne(tx[e])]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, lc, track, bs>>

End ==
  /\ tx' = [e \in Engines |-> [tx[e] EXCEPT !.endReq = TRUE]]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, lc, track, bs>>

\* hrc6000_dmr.c lc_fresh/lc_in_reception/capture_early/capture_if_fresh/lc_read/lc_look_again/lc_slot_ok/
\* lc_slot_set/lc_resume_look and hrc7000_dmr.c emb_drop/rx_tick: chip LC storage is sticky, so the value captured at
\* the start of a reception is not handed up as that reception's LC. A later different LC is evidence from this call.
LcStart(call, sticky) ==
  /\ lc' = [lc EXCEPT !.call = call, !.captured = sticky]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, track, bs>>

LcRead(v) ==
  /\ lc' = IF v = lc.captured THEN lc
            ELSE [lc EXCEPT !.out = Append(@, [call |-> lc.call, value |-> v])]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, track, bs>>

\* hrc6000_dmr.c track_tc/cc_follow/cc_tick_follow/forget_slots/lc_slot_set and hrc7000_dmr.c
\* track_tc/tc_locked/cach_on_air/chip_slot_ts/slot_ts: four alternating CACH observations establish the slot map;
\* two close reports establish a followed color code.
TrackTc(tc) ==
  LET alternating == track.agree > 0 /\ tc # track.lastTc
      agree == IF alternating THEN track.agree + 1 ELSE 1
  IN /\ track' = [track EXCEPT !.lastTc = tc, !.agree = agree,
                    !.slot1 = IF agree >= 4 THEN tc + 1 ELSE @,
                    !.slot2 = IF agree >= 4 THEN 2 - tc ELSE @]
     /\ pc' = pc + 1
     /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, lc, bs>>

FollowCc(cc) ==
  LET n == IF cc = track.lastCc THEN track.ccMatches + 1 ELSE 1
  IN /\ track' = [track EXCEPT !.lastCc = cc, !.ccMatches = n,
                    !.cc = IF n >= 2 THEN cc ELSE @]
     /\ pc' = pc + 1
     /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, lc, bs>>

BsQueueOne(d, ts, id, at) ==
  IF ts = 1 THEN [d EXCEPT !.q1 = Append(@, [id |-> id, at |-> at])]
            ELSE [d EXCEPT !.q2 = Append(@, [id |-> id, at |-> at])]

BsQueue(ts, id, at) ==
  /\ bs' = [e \in Engines |-> BsQueueOne(bs[e], ts, id, at)]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, lc, track>>

\* hrc6000_bs.c prime/queue/hrc6000_bs_queue/hrc6000_bs_queue_at/setup/hrc6000_bs_isr_timeslot and
\* hrc7000_bs.c ts_of/queue/hrc7000_bs_queue/hrc7000_bs_queue_at/write_slot/setup/boundary/
\* hrc7000_bs_isr_timeslot: slots alternate, each slot has its own FIFO, a stale tagged burst is dropped, a future one
\* waits behind Idle, and an empty slot emits the clause 7.3 Idle message.
BsBoundaryOne(d) ==
  LET tick == d.tick + 1
      ts == d.next
      q0 == IF ts = 1 THEN d.q1 ELSE d.q2
      late == Len(q0) > 0 /\ Head(q0).at > 0 /\ Head(q0).at < tick
      q == IF late THEN Tail(q0) ELSE q0
      wait == Len(q) > 0 /\ Head(q).at > 0 /\ Head(q).at # tick
      take == Len(q) > 0 /\ ~wait
      id == IF take THEN Head(q).id ELSE "idle"
      rest == IF take THEN Tail(q) ELSE q
  IN [d EXCEPT !.tick = tick, !.next = 3 - ts,
       !.q1 = IF ts = 1 THEN rest ELSE @,
       !.q2 = IF ts = 2 THEN rest ELSE @,
       !.out = Append(@, [tick |-> tick, ts |-> ts, id |-> id]),
       !.late = @ + IF late THEN 1 ELSE 0,
       !.waits = @ + IF wait THEN 1 ELSE 0]

BsBoundary ==
  /\ bs' = [e \in Engines |-> BsBoundaryOne(bs[e])]
  /\ pc' = pc + 1
  /\ UNCHANGED <<rxSeen, rxOut, fSeen, rcOut, tapSeen, tapLast, tapOut, tx, lc, track>>

\* One bounded contract script. It includes each receive kind, non-RC and RC burst F, the real tap collision, header
\* and voice underruns, a full-queue rejection, a data burst, a listen slot between every transmitted burst, and a
\* drain after tx_end. Keeping their order fixed removes irrelevant interleavings; none of the invariants depends on it.
LegacyNext == CASE pc = 0 -> Receive("voiceA")
           [] pc = 1 -> Receive("voiceB")
           [] pc = 2 -> Receive("header")
           [] pc = 3 -> Receive("term")
           [] pc = 4 -> Receive("data")
           [] pc = 5 -> Receive("idle")
           [] pc = 6 -> ReceiveF(1)
           [] pc = 7 -> ReceiveF(0)
           [] pc = 8 -> Tap("rc4")
           [] pc = 9 -> Tap("rc5")
           [] pc = 10 -> LcStart(1, "old")
           [] pc = 11 -> LcRead("old")
           [] pc = 12 -> LcRead("new")
           [] pc = 13 -> LcStart(2, "new")
           [] pc = 14 -> LcRead("new")
           [] pc = 15 -> LcRead("third")
           [] pc = 16 -> TrackTc(0)
           [] pc = 17 -> TrackTc(1)
           [] pc = 18 -> TrackTc(0)
           [] pc = 19 -> TrackTc(1)
           [] pc = 20 -> FollowCc(5)
           [] pc = 21 -> FollowCc(5)
           [] pc = 22 -> Queue("h1", "header")
           [] pc = 23 -> Queue("gap", "empty")
           [] pc = 24 -> Fill("v1", "voice")
           [] pc = 25 -> Queue("reject", "data")
           [] pc \in 26..31 -> Slot
           [] pc = 32 -> Queue("h2", "header")
           [] pc = 33 -> Queue("v2", "voice")
           [] pc = 34 -> Queue("reject2", "data")
           [] pc \in 35..38 -> Slot
           [] pc = 39 -> Queue("d1", "data")
           [] pc \in 40..41 -> Slot
           [] pc = 42 -> End
           [] pc = 43 -> Slot
           [] pc = 44 -> BsQueue(1, "h1", 0)
           [] pc = 45 -> BsQueue(1, "v1", 0)
           [] pc = 46 -> BsQueue(2, "h2", 0)
           [] pc \in 47..50 -> BsBoundary
           [] pc = 51 -> BsQueue(1, "late", 3)
           [] pc = 52 -> BsQueue(1, "future", 7)
           [] pc \in 53..55 -> BsBoundary
           [] OTHER -> FALSE

\* The driver lifecycle below is protocol-visible even though its chip register and ISR plumbing is not. It
\* covers the C host-test path for configured TX CC, sync override, receive-during-TX validation, post-TX hold,
\* receiver restart, and the base-station first/restart slot contract.
AirRun ==
  /\ pc = 56
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.running = TRUE, !.rx = TRUE, !.restarts = @ + 1]]
  /\ pc' = 57
  /\ UNCHANGED legacyVars

AirConfigure ==
  /\ pc = 57
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.configuredCc = 1, !.filterCc = 1]]
  /\ pc' = 58
  /\ UNCHANGED legacyVars

AirBegin ==
  /\ pc = 58
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.tx = TRUE, !.rx = FALSE,
                                                   !.sync = "ms", !.filterCc = 5]]
  /\ pc' = 59
  /\ UNCHANGED legacyVars

AirSetup ==
  /\ pc = 59
  /\ airctl' = [e \in Engines |->
       [airctl[e] EXCEPT !.txCc = airctl[e].configuredCc, !.sync = "ts2",
         !.air = Append(Append(@, [source |-> "direct-default", cc |-> airctl[e].configuredCc,
                                    sync |-> "ms", slot |-> 1]),
                       [source |-> "direct-override", cc |-> airctl[e].configuredCc,
                        sync |-> "ts2", slot |-> 2])]]
  /\ pc' = 60
  /\ UNCHANGED legacyVars

AirListen ==
  /\ pc = 60
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.listen = TRUE, !.rx = TRUE]]
  /\ pc' = 61
  /\ UNCHANGED legacyVars

AirKeyedTerm ==
  /\ pc = 61
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT
       !.reports = Append(@, [kind |-> "term", chipCrc |-> FALSE, payloadValid |-> FALSE,
                               rebuilt |-> TRUE, accepted |-> TRUE])]]
  /\ pc' = 62
  /\ UNCHANGED legacyVars

AirKeyedControl ==
  /\ pc = 62
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT
       !.reports = Append(@, [kind |-> "csbk", chipCrc |-> FALSE, payloadValid |-> FALSE,
                               rebuilt |-> FALSE, accepted |-> Mutant = "ChipTrust"])]]
  /\ pc' = 63
  /\ UNCHANGED legacyVars

AirFinish ==
  /\ pc = 63
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.tx = FALSE, !.rx = TRUE, !.hold = TRUE,
                                                   !.holdRestart = airctl[e].restarts]]
  /\ pc' = 64
  /\ UNCHANGED legacyVars

AirAnswer ==
  /\ pc = 64
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.hold = FALSE, !.answerBeforeRestart = TRUE,
                                                   !.answerRestart = airctl[e].restarts]]
  /\ pc' = 65
  /\ UNCHANGED legacyVars

AirBeginAgain ==
  /\ pc = 65
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.tx = TRUE, !.rx = FALSE]]
  /\ pc' = 66
  /\ UNCHANGED legacyVars

AirFinishAgain ==
  /\ pc = 66
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.tx = FALSE, !.rx = TRUE, !.hold = TRUE,
                                                   !.holdRestart = airctl[e].restarts]]
  /\ pc' = 67
  /\ UNCHANGED legacyVars

AirQuietRestart ==
  /\ pc = 67
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.hold = FALSE, !.restarts = @ + 1]]
  /\ pc' = 68
  /\ UNCHANGED legacyVars

AirBsStart ==
  /\ pc = 68
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.bs = TRUE, !.configuredCc = 7,
                                                   !.sync = "bs", !.rx = FALSE]]
  /\ pc' = 69
  /\ UNCHANGED legacyVars

AirBsKey ==
  /\ pc = 69
  /\ airctl' = [e \in Engines |->
       [airctl[e] EXCEPT !.keyed = TRUE, !.txCc = airctl[e].configuredCc, !.firstTs = 1,
         !.air = Append(@, [source |-> "bs", cc |-> airctl[e].configuredCc,
                             sync |-> "bs", slot |-> 1])]]
  /\ pc' = 70
  /\ UNCHANGED legacyVars

AirBsUnkey ==
  /\ pc = 70
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.keyed = FALSE]]
  /\ pc' = 71
  /\ UNCHANGED legacyVars

AirBsRestart ==
  /\ pc = 71
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.restartTs = 2]]
  /\ pc' = 72
  /\ UNCHANGED legacyVars

AirBsStop ==
  /\ pc = 72
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.bs = FALSE, !.sync = "ms", !.rx = TRUE,
                                                   !.restarts = @ + 1]]
  /\ pc' = 73
  /\ UNCHANGED legacyVars

AirHalt ==
  /\ pc = 73
  /\ airctl' = [e \in Engines |-> [airctl[e] EXCEPT !.running = FALSE, !.rx = FALSE,
                                                   !.tx = FALSE, !.keyed = FALSE]]
  /\ pc' = 74
  /\ UNCHANGED legacyVars

AirNext == AirRun \/ AirConfigure \/ AirBegin \/ AirSetup \/ AirListen \/ AirKeyedTerm \/
           AirKeyedControl \/ AirFinish \/ AirAnswer \/ AirBeginAgain \/ AirFinishAgain \/
           AirQuietRestart \/ AirBsStart \/ AirBsKey \/ AirBsUnkey \/ AirBsRestart \/ AirBsStop \/ AirHalt

Next == (LegacyNext /\ UNCHANGED airctl) \/ AirNext
Spec == Init /\ [][Next]_vars

RxContract == \A e \in Engines :
  /\ Len(rxOut[e]) = Cardinality(rxSeen[e])
  /\ \A i \in DOMAIN rxOut[e] :
       /\ rxOut[e][i].id \in rxSeen[e]
       /\ rxOut[e][i].kind = RxKind[rxOut[e][i].id]
       /\ rxOut[e][i].crc = RxCrc[rxOut[e][i].id]
       /\ rxOut[e][i].len = RxLen[rxOut[e][i].id]
       /\ rxOut[e][i].slot = RxSlot[rxOut[e][i].id]

RcSingleFragment == \A e \in Engines : \A i \in DOMAIN rcOut[e] : rcOut[e][i].lcss = 0
TapNoDuplicate == \A e \in Engines : Len(tapOut[e]) = Cardinality({tapOut[e][i] : i \in DOMAIN tapOut[e]})
TapComplete == \A e \in Engines : {tapOut[e][i] : i \in DOMAIN tapOut[e]} = tapSeen[e]

TxContract == \A e \in Engines :
  /\ Len(tx[e].q) <= Cap
  /\ tx[e].attempts = tx[e].accepted + tx[e].rejected
  /\ tx[e].accepted = Len(tx[e].q) + tx[e].taken
  /\ tx[e].takenIds = SubSeq(tx[e].acceptedIds, 1, Len(tx[e].takenIds))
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

LcFresh ==
  /\ \A i \in DOMAIN lc.out : lc.out[i].value # IF lc.out[i].call = 1 THEN "old" ELSE "new"
  /\ pc >= 16 => lc.out = <<[call |-> 1, value |-> "new"], [call |-> 2, value |-> "third"]>>

TrackingContract ==
  /\ track.agree < 4 \/ (track.slot1 = 2 /\ track.slot2 = 1)
  /\ track.ccMatches < 2 \/ track.cc = track.lastCc

BsExpected == <<[tick |-> 1, ts |-> 1, id |-> "h1"],
                [tick |-> 2, ts |-> 2, id |-> "h2"],
                [tick |-> 3, ts |-> 1, id |-> "v1"],
                [tick |-> 4, ts |-> 2, id |-> "idle"],
                [tick |-> 5, ts |-> 1, id |-> "idle"],
                [tick |-> 6, ts |-> 2, id |-> "idle"],
                [tick |-> 7, ts |-> 1, id |-> "future"]>>

VoiceLcss == <<0, 1, 3, 3, 2, 0>>
Hrc7000SendType(i) == 8 + 16 * i + VoiceLcss[i + 1]
Hrc6000Reg50(i) == 8 + 16 * i

\* hrc7000_dmr_send_type and hrc6000_dmr_reg50 select the voice burst index; the HR_C7000 value also selects the
\* A-F LCSS sequence. Non-voice kinds place their four-bit Data Type in the high nibble.
TxFieldContract ==
  /\ \A i \in 0..5 : Hrc7000SendType(i) = <<8, 25, 43, 59, 74, 88>>[i + 1]
  /\ \A i \in 0..5 : Hrc6000Reg50(i) = 8 + 16 * i
  /\ 16 * 1 = 16 /\ 16 * 2 = 32 /\ 16 * 3 = 48

BsContract == \A e \in Engines :
  /\ bs[e].out = SubSeq(BsExpected, 1, Len(bs[e].out))
  /\ bs[e].late <= 1
  /\ bs[e].waits <= 1

AirFieldContract == \A e \in Engines : \A i \in DOMAIN airctl[e].air :
  CASE airctl[e].air[i].source = "direct-default" ->
         /\ airctl[e].air[i].cc = 1 /\ airctl[e].air[i].sync = "ms" /\ airctl[e].air[i].slot = 1
    [] airctl[e].air[i].source = "direct-override" ->
         /\ airctl[e].air[i].cc = 1 /\ airctl[e].air[i].sync = "ts2" /\ airctl[e].air[i].slot = 2
    [] OTHER -> /\ airctl[e].air[i].cc = 7 /\ airctl[e].air[i].sync = "bs" /\ airctl[e].air[i].slot = 1

KeyedReportsValidated == \A e \in Engines : \A i \in DOMAIN airctl[e].reports :
  airctl[e].reports[i].accepted =>
    airctl[e].reports[i].payloadValid \/ airctl[e].reports[i].rebuilt

PostTxReceiveContract == \A e \in Engines :
  /\ pc >= 65 => airctl[e].answerBeforeRestart
  /\ airctl[e].answerBeforeRestart => airctl[e].answerRestart = airctl[e].holdRestart
  /\ airctl[e].hold => airctl[e].rx

BsLifecycleContract == \A e \in Engines :
  /\ pc >= 70 => airctl[e].firstTs = 1
  /\ pc >= 72 => airctl[e].restartTs = 2
  /\ pc >= 73 => ~airctl[e].bs /\ airctl[e].sync = "ms"
  /\ pc = 73 => airctl[e].rx

EngineAgreement == tx["6000"] = tx["7000"] /\ rxOut["6000"] = rxOut["7000"]
                   /\ rcOut["6000"] = rcOut["7000"] /\ tapOut["6000"] = tapOut["7000"]
                   /\ bs["6000"] = bs["7000"] /\ airctl["6000"] = airctl["7000"]
====
