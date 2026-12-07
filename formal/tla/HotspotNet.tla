---- MODULE HotspotNet ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* mmdvm_frame/dmr_data/ack/nak; hotspotSplit ext_frame, net_burst, tx_net_frame, tx_sched, sched_find,
\* sched_commit, sched_expire, until_boundary, ts_of_counter, frame_emb and tx_short_lc;
\* bsOutboundPush/Next/RawSlot; hotspotSfr alt_net_frame, sfrRunner make_tx and sfrEngineNetBurst/OutboundSlot.
\* A Tick is one 60 ms opportunity per logical slot, TS1 then TS2. Ordered driver handoff is the air boundary.
\* The host supplies ordered calls with distinct header LCs. Scripted impairments are on the host side only.
\* c/sf/i are provenance, not extra fields in MMDVM. Fixes only inspect the inputs the corresponding C paths see.
EXTENDS Naturals, Sequences
CONSTANTS Mode, Scenario, Faults, Repair, FixStitch, CrossWire
Slots == IF Mode = "sfr" THEN {1} ELSE 1..2
Ids == 1..3
None == [k |-> "-", c |-> 0, i |-> 0, sf |-> 0, auto |-> FALSE, due |-> 0, emb |-> <<>>]
Pkt(k, c, i, sf, auto, due) == [None EXCEPT !.k = k, !.c = c, !.i = i, !.sf = sf, !.auto = auto, !.due = due]
H(c) == Pkt("H", c, 0, 0, FALSE, 0)
T(c) == Pkt("T", c, 0, 0, FALSE, 0)
V(c, sf, i, auto) == Pkt("V", c, i, sf, auto, 0)
Cmd(s, p) == [s |-> s, p |-> p]
Clock == Cmd(0, None)
Wait(n) == [i \in 1..n |-> Clock]
Send(s, p) == <<Cmd(s, p)>>
Voices(s, c, sf) == [i \in 1..6 |-> Cmd(s, V(c, sf, i - 1, FALSE))]
Call(s, c) == Send(s, H(c)) \o Voices(s, c, 1) \o Send(s, T(c))
Other(s) == 3 - s
Second(s) == IF Mode = "sfr" THEN s ELSE Other(s)

\* A clean interleaving: both slots see A before either slot's B, including zero controls on slot 2.
Pair(s) == IF Mode = "sfr" THEN Call(s, 1) \o Wait(8) \o Call(s, 2)
  ELSE Send(s, H(1)) \o Send(Other(s), H(2))
    \o [j \in 1..24 |-> LET a == (j - 1) % 2 = 0
                              n == (j - 1) \div 2
                          IN Cmd(IF a THEN s ELSE Other(s),
                                 V(IF a THEN 1 ELSE 2, 1 + n \div 6, n % 6, ~a))]
    \o Send(s, T(1)) \o Send(Other(s), T(2))
\* The same numbered slot is retried before its commit, then again after it has passed.
Scheduled(s) ==
  LET p == <<H(1)>> \o [j \in 1..6 |-> V(1, 1, j - 1, FALSE)] \o <<T(1)>>
      \* ALIGN numbers outbound TS1 even and TS2 odd; due is the fixed grid counter.
      cmds == [j \in 1..8 |-> Cmd(s, [p[j] EXCEPT !.due = 2 * j - (IF s = 1 THEN 0 ELSE 1)])]
  IN cmds \o (IF Faults THEN <<cmds[8]>> ELSE <<>>) \o Wait(16) \o <<cmds[8]>> \o Wait(12)

Program(s, pick) ==
  CASE Scenario = "control" -> Pair(s) \o Send(Second(s), [None EXCEPT !.k = "bad"]) \o Wait(18)
    [] Scenario = "order" ->
        LET v == Voices(s, 1, 1) IN
        Send(s, H(1)) \o
        (IF ~Faults THEN v
         ELSE CASE pick = 1 -> SubSeq(v, 1, 2) \o <<v[2]>> \o SubSeq(v, 3, 6)
                [] pick = 2 -> SubSeq(v, 1, 2) \o SubSeq(v, 4, 6)
                [] OTHER -> SubSeq(v, 1, 5)) \o Send(s, T(1)) \o Wait(18)
    [] Scenario = "handoff" ->
        Send(s, H(1)) \o Voices(s, 1, 1)
        \o (IF Faults THEN <<>> ELSE Send(s, T(1))) \o Wait(7)
        \o Call(s, 2) \o Wait(22)
    [] Scenario = "index" ->
        Send(s, H(1)) \o
        (IF Faults THEN Voices(s, 1, 1) \o SubSeq(Voices(s, 1, 2), 1, 3)
                   ELSE Voices(s, 1, 1) \o Send(s, T(1)))
        \o Send(s, H(2)) \o (IF Faults THEN <<>> ELSE Send(s, V(2, 1, 0, TRUE)))
        \o Send(s, V(2, 1, 1, TRUE)) \o Wait(9)
    [] Scenario = "staleTerm" ->
        LET a == Voices(s, 2, 1) IN
        Send(s, H(1)) \o Voices(s, 1, 1) \o
        (IF Faults THEN <<>> ELSE Send(s, T(1))) \o
        Send(s, H(2)) \o SubSeq(a, 1, 2) \o (IF Faults THEN Send(s, T(1)) ELSE <<>>) \o
        SubSeq(a, 3, 6) \o Send(s, T(2)) \o Wait(24)
    [] Scenario \in {"expiry", "splitTimeout"} ->
        Send(s, H(1)) \o Voices(s, 1, 1) \o
        (IF Faults THEN <<>> ELSE Send(s, T(1))) \o Wait(22) \o
        (IF Faults /\ Mode = "buffer" /\ Scenario = "expiry" THEN Send(s, T(1)) ELSE <<>>) \o Wait(4)
    [] Scenario = "sfrlc" ->
        Call(s, 1) \o (IF Faults THEN <<>> ELSE Wait(8)) \o Call(s, 2) \o Wait(17)
    [] Scenario = "sched" -> Scheduled(s)
    [] Scenario = "full" ->
        [j \in 1..4 |-> Cmd(s, H(1))] \o Voices(s, 1, 1) \o Voices(s, 1, 2)
        \o (IF Faults THEN Send(s, T(1)) ELSE <<>>) \o Wait(3) \o Send(s, T(1)) \o Send(s, H(2))
        \o Wait(12) \o Voices(s, 2, 1) \o Send(s, T(2)) \o Wait(17)
    [] Scenario = "stitch" ->
        LET v == Voices(s, 1, 1)
            w == Voices(s, 1, 2)
        IN Send(s, H(1)) \o
           (IF Faults THEN SubSeq(v, 1, 2) \o Wait(3) \o <<v[6], w[1]>> \o Wait(1) \o SubSeq(w, 3, 6) ELSE v \o w)
           \o Send(s, V(1, 3, 0, FALSE)) \o Wait(16)

Net == [ix |-> 5, term |-> FALSE, call |-> 0, held |-> <<>>, cached |-> <<>>]
Out == [q |-> <<>>, sched |-> [j \in 1..16 |-> None], first |-> 0, last |-> 0,
        playing |-> FALSE, open |-> FALSE, ix |-> 5, lc |-> 0, netLc |-> 0]
Watch == [open |-> 0, phase |-> 0, started |-> FALSE, counts |-> [i \in Ids |-> 0],
          heard |-> {}, shape |-> TRUE, handoff |-> TRUE, owner |-> TRUE, whole |-> TRUE, fresh |-> TRUE,
          air |-> None, sync |-> "none"]
VARIABLES n, o, w, target, variant, step, tick, last
vars == <<n, o, w, target, variant, step, tick, last>>
Init == /\ n = [s \in Slots |-> Net] /\ o = [s \in Slots |-> Out] /\ w = [s \in Slots |-> Watch]
        /\ target \in Slots /\ variant \in (IF Scenario = "order" /\ Faults THEN 1..3 ELSE {1})
        /\ step = 1 /\ tick = 0 /\ last = [s |-> 0, result |-> "-", replies |-> <<>>, isolated |-> TRUE, headerClean |-> TRUE]

\* net_burst classifies A from sync, explicit B-F from control, or advances net_index for control zero.
\* Only the LCSS role and fragment count are used by the stock assembler. When they line up, pessimistically
\* allow a mixed candidate to pass CRC (EmbRx). FixStitch resets partial assembly on a visible arrival gap.
Atom(p) == <<p.c, p.sf, p.i>>
Whole(a) == Len(a) = 4 /\ \A j \in 1..4 : a[j] = <<a[1][1], a[1][2], j>>
HeaderLc(c) == IF c = 0 THEN <<>> ELSE <<c>>
\* In the index repair, p.i = 1 denotes the observable first-fragment EMB, not hidden network metadata.
Index(x, p) == IF p.i = 0 \/ ~p.auto THEN p.i
               ELSE IF "index" \in Repair /\ x.ix = 5 /\ p.i = 1 THEN 1 ELSE (x.ix + 1) % 6
PushFrag(x, p, i) ==
  IF Mode = "sfr" \/ i \notin 1..4 \/ p.i \notin 1..4 THEN x
  ELSE LET a == Append(x.held, Atom(p))
       IN CASE p.i = 1 -> [x EXCEPT !.held = <<Atom(p)>>]
          [] p.i \in {2, 3} /\ Len(x.held) \in {1, 2} -> [x EXCEPT !.held = a]
          [] p.i = 4 /\ Len(x.held) = 3 ->
              [x EXCEPT !.cached = a, !.held = <<>>]
          [] OTHER -> [x EXCEPT !.held = <<>>]
Parsed(x, p) ==
  CASE p.k = "H" -> [x EXCEPT !.call = p.c, !.term = FALSE, !.held = <<>>, !.cached = <<>>,
                             !.ix = IF "index" \in Repair THEN 5 ELSE @]
    [] p.k = "T" -> [x EXCEPT !.term = TRUE]
    [] p.k = "V" -> LET i == Index(x, p)
                     IN PushFrag([x EXCEPT !.ix = i, !.term = FALSE], p, i)
    [] OTHER -> x
Decoded(x, p) == IF p.k # "V" THEN p ELSE
  LET i == Index(x, p) IN [p EXCEPT !.i = i,
    !.emb = IF Mode = "sfr" THEN HeaderLc(x.call) ELSE IF i = 0 THEN x.cached ELSE <<>>]
Result(x, b, p) ==
  CASE p.k = "bad" -> "invalid"
    [] Mode = "sched" /\ p.due <= tick -> "late"
    [] p.k = "T" /\ "lateTerm" \in Repair /\ ~b.open /\ b.lc = p.c /\ Len(b.q) = 0 -> "skip"
    [] p.k = "T" /\ "staleTerm" \in Repair /\ x.call # p.c -> "skip"
    [] p.k = "T" /\ x.term -> "skip"
    [] Mode # "sched" /\ p.k = "V" /\ "order" \in Repair /\ ~p.auto /\ p.i # 0 /\ p.i = x.ix -> "skip"
    [] p.k = "idle" -> "skip"
    [] Len(b.q) = 16 -> "full"
    [] OTHER -> "queued"
Replies(result) ==
  IF Mode = "sched" THEN <<"outcome">>
  ELSE IF result \in {"invalid", "full"} THEN <<"NAK">>
  ELSE IF Mode = "sfr" \/ "ack" \in Repair THEN <<"ACK">> ELSE <<>>
Save(b, p, r) ==
  IF Mode = "sched" THEN
    CASE r = "queued" -> [b EXCEPT !.sched[p.due] = p]
      [] r = "skip" /\ ("sched" \notin Repair \/ p.k # "T") -> [b EXCEPT !.sched[p.due] = None]
      [] OTHER -> b
  ELSE IF r # "queued" THEN b
  ELSE [b EXCEPT !.q = Append(@, p), !.last = tick,
                 !.first = IF Len(b.q) = 0 THEN tick ELSE @,
                 !.netLc = IF Mode = "sfr" /\ p.k \in {"H", "T"} THEN p.c ELSE @]
Receive(a) ==
  LET s == a.s
      p == a.p
      x == n[s]
      r == Result(x, o[s], p)
      rx == IF FixStitch /\ tick - o[s].last >= 2 THEN [x EXCEPT !.held = <<>>] ELSE x
      y == IF r = "queued" \/ (r = "full" /\ Mode # "sfr" /\ "full" \notin Repair)
           THEN Parsed(rx, p) ELSE IF r = "full" /\ Mode = "sfr" /\ p.k = "V"
           THEN [x EXCEPT !.ix = Index(x, p)] ELSE x
      dst == IF CrossWire /\ s = 2 /\ p.k = "V" THEN 1 ELSE s
  IN /\ n' = [n EXCEPT ![dst] = y]
     /\ o' = [o EXCEPT ![s] = Save(@, Decoded(x, p), r)]
     /\ w' = [w EXCEPT ![s].fresh = IF p.k = "V" /\ p.auto /\ p.i = 1 /\ p.c = 2 /\
                                      Scenario = "index" /\ Faults THEN x.ix = 5 ELSE @]
     /\ last' = [s |-> s, result |-> r, replies |-> Replies(r),
                  headerClean |-> (p.k # "H" \/ r # "queued" \/
                                  (~n'[s].term /\ n'[s].held = <<>> /\ n'[s].cached = <<>>)), isolated |->
                  \A t \in Slots \ {s} : <<n'[t], o'[t], w'[t]>> = <<n[t], o[t], w[t]>>]
     /\ UNCHANGED tick

\* bsOutboundNext prebuffers (3 bursts or 240 ms, unless a T is queued). With an empty buffer
\* it emits silence until the 500 ms timeout. With one sample per 60 ms it expires on tick 9.
\* SFR yields idle in network gaps and stops after 1 s plus any hang; it does not synthesize T.
Ready(b) == Len(b.q) > 0 /\ (Mode # "buffer" \/ b.playing \/ Len(b.q) >= 3 \/
               tick + 1 - b.first >= 4 \/ \E j \in 1..Len(b.q) : b.q[j].k = "T")
Silence(b) == [V(b.lc, 0, (b.ix + 1) % 6, FALSE) EXCEPT !.emb = IF b.ix = 5 THEN HeaderLc(b.lc) ELSE <<>>]
LocalTerm(b) == [T(b.lc) EXCEPT !.sf = 99]
Finish(b) == IF b.ix = 5 THEN LocalTerm(b) ELSE Silence(b)
Choice(b) ==
  LET q == IF Ready(b) THEN Head(b.q) ELSE None
      nx == (b.ix + 1) % 6
  IN CASE "handoff" \in Repair /\ b.open /\ q.k = "H" /\ q.c # b.lc -> <<Finish(b), FALSE>>
       [] "order" \in Repair /\ b.open /\
          ((q.k = "V" /\ nx # q.i) \/ (q.k = "T" /\ nx # 0)) -> <<Silence(b), FALSE>>
       [] q.k # "-" -> <<q, TRUE>>
       [] b.open /\ Mode = "sfr" /\ "expiry" \in Repair /\ tick + 1 - b.last >= 17 -> <<Finish(b), FALSE>>
       [] b.open /\ Mode # "sfr" /\ tick + 1 - b.last >= 9 ->
          <<IF "expiry" \in Repair THEN Finish(b) ELSE LocalTerm(b), FALSE>>
       [] b.open /\ Mode # "sfr" -> <<Silence(b), FALSE>>
       [] OTHER -> <<None, FALSE>>
Load(b) == IF Mode # "sched" \/ tick + 1 > 16 THEN b
           ELSE LET at == IF CrossWire THEN tick + 3 ELSE tick + 1
                    p == b.sched[at]
                IN
                IF p.k = "-" THEN b ELSE [b EXCEPT !.q = Append(@, p), !.last = tick + 1]
Air(b, p) == IF p.k # "V" \/ p.i # 0 THEN p ELSE
  [p EXCEPT !.emb = IF Mode = "sfr" /\ "sfrlc" \notin Repair /\ p.sf > 0 THEN HeaderLc(b.netLc)
                   ELSE IF @ = <<>> THEN HeaderLc(b.lc) ELSE @]
Play(b, p, pop) ==
  [b EXCEPT !.q = IF pop THEN Tail(@) ELSE @,
            !.playing = IF p.k = "T" THEN FALSE ELSE (pop \/ (~pop /\ Ready(b) /\ @)),
            !.open = CASE p.k \in {"H", "V"} -> TRUE [] p.k = "T" -> FALSE [] OTHER -> @,
            !.lc = IF p.k = "H" THEN p.c ELSE @,
            !.ix = CASE p.k = "H" -> 5 [] p.k = "V" -> p.i [] OTHER -> @]

Observe(v, p) ==
  LET sync == CASE p.k = "V" /\ p.i = 0 -> "voice"
               [] p.k = "V" \/ p.k = "-" -> "none"
               [] OTHER -> "data"
  IN [v EXCEPT !.air = p, !.sync = sync,
       !.shape = CASE p.k = "H" -> v.open = 0 \/ (v.open = p.c /\ ~v.started)
                   [] p.k = "V" -> v.open = p.c /\ v.open # 0 /\ p.i = v.phase
                   [] p.k = "T" -> v.open = p.c /\ v.started /\ v.phase = 0
                   [] OTHER -> (Mode # "sfr" \/ v.open = 0),
       !.handoff = (p.k # "H" \/ v.open \in {0, p.c}),
       !.owner = (p.k # "T" \/ v.open = p.c),
       !.whole = (p.k # "V" \/ p.i # 0 \/
                   (Len(p.emb) = 1 /\ p.emb[1] = p.c) \/ (Whole(p.emb) /\ p.emb[1][1] = p.c)),
       !.open = CASE p.k = "H" -> p.c [] p.k = "T" -> 0 [] OTHER -> @,
       !.phase = IF p.k = "V" THEN (p.i + 1) % 6 ELSE IF p.k = "H" THEN 0 ELSE @,
       !.started = IF p.k = "V" THEN TRUE ELSE IF p.k = "H" THEN FALSE ELSE @,
       !.heard = IF p.k = "H" THEN @ \cup {p.c} ELSE @,
       !.counts = IF p.k = "T" THEN [@ EXCEPT ![p.c] = @ + 1] ELSE @]
SlotOfCounter(c) == IF c % 2 = 0 THEN 1 ELSE 2
Produce ==
  LET active == SlotOfCounter(tick + 1)
      b == [s \in Slots |-> IF Mode = "sched" /\ s # active THEN o[s] ELSE Load(o[s])]
      z == [s \in Slots |-> Choice(b[s])]
  IN /\ o' = [s \in Slots |-> IF Mode = "sched" /\ s # active THEN o[s]
                              ELSE Play(b[s], z[s][1], z[s][2])]
     /\ w' = [s \in Slots |-> IF Mode = "sched" /\ s # active THEN w[s]
                              ELSE Observe(w[s], Air(b[s], z[s][1]))]
     /\ tick' = tick + 1
     /\ UNCHANGED <<n, last>>
Done == step > Len(Program(target, variant))
Next ==
  \/ /\ ~Done /\ step' = step + 1 /\ UNCHANGED <<target, variant>>
     /\ LET a == Program(target, variant)[step] IN IF a.s = 0 THEN Produce ELSE Receive(a)
  \/ Done /\ UNCHANGED vars
Spec == Init /\ [][Next]_vars

\* TS 102 361-1 5.1.2.1: "Burst A marks the start of a superframe and always contains a voice SYNC pattern."
\* 9.1.1 table 9.2 gives distinct BS voice/data sync. Part 2 5.2.1.1: "through voice burst 'F', and then sending"
\* the Terminator with LC. This hotspot sends one EOT, not the optional BS reserved hangtime transmissions.
AirOrder == \A s \in Slots : w[s].shape /\
              (w[s].air.k = "V" => ((w[s].sync = "voice") <=> (w[s].air.i = 0)))
\* TS 102 361-1 5.1.2.2: "The voice message begins with a voice LC header burst".
HandoffClosed == \A s \in Slots : w[s].handoff
\* TS 102 361-1 5.1.2.1: "Bursts B to F carry embedded signalling in place of the SYNC pattern."
FreshIndex == \A s \in Slots : w[s].fresh
\* 7.1.3.0: "The LC starts on the first non-SYNC (burst B) of a superframe."
HeaderResets == last.headerClean
\* TS 102 361-1 7.1.3.0: "All four bursts of one LC message shall be carried within a single voice superframe."
\* Host provenance is a relay contract. A complete header LC of the same call is also a valid source.
WholeEmbedded == \A s \in Slots : w[s].whole
\* TS 102 361-2 5.2.1.1: "A Group Call End Of Transmission (EOT) shall be accomplished" with a terminator.
TermOwner == \A s \in Slots : w[s].owner
Termination == \A s \in Slots : \A c \in w[s].heard : w[s].counts[c] <= 1 /\ (Done => w[s].counts[c] = 1)
\* TS 102 361-1 5.1.2.3: "in the burst immediately following the end of a voice superframe".
\* The TX_SCHED contract also fixes the counter. Full/retry's terminator must be the host's, not later timeout fill.
TimelyTerm == ((Scenario = "sched" /\ tick = (IF target = 1 THEN 16 ELSE 15)) \/
               (Scenario = "full" /\ tick = 17))
              => w[target].air.k = "T" /\ w[target].air.sf = 0
\* TS 102 361-1 5.1.1/table 5.1: the aligned grid's even counter is outbound TS1, odd is TS2.
ScheduledSlot == Mode # "sched" \/ \A s \in Slots :
  w[s].air.due = 0 \/ SlotOfCounter(w[s].air.due) = s
\* TX_SCHED fixes one numbered opportunity: commit it there or drop it, never shift it.
ScheduledCounter == Mode # "sched" \/ tick = 0 \/
  LET s == SlotOfCounter(tick) IN w[s].air.due = 0 \/ w[s].air.due = tick
\* TS 102 361-1 5.1.1.1 table 5.1 pairs each logical channel with its own outbound slot.
\* This excludes intentional CACH AT/short LC sharing. SFR maps both commands onto one logical stream.
SlotIsolation == last.isolated
\* MMDVM protocol 2.2, 2.8 and 6.2, not ETSI: NAK on refusal, optional ACK in normal mode, required in SFR.
\* Split 3.9: one outcome reply (not ACK/NAK) for each TX_SCHED request.
ProtocolReply == last.s = 0 \/
  IF Mode = "sched" THEN last.replies = <<"outcome">>
  ELSE IF last.result \in {"invalid", "full"} THEN last.replies = <<"NAK">>
  ELSE last.replies = <<"ACK">> \/ (Mode # "sfr" /\ last.replies = <<>>)
ExactlyOneReply == last.s = 0 \/ Len(last.replies) = 1
====
