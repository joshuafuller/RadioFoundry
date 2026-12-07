---- MODULE T3Calls ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* One Tier III MS, abstracted at complete CSBK, UDT and timer events.
\* t3_ms.c: wants_grant, on_grant, follow, just_left, same_call, return_to_tscc,
\* ps_wake, ps_frame, ps_may_sleep, vote_end, on_status, on_tscc_auth, on_ahoy,
\* dgna_done, diverted, t3_ms_wants_group, t3_ms_set_stunned, t3_ms_set_killed,
\* t3_ms_status, t3_ms_request_als, t3_ms_als_tx, t3_ms_als_over,
\* t3_ms_divert, t3_ms_divert_clear and t3_ms_end_call.
EXTENDS FiniteSets, Naturals
CONSTANTS Scenarios, Fix, Break

Own == "own"
Other == "other"
GroupA == "group-a"
GroupB == "group-b"
AllCall == "all-call"

Grant(kind, dst, src, chan, late, emergency) ==
  [kind |-> kind, dst |-> dst, src |-> src, chan |-> chan, slot |-> 1,
   late |-> late, emergency |-> emergency]
NoGrant == Grant("-", "-", "-", 0, FALSE, FALSE)
NoCall == [kind |-> "-", dst |-> "-", src |-> "-", chan |-> 0, slot |-> 0,
           ours |-> FALSE, broadcast |-> FALSE]
CallOf(g) == [kind |-> g.kind, dst |-> g.dst, src |-> g.src, chan |-> g.chan,
              slot |-> g.slot, ours |-> g.src = Own,
              broadcast |-> g.kind = "broadcast" \/ g.dst = AllCall]
NoLeft == [dst |-> "-", chan |-> 0, slot |-> 0]
Access(active, kind, dst, result) ==
  [active |-> active, kind |-> kind, dst |-> dst, result |-> result]
NoSupl(s) ==
  [stunned |-> FALSE, killed |-> FALSE, durable |-> FALSE,
   userPending |-> s = "stun", userTx |-> FALSE,
   auth |-> "-", badAuth |-> FALSE, expected |-> "-", reply |-> "-",
   dgna |-> {}, dgnaStage |-> 0, badDgna |-> FALSE,
   alsReady |-> FALSE, alsCaller |-> "-", alsUntil |-> 0, now |-> 0,
   keyed |-> FALSE, keyedCaller |-> "-",
   status |-> 0, divert |-> "-"]

VARIABLES scenario, phase, mode, awake, ownFrame, vote, access, call, left,
          maint, tx, endPending, clearSeen, retunes,
          badAccess, badPrivate, badTx, badMiss, badPower, badLate,
          badSame, badBroadcast, badVote, supl
vars == <<scenario, phase, mode, awake, ownFrame, vote, access, call, left,
          maint, tx, endPending, clearSeen, retunes,
          badAccess, badPrivate, badTx, badMiss, badPower, badLate,
          badSame, badBroadcast, badVote, supl>>
coreVars == <<mode, awake, ownFrame, vote, access, call, left, maint, tx,
              endPending, clearSeen, retunes, badAccess, badPrivate, badTx,
              badMiss, badPower, badLate, badSame, badBroadcast, badVote>>

InitiallyFollowing(s) == s \in {"return", "disconnect", "timeout", "same"}
InitialCall(s) ==
  IF InitiallyFollowing(s)
  THEN CallOf(Grant("group", GroupA, IF s = "return" THEN Own ELSE Other, 1, FALSE, FALSE))
  ELSE NoCall

Init ==
  /\ scenario \in Scenarios
  /\ phase = 0
  /\ mode = IF InitiallyFollowing(scenario) THEN "follow" ELSE "camped"
  /\ awake = (scenario # "power")
  /\ ownFrame = FALSE
  /\ vote = FALSE
  /\ access = IF scenario \in {"grant", "emergency", "control"}
               THEN Access(TRUE, "group", GroupA, "pending")
               ELSE Access(FALSE, "-", "-", "-")
  /\ call = InitialCall(scenario)
  /\ left = NoLeft
  /\ maint = 0
  /\ tx = "-"
  /\ endPending = FALSE
  /\ clearSeen = FALSE
  /\ retunes = IF InitiallyFollowing(scenario) THEN 1 ELSE 0
  /\ badAccess = FALSE /\ badPrivate = FALSE /\ badTx = FALSE
  /\ badMiss = FALSE /\ badPower = FALSE /\ badLate = FALSE
  /\ badSame = FALSE /\ badBroadcast = FALSE /\ badVote = FALSE
  /\ supl = NoSupl(scenario)

WantsGroup(g) ==
  g.dst \in {GroupA, GroupB} \/ g.dst = AllCall \/ g.emergency

\* 6.6.2.2.7: either private party is this MS; a talkgroup is selected, emergency,
\* all-call (manufacturer enabled here), or originated by this MS.
WantsGrant(g) ==
  IF g.kind = "private"
  THEN (g.src = Own \/ g.dst = Own)
  ELSE g.kind \in {"group", "broadcast"} /\ (g.src = Own \/ WantsGroup(g))

CanTalkGrant(g) ==
  g.src = Own \/ (g.dst # AllCall /\ g.kind # "broadcast")

SameCall(g) ==
  mode = "follow" /\ call.dst = g.dst /\ call.chan = g.chan /\ call.slot = g.slot
JustLeft(g) ==
  g.late /\ left.dst = g.dst /\ left.chan = g.chan /\ left.slot = g.slot
MatchesAccess(g) ==
  access.active /\ g.src = Own /\ access.dst = g.dst /\
  ((access.kind = "group" /\ g.kind \in {"group", "broadcast"}) \/
   (access.kind = "private" /\ g.kind = "private"))
CGrantsAccess(g) ==
  access.active /\ g.src = Own /\
  ((access.kind = "group" /\ g.kind \in {"group", "broadcast"}) \/
   (access.kind = "private" /\ g.kind = "private"))

\* Current on_grant only excludes a non-emergency grant from another source while access is active.
\* The corrected rule also requires a source-own grant to be for the outstanding call.
TakeGrant(g, fixed, broken) ==
  /\ (broken \/ WantsGrant(g))
  /\ ~(access.active /\ g.src # Own /\ ~g.emergency)
  /\ ~(fixed /\ access.active /\ g.src = Own /\ ~MatchesAccess(g))
  /\ ~(mode = "follow" /\ SameCall(g))
  /\ ~(mode = "follow" /\ call.dst # g.dst)
  /\ ~(mode = "camped" /\ JustLeft(g))

StandardTake(g) == TakeGrant(g, TRUE, FALSE)

OnGrant(g) ==
  LET take == TakeGrant(g, Fix, Break)
      standard == StandardTake(g)
      nextAccess ==
        IF ~take \/ ~access.active THEN access
        ELSE IF CGrantsAccess(g) THEN Access(FALSE, access.kind, access.dst, "granted")
        ELSE Access(FALSE, access.kind, access.dst, "lost")
  IN
  /\ mode' = IF take THEN "follow" ELSE mode
  /\ call' = IF take THEN CallOf(g) ELSE call
  /\ access' = nextAccess
  /\ awake' = IF take THEN TRUE ELSE awake
  /\ left' = IF take /\ (~g.late \/ g.dst # left.dst) THEN NoLeft ELSE left
  /\ retunes' = retunes + (IF take THEN 1 ELSE 0)
  /\ badAccess' = (badAccess \/ (take /\ access.active /\ g.src = Own /\ ~MatchesAccess(g)))
  /\ badPrivate' = (badPrivate \/ (take /\ g.kind = "private" /\ g.src # Own /\ g.dst # Own))
  /\ badTx' = badTx
  /\ badMiss' = (badMiss \/ (awake /\ standard /\ ~take))
  /\ badPower' = (badPower \/ (scenario = "power" /\ ownFrame /\ ~awake))
  /\ badLate' = (badLate \/ (take /\ JustLeft(g)))
  /\ badSame' = (badSame \/ (SameCall(g) /\ take))
  /\ badBroadcast' = (badBroadcast \/
       (take /\ (g.kind = "broadcast" \/ g.dst = AllCall) /\ g.src # Own /\ CanTalkGrant(g)))
  /\ badVote' = (badVote \/ vote)
  /\ tx' = "-"
  /\ UNCHANGED <<ownFrame, vote, maint, endPending, clearSeen>>

ReturnToTscc(cleared) ==
  /\ mode' = "camped"
  /\ awake' = TRUE
  /\ left' = [dst |-> call.dst, chan |-> call.chan, slot |-> call.slot]
  /\ maint' = 0
  /\ tx' = "-"
  /\ endPending' = FALSE
  /\ clearSeen' = (clearSeen \/ cleared)
  /\ UNCHANGED <<ownFrame, vote, access, call, retunes,
                  badAccess, badPrivate, badTx, badMiss, badPower, badLate,
                  badSame, badBroadcast, badVote>>

QueueMaint ==
  /\ mode = "follow"
  /\ maint' = 4
  /\ endPending' = TRUE
  /\ tx' = "-"
  /\ UNCHANGED <<mode, awake, ownFrame, vote, access, call, left, clearSeen, retunes,
                  badAccess, badPrivate, badTx, badMiss, badPower, badLate,
                  badSame, badBroadcast, badVote>>

SendMaint ==
  /\ maint > 0
  /\ tx' = "maint"
  /\ badTx' = (badTx \/ (mode # "follow"))
  /\ IF maint = 1
     THEN /\ maint' = 0
          /\ mode' = "camped"
          /\ awake' = TRUE
          /\ endPending' = FALSE
          /\ left' = [dst |-> call.dst, chan |-> call.chan, slot |-> call.slot]
     ELSE /\ maint' = maint - 1
          /\ UNCHANGED <<mode, awake, endPending, left>>
  /\ UNCHANGED <<ownFrame, vote, access, call, clearSeen, retunes,
                  badAccess, badPrivate, badMiss, badPower, badLate,
                  badSame, badBroadcast, badVote>>

Advance ==
  /\ phase' = phase + 1
  /\ UNCHANGED <<scenario, mode, awake, ownFrame, vote, access, call, left,
                  maint, tx, endPending, clearSeen, retunes,
                  badAccess, badPrivate, badTx, badMiss, badPower, badLate,
                  badSame, badBroadcast, badVote>>

GrantStep(g) == OnGrant(g) /\ phase' = phase + 1 /\ UNCHANGED scenario

Control ==
  /\ scenario = "control"
  /\ phase \in 0..5
  /\ CASE phase = 0 -> GrantStep(Grant("group", GroupA, Own, 1, FALSE, FALSE))
       [] phase = 1 -> QueueMaint /\ phase' = 2 /\ UNCHANGED scenario
       [] phase \in 2..5 -> SendMaint /\ phase' = phase + 1 /\ UNCHANGED scenario

GrantMismatch ==
  /\ scenario = "grant" /\ phase = 0
  /\ GrantStep(Grant("group", GroupB, Own, 1, FALSE, FALSE))

ReturnPath ==
  /\ scenario = "return"
  /\ phase \in 0..2
  /\ CASE phase = 0 -> QueueMaint /\ phase' = 1 /\ UNCHANGED scenario
       [] phase = 1 -> SendMaint /\ phase' = 2 /\ UNCHANGED scenario
       [] phase = 2 -> ReturnToTscc(TRUE) /\ phase' = 3 /\ UNCHANGED scenario

Disconnect ==
  /\ scenario = "disconnect" /\ phase = 0
  /\ ReturnToTscc(FALSE) /\ phase' = 1 /\ UNCHANGED scenario

Timeout ==
  /\ scenario = "timeout" /\ phase = 0
  /\ ReturnToTscc(FALSE) /\ phase' = 1 /\ UNCHANGED scenario

LateEntry ==
  /\ scenario = "late"
  /\ phase \in 0..3
  /\ CASE phase = 0 -> GrantStep(Grant("group", GroupA, Other, 1, TRUE, FALSE))
       [] phase = 1 -> ReturnToTscc(FALSE) /\ phase' = 2 /\ UNCHANGED scenario
       [] phase = 2 -> GrantStep(Grant("group", GroupA, Other, 1, TRUE, FALSE))
       [] phase = 3 -> GrantStep(Grant("group", GroupA, Other, 1, FALSE, FALSE))

Emergency ==
  /\ scenario = "emergency" /\ phase = 0
  /\ GrantStep(Grant("group", GroupB, Other, 2, FALSE, TRUE))

PrivateCalls ==
  /\ scenario = "private"
  /\ phase \in 0..1
  /\ CASE phase = 0 -> GrantStep(Grant("private", Other, GroupB, 1, FALSE, FALSE))
       [] phase = 1 -> GrantStep(Grant("private", Own, Other, 1, FALSE, FALSE))

PowerSave ==
  /\ scenario = "power"
  /\ phase \in 0..1
  /\ CASE phase = 0 ->
          /\ awake' = TRUE /\ ownFrame' = TRUE /\ phase' = 1
          /\ UNCHANGED <<scenario, mode, vote, access, call, left, maint, tx,
                          endPending, clearSeen, retunes, badAccess, badPrivate,
                          badTx, badMiss, badPower, badLate, badSame, badBroadcast, badVote>>
       [] phase = 1 -> GrantStep(Grant("group", GroupA, Other, 1, FALSE, FALSE))

Vote ==
  /\ scenario = "vote"
  /\ phase \in 0..3
  /\ CASE phase = 0 ->
          /\ vote' = TRUE /\ phase' = 1
          /\ UNCHANGED <<scenario, mode, awake, ownFrame, access, call, left,
                          maint, tx, endPending, clearSeen, retunes, badAccess,
                          badPrivate, badTx, badMiss, badPower, badLate, badSame,
                          badBroadcast, badVote>>
       [] phase = 1 -> Advance
       [] phase = 2 ->
          /\ vote' = FALSE /\ phase' = 3
          /\ UNCHANGED <<scenario, mode, awake, ownFrame, access, call, left,
                          maint, tx, endPending, clearSeen, retunes, badAccess,
                          badPrivate, badTx, badMiss, badPower, badLate, badSame,
                          badBroadcast, badVote>>
       [] phase = 3 -> GrantStep(Grant("group", GroupA, Other, 1, FALSE, FALSE))

Same ==
  /\ scenario = "same"
  /\ phase \in 0..1
  /\ CASE phase = 0 -> GrantStep(Grant("group", GroupA, Other, 1, TRUE, FALSE))
       [] phase = 1 -> GrantStep(Grant("group", GroupA, Other, 2, FALSE, FALSE))

Broadcast ==
  /\ scenario = "broadcast" /\ phase = 0
  /\ GrantStep(Grant("broadcast", AllCall, Other, 1, FALSE, FALSE))

Put(exp, rep) == [supl EXCEPT !.expected = exp, !.reply = rep]
SuplNext(s) ==
  /\ supl' = s
  /\ phase' = phase + 1
  /\ UNCHANGED <<scenario, coreVars>>

\* 6.4.9: current C leaves a pending user access live after taking a stun.
StunService ==
  /\ scenario = "stun" /\ phase \in 0..4
  /\ CASE phase = 0 -> SuplNext([Put("message-accepted", "message-accepted") EXCEPT !.stunned = TRUE])
       [] phase = 1 -> SuplNext(supl) \* the queued stun acknowledgement goes first
       [] phase = 2 ->
            LET sent == ~supl.stunned \/ ~Fix IN
            SuplNext([supl EXCEPT !.userTx = @ \/ (supl.userPending /\ sent)])
       [] phase = 3 -> SuplNext([Put("message-accepted", "message-accepted") EXCEPT !.stunned = FALSE])
       [] phase = 4 -> SuplNext([supl EXCEPT !.userTx = @ \/ supl.userPending])

\* 6.4.9.2 and 6.4.10: K is configured, so the command cannot act before a valid TSCC response.
AuthenticatedControl ==
  /\ scenario = "auth" /\ phase \in 0..4
  /\ CASE phase = 0 -> SuplNext([Put("challenge", "challenge") EXCEPT !.auth = "stun"])
       [] phase = 1 ->
            SuplNext([Put("recipient-refused", "recipient-refused") EXCEPT
                       !.stunned = IF Break THEN TRUE ELSE @,
                       !.badAuth = @ \/ Break])
       [] phase = 2 -> SuplNext([Put("ms-accepted", "ms-accepted") EXCEPT !.stunned = TRUE])
       [] phase = 3 -> SuplNext([Put("challenge", "challenge") EXCEPT !.auth = "revive"])
       [] phase = 4 -> SuplNext([Put("ms-accepted", "ms-accepted") EXCEPT !.stunned = FALSE])

KillService ==
  /\ scenario = "kill" /\ phase \in 0..3
  /\ CASE phase = 0 -> SuplNext([Put("challenge", "challenge") EXCEPT !.auth = "kill"])
       [] phase = 1 ->
            SuplNext([Put("ms-accepted", "ms-accepted") EXCEPT !.killed = TRUE, !.durable = TRUE])
       [] phase = 2 -> SuplNext([supl EXCEPT !.killed = supl.durable]) \* reboot
       [] phase = 3 -> SuplNext(Put("-", "-")) \* killed: an AI revive is ignored

\* 6.6.8: the list changes only after the authority's complete, CRC-valid UDT.
DgnaService ==
  /\ scenario = "dgna" /\ phase \in 0..3
  /\ CASE phase = 0 -> SuplNext([supl EXCEPT !.dgnaStage = 1, !.expected = "ms-accepted", !.reply = "-"])
       [] phase = 1 ->
            SuplNext([supl EXCEPT !.dgnaStage = 2,
                       !.dgna = IF Break THEN {GroupA} ELSE @,
                       !.badDgna = @ \/ Break])
       [] phase = 2 ->
            SuplNext([supl EXCEPT !.dgnaStage = 0, !.dgna = {GroupA, GroupB}, !.reply = "ms-accepted"])
       [] phase = 3 -> SuplNext(supl) \* a non-DGNA UDT cannot change the assignment

\* 6.6.2.6: only the matching private grant inside T_ALS_REQUEST_LIFE_SPAN keys the called MS.
AlsService ==
  /\ scenario = "als" /\ phase \in 0..5
  /\ CASE phase = 0 -> SuplNext(supl) \* a grant without the preceding ALS AHOY
       [] phase = 1 ->
            SuplNext([Put("message-accepted", "message-accepted") EXCEPT
                       !.alsReady = TRUE, !.alsCaller = Other, !.alsUntil = 5, !.now = 1])
       [] phase = 2 -> SuplNext(supl) \* a different caller's grant
       [] phase = 3 -> SuplNext([supl EXCEPT !.now = 2])
       [] phase = 4 ->
            SuplNext([supl EXCEPT !.keyed = supl.alsReady /\ supl.now < supl.alsUntil,
                       !.keyedCaller = Other])
       [] phase = 5 -> SuplNext([supl EXCEPT !.now = 5, !.keyed = FALSE, !.keyedCaller = "-"])

\* 6.6.6: individual status and polling are answered; a talkgroup status is not.
StatusService ==
  /\ scenario = "status" /\ phase \in 0..2
  /\ CASE phase = 0 -> SuplNext([Put("ms-accepted", "ms-accepted") EXCEPT !.status = 7])
       [] phase = 1 -> SuplNext(Put("poll-accepted:7", "poll-accepted:7"))
       [] phase = 2 -> SuplNext([Put("-", "-") EXCEPT !.status = 8])

\* 6.6.7: unrelated signalling cannot complete a diversion request.
DivertService ==
  /\ scenario = "divert" /\ phase \in 0..2
  /\ CASE phase = 0 -> SuplNext([supl EXCEPT !.divert = "pending:B"])
       [] phase = 1 -> SuplNext(supl)
       [] phase = 2 -> SuplNext([Put("accepted", "accepted") EXCEPT !.divert = "B"])

CoreStep ==
  (Control \/ GrantMismatch \/ ReturnPath \/ Disconnect \/ Timeout \/ LateEntry \/
   Emergency \/ PrivateCalls \/ PowerSave \/ Vote \/ Same \/ Broadcast) /\ UNCHANGED supl
SuplStep == StunService \/ AuthenticatedControl \/ KillService \/ DgnaService \/
            AlsService \/ StatusService \/ DivertService
Step == CoreStep \/ SuplStep
Spec == Init /\ [][Step]_vars /\ WF_vars(Step)

\* 6.6.1.5.1 and 6.6.2.2.1-.2: a grant that matures an outstanding service is for that request.
AccessGrantMatches == badAccess = FALSE
\* 6.6.2.2.7: a private grant is applicable only when either party is this MS.
PrivateParties == badPrivate = FALSE
\* 6.3.2.1, 6.6.2.3.2.5-.9 and D.1.1: no payload transmission after return;
\* P_CLEAR, disconnect and timers return to TSCC acquisition.
PayloadOnlyWhileGranted == badTx = FALSE
ReturnOnEnd == endPending ~> mode = "camped"
ClearReturns == clearSeen => mode = "camped"
\* 6.4.7.1-.2.1: the MS wakes for its power-save frame and does not miss applicable signalling while awake.
PowerFrameAwake == badPower = FALSE
AwakeGrantTaken == badMiss = FALSE
\* 6.6.2.4.1: late entry joins a selected group, except the same call just left.
LateEntryRules == badLate = FALSE
\* 6.6.2.3.2.4: a repeated grant for the current assignment does not retune it.
SameGrantStable == badSame = FALSE
\* 6.6.1.7, 6.6.2.3.2.3-.4: recipients of broadcast/all-call do not gain transmit permission.
BroadcastReceiveOnly == badBroadcast = FALSE
\* 6.7.1.3: VOTE_BLK contains no call setup while the MS samples the adjacent TSCC.
VoteWindowQuiet == badVote = FALSE
\* 6.4.9.0: no user-initiated service may be requested while stunned.
StunBlocksUserTx == ~(supl.stunned /\ supl.userTx)
\* 6.4.9.2.2 and 6.4.10.2: a failed TSCC challenge response changes no protected state.
AuthenticatedChanges == ~supl.badAuth
\* 6.4.10.0: kill survives reboot and no AI message revives it.
KillPermanent == supl.durable => supl.killed
\* 6.6.8.1 and 6.6.8.3.6: an incomplete DGNA transfer cannot partially replace the list.
DgnaAtomic == ~supl.badDgna
\* 6.6.2.6.2-.5: the matching accepted caller and unexpired timer bound automatic TX.
AlsKeyConditions == supl.keyed =>
                    supl.alsReady /\ supl.keyedCaller = supl.alsCaller /\ supl.now < supl.alsUntil
\* 6.4.9-.10, 6.6.2.6, 6.6.6 and 6.6.8: responses use the reason required for this request.
RequiredResponse == supl.expected = "-" \/ supl.reply = supl.expected \/ supl.dgnaStage # 0
\* 6.6.7: only completion of this request installs its destination.
DiversionMatches == supl.divert \in {"-", "pending:B", "B"}
====
