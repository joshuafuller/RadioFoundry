---- MODULE StandaloneSfr ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* The standalone repeater and user roles in sfr.c, sfrRunner.c and radio_sfr.c.
\* One step is a 30 ms TDMA slot. An accepted inbound burst is ready for the opposite slot three steps (90 ms)
\* later. The model keeps the source LC as an observer; the C queue does not, which exposes the collision trace.
EXTENDS FiniteSets, Naturals, Sequences
CONSTANTS Cases, FixHang, FixOwner, FixEcho, Mutant

None == "none"
Alpha == "alpha"
Bravo == "bravo"
InSlot == 1
OutSlot == 2
InCC == 1
OutCC == 1
HangTicks == 4
QuietTicks == 2
End == 28

Burst(at, kind, owner, idx, tag, dt, accept, embedded, copy, uid) ==
  [at |-> at, kind |-> kind, owner |-> owner, idx |-> idx, tag |-> tag, dt |-> dt,
   accept |-> accept, embedded |-> embedded, copy |-> copy, uid |-> uid, ord |-> 0]
H(at, lc, tag) == Burst(at, "header", lc, 0, tag, 1, TRUE, FALSE, "rf", tag)
P(at, lc, tag) == Burst(at, "pi", lc, 0, tag, 0, TRUE, FALSE, "rf", tag)
V(at, lc, idx, tag, embedded) == Burst(at, "voice", lc, idx, tag, 16, TRUE, embedded, "rf", tag)
T(at, lc, tag) == Burst(at, "term", lc, 0, tag, 2, TRUE, FALSE, "rf", tag)
U(at, copy, idx, uid) == Burst(at, "user", Alpha, idx, uid, 16, TRUE, FALSE, copy, uid)

Normal == <<H(0, Alpha, "hA"), P(2, Alpha, "pA"), V(4, Alpha, 0, "aA", FALSE),
            V(6, Alpha, 1, "bA", FALSE), V(8, Alpha, 5, "fA", TRUE), T(10, Alpha, "tA")>>
Late == <<Burst(0, "voice", Alpha, 0, "late-a0", 16, FALSE, FALSE, "rf", "late-a0"),
          V(2, Alpha, 1, "late-b0", FALSE), V(4, Alpha, 2, "late-c0", FALSE),
          V(6, Alpha, 3, "late-d0", FALSE), V(8, Alpha, 4, "late-e0", FALSE),
          V(10, Alpha, 5, "late-f0", TRUE), V(12, Alpha, 0, "late-a1", FALSE),
          V(14, Alpha, 1, "late-b1", FALSE), T(16, Alpha, "late-t")>>
Handover == <<H(0, Alpha, "hA"), V(2, Alpha, 0, "aA", FALSE), T(4, Alpha, "tA"),
              H(6, Bravo, "hB"), V(8, Bravo, 0, "aB", FALSE), T(10, Bravo, "tB")>>
Collision == <<H(0, Alpha, "hA"), V(2, Alpha, 0, "aA", FALSE), H(4, Bravo, "hB"),
               V(6, Bravo, 1, "bB", FALSE), T(8, Bravo, "tB")>>
Hang == <<H(0, Alpha, "hA"), V(2, Alpha, 0, "aA", FALSE), T(4, Alpha, "tA")>>
User == <<U(0, "direct", 0, "u0"), U(2, "direct", 1, "u1"), U(3, "repeat", 0, "u0"),
          U(4, "direct", 2, "u2"), U(5, "repeat", 1, "u1"), U(7, "repeat", 2, "u2"),
          U(9, "repeat", 3, "u3")>>
\* A different valid voice payload with the same 32-bit FNV-1a value as a burst in sent[].
EchoCollision == <<V(0, Alpha, 0, "hash-collision", FALSE)>>
Inbound(c) == CASE c = "normal" -> Normal [] c = "late" -> Late [] c = "handover" -> Handover
                  [] c = "collision" -> Collision [] c = "hang" -> Hang [] c = "cwid" -> Normal
                  [] c = "echo" -> EchoCollision [] OTHER -> User

Lcss(i) == CASE i = 1 -> 1 [] i \in {2, 3} -> 3 [] i = 4 -> 2 [] OTHER -> 0
OutSync == "TS2"
ExpectedUser == {"u0", "u1", "u2", "u3"}

UserMap(framing, inbound, inCc, outCc) ==
  [ts |-> inbound + 1,
   txSync |-> IF framing = "TS" THEN IF inbound = 0 THEN "TS1" ELSE "TS2" ELSE "MS",
   rxSync |-> IF framing = "TS" THEN IF inbound = 0 THEN "TS2" ELSE "TS1"
              ELSE IF framing = "BS" THEN "BS" ELSE "MS",
   cc2 |-> IF inCc = outCc THEN None ELSE outCc]

VARIABLES scenario, t, pos, slotDone, q, rfCall, rfLc, txLc, keyed, lastTraffic, hangLc, air,
          lastSeq, lastSeqAt, userFirst, userRpt, pendingId, lastBusy, cwidStarted, cwidSafe
vars == <<scenario, t, pos, slotDone, q, rfCall, rfLc, txLc, keyed, lastTraffic, hangLc, air,
          lastSeq, lastSeqAt, userFirst, userRpt, pendingId, lastBusy, cwidStarted, cwidSafe>>

Init ==
  /\ scenario \in Cases
  /\ t = 0 /\ pos = 1 /\ slotDone = FALSE /\ q = <<>>
  /\ rfCall = FALSE /\ rfLc = None /\ txLc = None /\ keyed = FALSE /\ lastTraffic = 0 /\ hangLc = None
  /\ air = <<>> /\ lastSeq = 6 /\ lastSeqAt = 0 /\ userFirst = <<>> /\ userRpt = <<>>
  /\ pendingId = FALSE /\ lastBusy = 0 /\ cwidStarted = FALSE /\ cwidSafe = TRUE

HasInput == pos <= Len(Inbound(scenario)) /\ Inbound(scenario)[pos].at = t

ReceiveRepeater ==
  /\ scenario # "user" /\ HasInput
  /\ LET raw == Inbound(scenario)[pos]
         b == [raw EXCEPT !.ord = pos]
         take == b.accept /\ (scenario # "echo" \/ FixEcho)
         baseLc == IF ~rfCall THEN None ELSE rfLc
         nextLc == IF b.kind \in {"header", "term"} THEN b.owner
                   ELSE IF b.embedded /\ baseLc = None THEN b.owner ELSE baseLc
     IN /\ pos' = pos + 1
        /\ q' = IF take THEN Append(q, b) ELSE q
        /\ rfCall' = IF take THEN b.kind # "term" ELSE rfCall
        /\ rfLc' = IF take THEN nextLc ELSE rfLc
        /\ pendingId' = take
  /\ UNCHANGED <<scenario, t, slotDone, txLc, keyed, lastTraffic, hangLc, air, lastSeq, lastSeqAt,
                 userFirst, userRpt, lastBusy, cwidStarted, cwidSafe>>

ReceiveUser ==
  /\ scenario = "user" /\ HasInput
  /\ LET b == Inbound(scenario)[pos]
         ahead == (b.idx + 6 - lastSeq) % 6
         take == Mutant = "dedup" \/ lastSeq = 6 \/ t - lastSeqAt >= 14 \/ ahead \in 1..3
     IN /\ pos' = pos + 1
        /\ userFirst' = IF take THEN Append(userFirst, b.uid) ELSE userFirst
        /\ lastSeq' = IF take THEN b.idx ELSE lastSeq
        /\ lastSeqAt' = IF take THEN t ELSE lastSeqAt
        /\ userRpt' = IF b.copy = "repeat" THEN Append(userRpt, b.uid) ELSE userRpt
  /\ UNCHANGED <<scenario, t, slotDone, q, rfCall, rfLc, txLc, keyed, lastTraffic, hangLc, air,
                 pendingId, lastBusy, cwidStarted, cwidSafe>>

Repeated(b, lc, now) ==
  [origin |-> "repeat", kind |-> b.kind, owner |-> b.owner, idx |-> b.idx, tag |-> b.tag,
   dt |-> b.dt, ord |-> b.ord, sourceAt |-> b.at, at |-> now,
   slot |-> IF Mutant = "slot" THEN InSlot ELSE OutSlot,
   sync |-> OutSync, cc |-> IF Mutant = "cc" THEN InCC + 1 ELSE OutCC,
   lcss |-> IF b.kind = "voice" THEN Lcss(b.idx) ELSE 0, lc |-> lc]
Generated(kind, lc, now) ==
  [origin |-> "hang", kind |-> kind, owner |-> lc, idx |-> 0, tag |-> "hang",
   dt |-> IF kind = "term" THEN 2 ELSE 9, ord |-> 0, sourceAt |-> now, at |-> now,
   slot |-> OutSlot, sync |-> OutSync, cc |-> OutCC, lcss |-> 0, lc |-> lc]

Outbound ==
  /\ t % 2 = 1 /\ ~slotDone
  /\ LET ready == Len(q) > 0 /\ Head(q).at + 3 <= t
         b == IF ready THEN Head(q) ELSE Burst(0, "none", None, 0, "none", 0, FALSE, FALSE, "rf", "none")
         lc == IF b.kind = "voice" THEN IF FixOwner THEN b.owner ELSE rfLc ELSE b.owner
         hanging == ~ready /\ keyed /\ ~rfCall /\ t - lastTraffic < HangTicks
         emitted == IF ready THEN Append(air, Repeated(b, lc, t))
                    ELSE IF hanging THEN Append(air, Generated(IF FixHang THEN "term" ELSE "idle", hangLc, t))
                    ELSE IF keyed /\ rfCall THEN Append(air, Generated("gap", rfLc, t)) ELSE air
         busyOut == ready \/ hanging \/ (keyed /\ rfCall)
     IN /\ q' = IF ready THEN Tail(q) ELSE q
        /\ air' = emitted
        /\ txLc' = IF ready /\ b.kind \in {"header", "term", "voice"} THEN lc ELSE txLc
        /\ keyed' = IF busyOut THEN TRUE ELSE FALSE
        /\ lastTraffic' = IF ready THEN t ELSE lastTraffic
        /\ hangLc' = IF ready /\ b.kind = "term" THEN b.owner ELSE hangLc
        /\ lastBusy' = IF busyOut THEN t ELSE lastBusy
  /\ slotDone' = TRUE
  /\ UNCHANGED <<scenario, t, pos, rfCall, rfLc, lastSeq, lastSeqAt, userFirst, userRpt, pendingId,
                 cwidStarted, cwidSafe>>

Busy == keyed \/ rfCall \/ Len(q) > 0
CwidDue == scenario = "cwid" /\ pendingId /\ ~cwidStarted /\
           (Mutant = "cwid" \/ (~Busy /\ t - lastBusy >= QuietTicks))

StartCwid ==
  /\ CwidDue
  /\ cwidStarted' = TRUE /\ cwidSafe' = cwidSafe /\ ~Busy
  /\ UNCHANGED <<scenario, t, pos, slotDone, q, rfCall, rfLc, txLc, keyed, lastTraffic, hangLc, air,
                 lastSeq, lastSeqAt, userFirst, userRpt, pendingId, lastBusy>>

Advance ==
  /\ t < End /\ ~HasInput /\ ~CwidDue /\ (t % 2 = 0 \/ slotDone)
  /\ t' = t + 1 /\ slotDone' = FALSE
  /\ UNCHANGED <<scenario, pos, q, rfCall, rfLc, txLc, keyed, lastTraffic, hangLc, air,
                 lastSeq, lastSeqAt, userFirst, userRpt, pendingId, lastBusy, cwidStarted, cwidSafe>>

Done == t = End /\ UNCHANGED vars
Next == ReceiveRepeater \/ ReceiveUser \/ Outbound \/ StartCwid \/ Advance \/ Done
Spec == Init /\ [][Next]_vars

RepeatOrder == \A i, j \in DOMAIN air : i < j /\ air[i].origin = "repeat" /\ air[j].origin = "repeat" =>
                 air[i].ord < air[j].ord

RepeatedFields == \A i \in DOMAIN air : air[i].origin = "repeat" =>
  LET b == Inbound(scenario)[air[i].ord]
  IN /\ air[i].tag = b.tag /\ air[i].dt = b.dt /\ air[i].cc = OutCC /\ air[i].sync = OutSync
     /\ (b.kind = "voice" => air[i].lcss = Lcss(b.idx))

SlotTiming == \A i \in DOMAIN air : air[i].origin = "repeat" =>
                air[i].slot = OutSlot /\ air[i].at = air[i].sourceAt + 3

\* TS 102 361-1 7.1.3.0 and 9.1.2: B-E of the superframe started by A carry one call's embedded LC.
EmbeddedOwner == \A i \in DOMAIN air : air[i].origin = "repeat" /\ air[i].kind = "voice" /\ air[i].idx = 0 =>
                    air[i].lc = air[i].owner

\* TS 102 361-2 5.1.1.3 and TS 102 361-1 G.2.2: call hangtime carries Terminator-with-LC PDUs.
HangUsesTerm == scenario = "hang" =>
  \A i \in DOMAIN air : air[i].origin = "hang" /\ air[i].kind # "gap" =>
    air[i].kind = "term" /\ air[i].lc = Alpha

UserNoDuplicates ==
  /\ Cardinality({userFirst[i] : i \in DOMAIN userFirst}) = Len(userFirst)
  /\ Cardinality({userRpt[i] : i \in DOMAIN userRpt}) = Len(userRpt)

UserFallback == scenario = "user" /\ pos > Len(User) =>
  {userFirst[i] : i \in DOMAIN userFirst} = ExpectedUser /\
  {userRpt[i] : i \in DOMAIN userRpt} = ExpectedUser

UserRoleWiring ==
  /\ UserMap("TS", 0, 1, 1) = [ts |-> 1, txSync |-> "TS1", rxSync |-> "TS2", cc2 |-> None]
  /\ UserMap("BS", 1, 1, 7) = [ts |-> 2, txSync |-> "MS", rxSync |-> "BS", cc2 |-> 7]

CwidNeverPreempts == cwidSafe
CwidRunsAfterTraffic == scenario = "cwid" /\ t = End => cwidStarted
DistinctCollisionRepeats == scenario = "echo" /\ t = 3 /\ slotDone =>
  \E i \in DOMAIN air : air[i].tag = "hash-collision"
====
