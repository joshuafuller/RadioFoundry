---- MODULE Wake ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Tier II, BS-established timing, one MS and one slot. From core/dmr/call/dmr_call.c:
\* dmr_call_ptt, tx_ptt_pressed/released, tx_access, tx_wakeup, tx_poll, tx_rewake,
\* tx_start_voice/data, tx_finished, data_end, dmr_call_data_tx, on_event, handle_event,
\* rx_burst, cc_other, repeater_up, dmo_timing and dmr_call_poll.
\* A time unit is one 30 ms slot. A queued local wake gets its own slot within a frame.
\* A sent burst is delivered or lost in that slot. Consecutive missed outbound bursts can delay
\* qualification. A later BS burst can qualify any open wake attempt. Voice/data lists and drain are shortened
\* to representative slots. LBT has already cleared (impolite voice or admitted data).
EXTENDS Naturals
CONSTANTS
  \* @type: Str;
  Scenario,
  \* @type: Int;
  MaxTries,
  \* @type: Bool;
  Losses,
  \* @type: Bool;
  FixTimer,
  \* @type: Bool;
  FixBudget,
  \* @type: Bool;
  FixDrop,
  \* @type: Bool;
  FixCC,
  \* @type: Bool;
  Break
VARIABLES
  \* @typeAlias: wakestate = { phase: Str, data: Bool, ptt: Bool, tries: Int, rewoken: Bool, permit: Bool,
  \*          sent: Bool, fresh: Bool, own: Bool, age: Int, heard: Int, elapsed: Int,
  \*          align: Bool, cach: Int, odd: Bool, retryWait: Int, mark: Str, result: Str };
  \* @type: $wakestate;
  r,
  \* @type: Str;
  bs,
  \* @type: Str;
  at,
  \* @type: Int;
  requests,
  \* @type: Int;
  outages
vars == <<r, bs, requests, outages, at>>
Cap(x, limit) == IF x < limit THEN x ELSE limit
\* @type: ($wakestate) => Bool;
Seen(v) == v.age < 10                         \* DMR_CALL_REPEATER_HOLD_MS = 300
Listen == IF FixTimer THEN 12 ELSE 20        \* 360 ms ETSI vs 600 ms stock
\* @type: ($wakestate) => Int;
Detect(v) == IF v.sent THEN 8 ELSE 18        \* 240 ms during voice, 540 ms before first slot
\* @type: ($wakestate) => Bool;
Sending(v) == v.phase \in {"wake", "voice", "data", "drain", "drop-drain"}
Init ==
  /\ r = [phase |-> "idle", data |-> FALSE, ptt |-> FALSE, tries |-> 0,
           rewoken |-> FALSE, permit |-> FALSE, sent |-> FALSE, fresh |-> FALSE,
           own |-> FALSE, age |-> 10, heard |-> 18, elapsed |-> 0, align |-> FALSE,
           cach |-> 0, odd |-> FALSE, retryWait |-> 0, mark |-> "init", result |-> "none"]
  /\ bs \in CASE Scenario = "monitor" -> {"other"}
              [] Scenario = "drop" -> {"ours"}
              [] Scenario \in {"permit", "timer"} -> {"sleep"}
              [] OTHER -> {"ours", "sleep"}
  /\ requests = 0 /\ outages = 0 /\ at = "unknown"

\* @type: ($wakestate, Str) => $wakestate;
Deny(v, why) ==
  [v EXCEPT !.phase = IF v.ptt /\ ~v.data THEN "denied" ELSE "idle",
     !.data = FALSE, !.result = why, !.mark = "error"]
\* @type: ($wakestate, Str) => $wakestate;
Wake(v, reason) ==
  IF FixBudget /\ v.tries >= MaxTries THEN Deny(v, "no-repeater")
  ELSE [v EXCEPT !.phase = "wake", !.tries = Cap(@ + 1, MaxTries + 1),
          !.sent = FALSE, !.fresh = FALSE, !.elapsed = 0, !.mark = reason]
\* @type: ($wakestate) => $wakestate;
Start(v) ==
  [v EXCEPT !.phase = IF v.data THEN "data" ELSE "voice", !.sent = FALSE,
     !.align = FALSE, !.elapsed = 0, !.heard = 0,
     !.mark = IF v.data THEN "data-start" ELSE "voice-start"]
\* @type: ($wakestate) => $wakestate;
Access(v) ==
  IF ~Seen(v) /\ ~Break THEN Wake(v, "wake")
  ELSE IF Scenario = "permit" /\ ~v.data /\ ~v.permit
       THEN [v EXCEPT !.phase = "permit", !.permit = TRUE, !.elapsed = 0, !.mark = "permit"]
       ELSE Start(v)
\* @type: ($wakestate, Bool) => $wakestate;
New(v, data) ==
  Access([v EXCEPT !.data = data, !.tries = 0, !.rewoken = FALSE,
            !.permit = FALSE, !.result = "none"])
\* @type: ($wakestate) => $wakestate;
Rewake(v) ==
  Access([v EXCEPT !.rewoken = TRUE, !.tries = 0, !.age = 10, !.cach = 0])

\* One input event at a time on the radio task. PTT cannot take data's state.
Request ==
  /\ r.phase = "idle" /\ ~r.ptt /\ requests < (IF Scenario = "control" THEN 2 ELSE 1)
  /\ \E d \in IF Scenario \in {"timer", "monitor", "control"} THEN BOOLEAN ELSE {FALSE} :
       /\ r' = New([r EXCEPT !.ptt = ~d], d)
       /\ requests' = requests + 1
  /\ UNCHANGED <<bs, outages, at>>
PressBehindTx ==
  /\ Scenario = "control" /\ requests < 2 /\ ~r.ptt
  /\ r.data \/ r.phase = "drain"
  /\ r' = [r EXCEPT !.ptt = TRUE, !.mark = "held-ptt"]
  /\ requests' = requests + 1 /\ UNCHANGED <<bs, outages, at>>
Release ==
  /\ r.ptt /\ (Scenario = "control" \/ r.phase = "denied")
  /\ r.phase = "voice" => r.sent
  /\ r' = [r EXCEPT !.ptt = FALSE, !.mark = "release",
             !.phase = CASE ~r.data /\ r.phase = "voice" -> "drain"
                         [] r.phase \in {"permit", "denied"} -> "idle"
                         [] OTHER -> r.phase,
             !.elapsed = IF r.phase = "voice" THEN 0 ELSE r.elapsed]
  /\ UNCHANGED <<bs, requests, outages, at>>

\* Natural hang expiry after a prior over (control), a gap in usable RF during a
\* long talk-permit hold, or a lost path after voice began. The latter two may
\* happen on a fading link; the BS does not hibernate during a valid repeated over.
\* A fade after the first over can recover. A second drop can leave the modem
\* sending on held alignment even though nothing is getting through the BS.
ChangePath ==
  /\ bs = "ours"
  /\ \/ Scenario = "control" /\ requests = 1 /\ r.phase = "idle" /\ r.result = "ok"
        /\ r.elapsed >= 167 /\ outages = 0
     \/ Losses /\ Scenario = "permit" /\ r.phase = "permit" /\ outages < MaxTries
     \/ Losses /\ Scenario = "drop" /\ r.phase = "voice" /\ r.sent /\ outages < 2
  /\ bs' = IF Scenario = "control" THEN "sleep" ELSE IF outages = 1 /\ Scenario = "drop" THEN "gone" ELSE "fade"
  /\ outages' = outages + 1
  /\ UNCHANGED <<r, requests, at>>

\* A tick's TC labels may come from retained modem timing. AT is only exported
\* to tick consumers; neither AT value qualifies the repeater in this C path.
\* The slot exchange models same-CC BS idle/sync, known wrong CC, or no BS burst.
\* @type: ($wakestate, Str) => $wakestate;
Observe(v, rf) ==
  LET b == rf \in {"ours", "other"} /\ (~Sending(v) \/ (v.phase \in {"voice", "drop-drain"} /\ ~v.odd))
      alt == IF rf \in {"ours", "other"} \/ (Sending(v) /\ v.align) THEN Cap(v.cach + 1, 4) ELSE 0
      qualified == b /\ (rf = "ours" \/ (Scenario = "monitor" /\ ~FixCC))
      held == alt = 4 /\ Seen(v) /\ v.phase = "data" /\ v.sent
  IN [v EXCEPT !.cach = alt, !.mark = "slot", !.odd = ~@,
        !.elapsed = Cap(@ + 1, IF v.phase = "idle" /\ v.result = "ok" THEN 167 ELSE 60),
        !.age = IF qualified \/ held THEN 0 ELSE Cap(@ + 1, 10),
        !.heard = IF qualified THEN 0 ELSE Cap(@ + 1, 18),
        !.fresh = @ \/ qualified, !.own = IF qualified THEN rf = "ours" ELSE @]

\* @type: ($wakestate, Str) => $wakestate;
TryAgain(v, reason) ==
  IF v.tries < MaxTries THEN Wake([v EXCEPT !.retryWait = v.elapsed], reason)
  ELSE Deny(v, "no-repeater")
\* @type: ($wakestate) => $wakestate;
ListenPoll(v) ==
  IF Seen(v) /\ v.fresh
  THEN IF v.ptt \/ v.data THEN Access(v)
       ELSE [v EXCEPT !.phase = "idle", !.mark = "short-press-answer"]
  ELSE IF v.elapsed >= (IF v.mark = "no-slot" THEN 0 ELSE Listen)
       THEN TryAgain(v, IF v.mark = "no-slot" THEN "unsent-retry" ELSE "retry")
       ELSE v
\* @type: ($wakestate) => $wakestate;
Complete(v) ==
  LET idle == [v EXCEPT !.phase = "idle", !.data = FALSE, !.result = "ok",
                     !.mark = "done", !.elapsed = 0]
  IN IF v.ptt THEN New(idle, FALSE) ELSE idle

\* TX_DONE/REJECTED is queued before wake_fn posts the radio poll. A real
\* TX_SLOT_STARTED + TX_DONE starts listening; DONE with no slot and no
\* modem TX retries immediately. A missing DONE uses the 1,500 ms guard.
\* An aligned voice rejection before its first slot can re-wake. The paired
\* stale DONE cannot open listen on the new CSBK, which is still transmitting.
\* @type: ($wakestate, Str) => $wakestate;
FinishWake(v, outcome) ==
  CASE outcome = "missing" ->
         IF v.elapsed = 50 THEN [v EXCEPT !.phase = "listen", !.elapsed = 0] ELSE v
    [] outcome = "no-slot" ->
         ListenPoll([v EXCEPT !.phase = "listen", !.elapsed = 0, !.mark = "no-slot"])
    [] OTHER ->
         ListenPoll([v EXCEPT !.phase = "listen", !.elapsed = 0, !.sent = TRUE,
                       !.mark = "wake-air"])
\* @type: ($wakestate, Str) => $wakestate;
Poll(v, outcome) ==
  CASE v.phase = "wake" -> FinishWake(v, outcome)
    [] v.phase = "listen" -> ListenPoll(v)
    [] v.phase = "permit" ->
         IF ~Seen(v) THEN Access([v EXCEPT !.permit = FALSE])
         ELSE IF v.elapsed >= 14 THEN Start(v) ELSE v    \* up to 400 ms (rounded)
    [] v.phase = "voice" ->
         IF v.ptt /\ v.heard >= Detect(v) /\ (~v.rewoken \/ FixDrop)
         THEN IF ~v.sent THEN IF v.rewoken THEN Deny(v, "no-repeater") ELSE Rewake(v)
              ELSE [v EXCEPT !.phase = "drop-drain", !.elapsed = 0, !.mark = "drop"]
         ELSE IF ~v.sent /\ v.elapsed >= 51 THEN
                IF ~v.rewoken /\ v.ptt THEN Rewake(v) ELSE Deny(v, "rejected")
              ELSE v
    [] v.phase = "drop-drain" /\ v.elapsed >= 2 ->
         IF v.rewoken THEN Deny(v, "no-repeater")
         ELSE IF v.ptt THEN Rewake(v) ELSE Complete(v)
    [] v.phase = "drain" /\ v.elapsed >= 2 -> Complete(v)
    [] v.phase = "idle" /\ v.ptt -> New(v, FALSE)  \* data_end retries the held PTT
    [] v.phase = "data" ->
         IF v.sent /\ v.elapsed >= 12 THEN Complete(v)
         ELSE IF ~v.sent /\ v.elapsed >= 51 THEN Deny(v, "rejected") ELSE v
    [] OTHER -> v

Slot ==
  \E outcome \in IF r.phase # "wake" THEN {"none"}
                 ELSE IF Losses /\ Scenario = "timer" THEN {"hit", "lost", "no-slot", "missing"}
                 ELSE {"hit"} :
  \E missed \in IF Losses /\ Scenario = "timer" /\ bs = "ours" THEN BOOLEAN ELSE {FALSE} :
    LET rf == IF bs \in {"sleep", "fade"} /\ outcome = "hit" THEN "ours" ELSE bs
        v == Observe(r, IF missed THEN "fade" ELSE bs)
        media == r.phase \in {"voice", "data"} /\
                 r.odd /\ (r.align \/ bs \in {"ours", "other"})
        air == IF media THEN [v EXCEPT !.sent = TRUE, !.align = TRUE,
                                 !.heard = IF r.phase = "voice" /\ ~r.sent THEN 0 ELSE @,
                                 !.mark = "payload-air"] ELSE v
    IN /\ r' = Poll(air, outcome)
       /\ bs' = rf
       /\ at' \in IF bs \in {"ours", "other"} \/ (Sending(r) /\ r.align) THEN {"idle", "busy"} ELSE {"unknown"}
       /\ UNCHANGED <<requests, outages>>
Next == Request \/ PressBehindTx \/ Release \/ ChangePath \/ Slot
Spec == Init /\ [][Next]_vars /\ WF_vars(Slot)

\* TS 102 361-1 5.2.2.2.1, .3: "If the MS matches its Colour Code and determines
\* the slotting structure"; .5: "after successfully activating the BS outbound".
\* TS 102 361-3 5.3.0/5.4.0: data "should be preceded by the BS Downlink Activation
\* service" when the BS is hibernating. A held observation isn't proof of current RF.
QualifiedStart == r.mark \in {"voice-start", "data-start"} => Seen(r) /\ r.own

\* TS 102 361-1 F.1: "T_SyncWu ... Maximum value = 360 ms"; 5.2.2.2.1:
\* "If this timer expires, the MS transitions back to the TX_Wakeup_Message state."
SyncWindow == r.phase = "listen" /\ r.sent => r.elapsed < 12

\* TS 102 361-1 5.2.2.2.4: "If the counter is equal to N_Wakeup, the number
\* of wakeup attempts has been exhausted and the transmission is denied or queued."
\* RadioFoundry allows one fresh budget after a failed start or detected drop.
WakeBudget == r.tries <= MaxTries

\* TS 102 361-1 5.2.2.2.4: "If the counter is less than N_Wakeup, the MS transmits
\* a wakeup message ... and starts the Sync_WU_Timer". C's no-slot retry is exempt.
RetryAndExhaust ==
  /\ (r.mark = "retry" => r.retryWait = Listen)
  /\ (r.mark = "unsent-retry" => r.retryWait = 0)
  /\ (r.phase = "listen" => r.elapsed < Listen)
  /\ (r.mark = "error" /\ r.result = "no-repeater" /\ ~r.rewoken => r.tries = MaxTries)

\* TS 102 361-1 G.2.1: "the outbound is inactive during this state" (BS_Hibernating).
\* Detection deadline and recovery policy are RadioFoundry's, not ETSI timer values.
DropHandled == r.phase = "voice" /\ r.ptt /\ r.sent => r.heard < Detect(r)

\* TS 102 361-2 6.1: "limits the time of a single transmission item". The
\* single local owner is a C scheduling contract, not an ETSI tasking rule.
Exclusive ==
  /\ (r.data => r.phase \in {"wake", "listen", "data"})
  /\ (r.phase = "data" => r.data)
  /\ (r.mark = "voice-start" => r.ptt /\ ~r.data)
  /\ (r.mark = "data-start" => r.data)

\* TS 102 361-1 5.2.2.2.4: "... the correct outbound has not been identified."
\* Timeout retries need no observation, but a new access must reuse fresh timing.
RekeyUsesHold == r.mark = "wake" => ~Seen(r)

\* TS 102 361-1 5.2.2.2.4: exhausted attempts are "denied or queued".
WakeResolves == (r.phase \in {"wake", "listen"}) ~> (r.phase \notin {"wake", "listen"})
====
