\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
--------------------------- MODULE T3Remaining ---------------------------
EXTENDS Integers, Naturals, TLC

CONSTANTS Scenarios, Fix, Break

VARIABLES scenario, pc, learned, resolved, huntIdx, tuned, voteOn, voteHeard,
          homeLevel, adjacentLevel, moved, authOk, authState, access, service,
          payload, dataReady, linger, now, answered, registered

vars == <<scenario, pc, learned, resolved, huntIdx, tuned, voteOn, voteHeard,
          homeLevel, adjacentLevel, moved, authOk, authState, access, service,
          payload, dataReady, linger, now, answered, registered>>

Mutant == Break /\ ~Fix

Init ==
  /\ scenario \in Scenarios
  /\ pc = 0
  /\ learned = {}
  /\ resolved = "none"
  /\ huntIdx = 0
  /\ tuned = "none"
  /\ voteOn = FALSE
  /\ voteHeard = FALSE
  /\ homeLevel = -100
  /\ adjacentLevel = -90
  /\ moved = FALSE
  /\ authOk = FALSE
  /\ authState = "unchanged"
  /\ access = "idle"
  /\ service = "none"
  /\ payload = FALSE
  /\ dataReady = FALSE
  /\ linger = 0
  /\ now = 0
  /\ answered = FALSE
  /\ registered = TRUE

\* t3_learn_clear, t3_learn_add and t3_plan_lookup: learned entries precede
\* the programmed flexible table and the Annex C fixed formula.
PlanClear ==
  /\ scenario = "plan" /\ pc = 0
  /\ learned' = {}
  /\ pc' = 1
  /\ UNCHANGED <<resolved, huntIdx, tuned, voteOn, voteHeard, homeLevel,
                  adjacentLevel, moved, authOk, authState, access, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

PlanAdd ==
  /\ scenario = "plan" /\ pc = 1
  /\ learned' = {7}
  /\ pc' = 2
  /\ UNCHANGED <<resolved, huntIdx, tuned, voteOn, voteHeard, homeLevel,
                  adjacentLevel, moved, authOk, authState, access, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

PlanLookup ==
  /\ scenario = "plan" /\ pc = 2
  /\ resolved' = IF Mutant THEN "table" ELSE "learned"
  /\ pc' = 3
  /\ UNCHANGED <<learned, huntIdx, tuned, voteOn, voteHeard, homeLevel,
                  adjacentLevel, moved, authOk, authState, access, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

\* row_lookup and chan_lookup: after learned/table/fixed and a direct control
\* row miss, accept either per-slot programmed number for the same carrier.
ChannelLookup ==
  /\ scenario = "channel" /\ pc = 0
  /\ resolved' = IF Mutant THEN "none" ELSE "per-slot"
  /\ pc' = 1
  /\ UNCHANGED <<learned, huntIdx, tuned, voteOn, voteHeard, homeLevel,
                  adjacentLevel, moved, authOk, authState, access, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

\* hunt_candidate, hunt_next and enter_hunt: skip unusable rows, try an
\* adjacent TSCC before programmed rows, and dwell on the selected row.
HuntNext ==
  /\ scenario = "hunt" /\ pc = 0
  /\ huntIdx' = 2
  /\ tuned' = IF Mutant THEN "invalid" ELSE "adjacent-valid"
  /\ pc' = 1
  /\ UNCHANGED <<learned, resolved, voteOn, voteHeard, homeLevel,
                  adjacentLevel, moved, authOk, authState, access, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

\* on_mass_reg: a non-matching Mask is ignored; a later applicable broadcast
\* schedules registration inside its window.
MassIgnore ==
  /\ scenario = "mass" /\ pc = 0
  /\ access' = IF Mutant THEN "scheduled" ELSE "idle"
  /\ pc' = 1
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

MassSchedule ==
  /\ scenario = "mass" /\ pc = 1
  /\ access' = "scheduled"
  /\ service' = "register"
  /\ pc' = 2
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, payload,
                  dataReady, linger, now, answered, registered, scenario>>

\* adj_note, maybe_vote, on_vote, vote_better, vote_end and t3_ms_level.
VoteBegin ==
  /\ scenario = "vote" /\ pc = 0 /\ access = "idle"
  /\ voteOn' = TRUE
  /\ pc' = 1
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteHeard, homeLevel,
                  adjacentLevel, moved, authOk, authState, access, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

VoteHear ==
  /\ scenario = "vote" /\ pc = 1
  /\ voteHeard' = ~Mutant
  /\ pc' = 2
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, homeLevel,
                  adjacentLevel, moved, authOk, authState, access, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

VoteEnd ==
  /\ scenario = "vote" /\ pc = 2
  /\ moved' = IF Mutant THEN TRUE ELSE voteHeard /\ adjacentLevel >= homeLevel + 3
  /\ voteOn' = FALSE
  /\ pc' = 3
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteHeard, homeLevel,
                  adjacentLevel, authOk, authState, access, service, payload,
                  dataReady, linger, now, answered, registered, scenario>>

\* authorized, challenge_tscc, on_tscc_auth, t3_ms_set_stunned and
\* t3_ms_set_killed: a state-changing command is applied only after the
\* response to the outstanding challenge matches.
Authorize ==
  /\ scenario = "auth" /\ pc = 0
  /\ authOk' = TRUE
  /\ pc' = 1
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authState, access, service,
                  payload, dataReady, linger, now, answered, registered, scenario>>

AuthResponse ==
  /\ scenario = "auth" /\ pc = 1
  /\ authState' = IF authOk \/ Mutant THEN "changed" ELSE "unchanged"
  /\ authOk' = IF Mutant THEN FALSE ELSE authOk
  /\ pc' = 2
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, access, service, payload,
                  dataReady, linger, now, answered, registered, scenario>>

\* may_send, may_ask, t3_ms_request, t3_ms_sdata, t3_ms_pdata,
\* t3_ms_pdata_ip, on_upload, on_ip_ask, on_grant, on_payload, deliver,
\* t3_ms_activity, t3_ms_call_burst, t3_ms_can_talk, t3_ms_data_ready,
\* t3_ms_data_done, t3_ms_data_heard and t3_ms_end_call.
DataRequest ==
  /\ scenario = "data" /\ pc = 0
  /\ access' = "waiting"
  /\ service' = "packet"
  /\ pc' = 1
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, payload,
                  dataReady, linger, now, answered, registered, scenario>>

DataGrant ==
  /\ scenario = "data" /\ pc = 1
  /\ access' = "granted"
  /\ payload' = TRUE
  /\ dataReady' = ~Mutant
  /\ pc' = 2
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, service,
                  linger, now, answered, registered, scenario>>

DataDone ==
  /\ scenario = "data" /\ pc = 2
  /\ linger' = now + 5
  /\ pc' = 3
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, access,
                  service, payload, dataReady, now, answered, registered, scenario>>

DataHeard ==
  /\ scenario = "data" /\ pc = 3
  /\ now' = now + 3
  /\ linger' = now + 8
  /\ pc' = 4
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, access,
                  service, payload, dataReady, answered, registered, scenario>>

\* t3_ms_sdata_poll, t3_ms_rx, udt_rx, udt_done, on_poll, answer and finish.
PollRequest ==
  /\ scenario = "poll" /\ pc = 0
  /\ access' = "waiting"
  /\ service' = "poll"
  /\ pc' = 1
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, payload,
                  dataReady, linger, now, answered, registered, scenario>>

PollComplete ==
  /\ scenario = "poll" /\ pc = 1
  /\ answered' = ~Mutant
  /\ access' = "idle"
  /\ pc' = 2
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, service,
                  payload, dataReady, linger, now, registered, scenario>>

\* t3_ms_groups_changed: an accepted registration becomes stale after the
\* configured talkgroup set changes so the new list is registered once.
GroupsChanged ==
  /\ scenario = "groups" /\ pc = 0
  /\ registered' = Mutant
  /\ pc' = 1
  /\ UNCHANGED <<learned, resolved, huntIdx, tuned, voteOn, voteHeard,
                  homeLevel, adjacentLevel, moved, authOk, authState, access,
                  service, payload, dataReady, linger, now, answered, scenario>>

Next == PlanClear \/ PlanAdd \/ PlanLookup \/ ChannelLookup \/ HuntNext \/ MassIgnore \/ MassSchedule \/
        VoteBegin \/ VoteHear \/ VoteEnd \/
        Authorize \/ AuthResponse \/ DataRequest \/ DataGrant \/ DataDone \/ DataHeard \/
        PollRequest \/ PollComplete \/ GroupsChanged

Spec == Init /\ [][Next]_vars

PlanPriority == scenario # "plan" \/ pc < 3 \/ resolved = "learned"
ChannelFallback == scenario # "channel" \/ pc = 0 \/ resolved = "per-slot"
HuntUsesCandidate == scenario # "hunt" \/ pc = 0 \/ tuned = "adjacent-valid"
MassMask == scenario # "mass" \/ pc = 0 \/ ((pc = 1 => access = "idle") /\ (pc >= 2 => access = "scheduled"))
VoteOnlyAfterMatch == scenario # "vote" \/ ~moved \/ (voteHeard /\ adjacentLevel >= homeLevel + 3)
AuthenticatedChanges == scenario # "auth" \/ authState # "changed" \/ authOk
DataFollowsGrant == scenario # "data" \/ ~dataReady \/ (payload /\ access = "granted")
DataLingerExtended == scenario # "data" \/ pc < 4 \/ linger = now + 5
PollCompletes == scenario # "poll" \/ pc < 2 \/ (answered /\ access = "idle")
GroupChangeInvalidates == scenario # "groups" \/ pc = 0 \/ ~registered

=============================================================================
