---- MODULE RadioGlue ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* The radio_sm.c boundary around the already-modelled DMR call, data and Tier III engines.
\*
\* Tier III radio glue: t3_rx_sleep, t3_retune, t3_tune, t3_send, t3_tap,
\* t3_monitor, t3_begin, t3_start, t3_leave, t3_off, t3_channel,
\* t3_to_fallback, t3_fallback_tick, t3_request, t3_ptt_down, t3_ptt_up,
\* t3_als_tick and t3_tick.
\* Conventional/data glue: dmr_tx_phase, dmr_follow, dmr_ptt_down, data_next,
\* data_done, data_rx, data_deny, data_can_send, data_send, data_t3_start,
\* data_t3_fail, data_t3_sms, data_t3_tick, data_tx_start,
\* data_channel_clear, data_in_rx_group, data_tick, emergency_tick,
\* t3_send_next, t3_send_done, t3_poll, t3_keep_stun, t3_keep_kill and
\* t3_emergency_tick.
\* Small decision helpers: t3_chan_cc, t3_send_refused, t3_poll_tick and t3_stop.
\*
\* The engines supply abstract tune/send/grant/timer actions. Their internal rules are
\* T3Access, T3Calls, ChanAccess, SuppSvc and the packet-data models; this model checks
\* only how radio_sm applies those actions to the radio and call stack.
EXTENDS Naturals

CONSTANTS Scenarios, Fixed, Broken

Base(l) ==
  [lane |-> l, phase |-> 0, now |-> 0, deadline |-> 0,
   mode |-> "off", radio |-> "none", sendChan |-> "none",
   channelCc |-> 16, tsccCc |-> 0, systemCc |-> 0, radioCc |-> 0,
   t3On |-> FALSE, dmr |-> FALSE, asleep |-> FALSE, fallback |-> FALSE,
   monitor |-> FALSE,
   sending |-> FALSE, keyed |-> FALSE, tuneHeld |-> FALSE,
   ptt |-> FALSE, pttWait |-> FALSE, requested |-> FALSE, granted |-> FALSE,
   admitted |-> FALSE, clear |-> FALSE, waiting |-> FALSE,
   dataTarget |-> "-", callTarget |-> "-", dataOnAir |-> FALSE,
   rxDelivered |-> FALSE, rxCrcOk |-> FALSE,
   stunned |-> FALSE, killed |-> FALSE, pendingUser |-> FALSE,
   emergency |-> FALSE, alarmSys |-> 0, currentSys |-> 0,
   alarmTarget |-> "-", cancelTarget |-> "-",
   alsCaller |-> "-", grantedCaller |-> "-"]

Initial(l) ==
  CASE l = "retune" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                          !.t3On = TRUE, !.dmr = TRUE,
                                          !.tsccCc = 3, !.systemCc = 5]
    [] l = "access" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                          !.t3On = TRUE, !.dmr = TRUE]
    [] l = "data-conv" -> [Base(l) EXCEPT !.mode = "conventional", !.radio = "voice",
                                             !.dmr = TRUE, !.admitted = TRUE]
    [] l = "data-deny" -> [Base(l) EXCEPT !.mode = "conventional", !.radio = "voice",
                                             !.dmr = TRUE]
    [] l = "data-t3" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                           !.t3On = TRUE, !.dmr = TRUE, !.admitted = TRUE,
                                           !.dataTarget = "A"]
    [] l = "data-rx" -> [Base(l) EXCEPT !.mode = "follow", !.radio = "payload",
                                           !.t3On = TRUE, !.dmr = TRUE]
    [] l = "data-sms" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                            !.t3On = TRUE, !.dmr = TRUE, !.admitted = TRUE]
    [] l = "stun" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                        !.t3On = TRUE, !.dmr = TRUE, !.pendingUser = TRUE,
                                        !.pttWait = TRUE]
    [] l = "kill" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                        !.t3On = TRUE, !.dmr = TRUE]
    [] l = "emergency" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                             !.t3On = TRUE, !.dmr = TRUE,
                                             !.emergency = TRUE, !.currentSys = 1]
    [] l = "als" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                       !.t3On = TRUE, !.dmr = TRUE]
    [] l = "fallback" -> [Base(l) EXCEPT !.radio = "selected", !.dmr = TRUE]
    [] l = "lifecycle" -> [Base(l) EXCEPT !.radio = "selected", !.dmr = TRUE]
    [] l = "poll" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                        !.t3On = TRUE, !.dmr = TRUE]
    [] l = "send-refused" -> [Base(l) EXCEPT !.mode = "camped", !.radio = "tscc",
                                                !.t3On = TRUE, !.dmr = TRUE]

VARIABLE s

Init == \E l \in Scenarios : s = Initial(l)

\* t3_send/t3_send_next start one call-stack list. t3_tune holds a new
\* assignment until t3_send_done, and t3_tick then calls t3_retune.
RetuneStep ==
  /\ s.lane = "retune" /\ s.phase \in 0..4
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.sending = TRUE, !.keyed = TRUE,
                         !.sendChan = s.radio]
     [] s.phase = 1 ->
       s' = [s EXCEPT !.phase = 2,
                         !.radio = IF Broken THEN "payload" ELSE @,
                         !.tuneHeld = ~Broken]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3, !.sending = FALSE]
     [] s.phase = 3 ->
       s' = [s EXCEPT !.phase = 4, !.radio = IF s.tuneHeld THEN "payload" ELSE @,
                         !.radioCc = IF s.channelCc # 16 THEN s.channelCc
                                    ELSE IF s.tsccCc # 16 THEN s.tsccCc ELSE s.systemCc,
                         !.tuneHeld = FALSE, !.mode = "follow"]
     [] s.phase = 4 ->
       s' = [s EXCEPT !.phase = 5, !.keyed = FALSE]

\* t3_ptt_down asks while camped. t3_tap/T3Calls provide the applicable grant;
\* t3_tick retunes and re-enters dmr_ptt_down only after t3_ms_can_talk.
AccessStep ==
  /\ s.lane = "access" /\ s.phase \in 0..4
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.ptt = TRUE, !.pttWait = TRUE,
                         !.requested = TRUE]
     [] s.phase = 1 ->
       s' = [s EXCEPT !.phase = 2, !.granted = TRUE, !.mode = "follow",
                         !.radio = "payload"]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3, !.pttWait = FALSE, !.keyed = TRUE]
     [] s.phase = 3 ->
       s' = [s EXCEPT !.phase = 4, !.ptt = FALSE]
     [] s.phase = 4 ->
       s' = [s EXCEPT !.phase = 5, !.keyed = FALSE]

\* Conventional data waits for the call engine's channel-clear result before
\* data_tx_start/data_send lend data_next to the stack. data_done releases it.
DataConvStep ==
  /\ s.lane = "data-conv" /\ s.phase \in 0..3
  /\ CASE s.phase = 0 -> s' = [s EXCEPT !.phase = 1, !.waiting = TRUE]
     [] s.phase = 1 -> s' = [s EXCEPT !.phase = 2, !.clear = TRUE]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3,
                         !.dataOnAir = s.admitted /\ ~s.ptt /\ s.clear,
                         !.keyed = s.admitted /\ ~s.ptt /\ s.clear]
     [] s.phase = 3 ->
       s' = [s EXCEPT !.phase = 4, !.dataOnAir = FALSE, !.keyed = FALSE,
                         !.waiting = FALSE]

\* data_deny/data_can_send reject before keying. Broken is the check-of-check.
DataDenyStep ==
  /\ s.lane = "data-deny" /\ s.phase = 0
  /\ s' = [s EXCEPT !.phase = 1, !.dataOnAir = Broken, !.keyed = Broken]

\* data_t3_start stores the intended address; data_t3_tick ignores an unrelated
\* grant and sends only on the matching packet-data call.
DataT3Step ==
  /\ s.lane = "data-t3" /\ s.phase \in 0..5
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.waiting = TRUE, !.requested = TRUE]
     [] s.phase = 1 ->
       s' = [s EXCEPT !.phase = 2, !.callTarget = "B"]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3, !.callTarget = "A", !.granted = TRUE,
                         !.mode = "follow", !.radio = "payload"]
     [] s.phase = 3 ->
       s' = [s EXCEPT !.phase = 4,
                         !.dataOnAir = s.admitted /\ s.granted /\ s.callTarget = s.dataTarget,
                         !.keyed = s.admitted /\ s.granted /\ s.callTarget = s.dataTarget]
     [] s.phase = 4 ->
       s' = [s EXCEPT !.phase = 5, !.dataOnAir = FALSE, !.keyed = FALSE,
                         !.waiting = FALSE]
     [] s.phase = 5 -> s' = [s EXCEPT !.phase = 6, !.mode = "camped", !.granted = FALSE]

\* data_rx preserves the modem CRC verdict when it hands one burst to the data
\* service; non-CSBK data also refreshes the Tier III data-call timer.
DataRxStep ==
  /\ s.lane = "data-rx" /\ s.phase \in 0..1
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.rxDelivered = TRUE, !.rxCrcOk = TRUE,
                         !.deadline = 2]
     [] s.phase = 1 -> s' = [s EXCEPT !.phase = 2, !.now = 1]

\* data_t3_sms admits a Tier III UDT only while camped and without user PTT.
DataSmsStep ==
  /\ s.lane = "data-sms" /\ s.phase \in 0..1
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.requested = s.admitted /\ s.mode = "camped" /\ ~s.ptt,
                         !.waiting = s.admitted /\ s.mode = "camped" /\ ~s.ptt]
     [] s.phase = 1 ->
       s' = [s EXCEPT !.phase = 2, !.waiting = FALSE]

\* The existing deviation is deliberately retained in the control: t3_ms keeps
\* an already pending user access after stun. Fixed cancels it. t3_keep_stun
\* persists the state after the engine transition.
StunStep ==
  /\ s.lane = "stun" /\ s.phase \in 0..1
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.stunned = TRUE,
                         !.pendingUser = IF Fixed THEN FALSE ELSE @,
                         !.pttWait = IF Fixed THEN FALSE ELSE @]
     [] s.phase = 1 ->
       s' = [s EXCEPT !.phase = 2, !.keyed = s.pendingUser /\ s.pttWait]

\* t3_keep_kill makes the kill durable and calls dmr_end immediately.
KillStep ==
  /\ s.lane = "kill" /\ s.phase = 0
  /\ s' = [s EXCEPT !.phase = 1, !.killed = TRUE, !.dmr = FALSE,
                       !.t3On = FALSE, !.keyed = FALSE]

\* emergency_tick starts the configured call; after it ends,
\* t3_emergency_tick sends the cancel only on the system that accepted the alarm.
EmergencyStep ==
  /\ s.lane = "emergency" /\ s.phase \in 0..3
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.alarmSys = s.currentSys,
                         !.alarmTarget = "A", !.requested = TRUE]
     [] s.phase = 1 ->
       s' = [s EXCEPT !.phase = 2, !.emergency = FALSE]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3,
                         !.cancelTarget = IF s.currentSys = s.alarmSys THEN s.alarmTarget ELSE "-"]
     [] s.phase = 3 -> s' = [s EXCEPT !.phase = 4, !.requested = FALSE]

\* t3_als_tick keys only the accepted caller before T_ALS, then releases PTT.
AlsStep ==
  /\ s.lane = "als" /\ s.phase \in 0..3
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.alsCaller = "A", !.deadline = 3]
     [] s.phase = 1 ->
       s' = [s EXCEPT !.phase = 2, !.grantedCaller = "B", !.now = 1]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3, !.grantedCaller = "A", !.now = 2,
                         !.keyed = TRUE]
     [] s.phase = 3 ->
       s' = [s EXCEPT !.phase = 4, !.now = 3, !.keyed = FALSE]

\* t3_channel/t3_begin start the system. The hunt timer enters the configured
\* fallback, and a quiet probe starts the system again until it camps or expires.
FallbackStep ==
  /\ s.lane = "fallback" /\ s.phase \in 0..4
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.mode = "hunt", !.t3On = TRUE,
                         !.deadline = 2]
     [] s.phase = 1 -> s' = [s EXCEPT !.phase = 2, !.now = 1]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3, !.now = 2, !.fallback = TRUE,
                         !.t3On = FALSE, !.mode = "conventional"]
     [] s.phase = 3 ->
       s' = [s EXCEPT !.phase = 4, !.now = 3, !.t3On = TRUE, !.mode = "hunt"]
     [] s.phase = 4 ->
       s' = [s EXCEPT !.phase = 5, !.now = 4, !.fallback = FALSE,
                         !.mode = "camped", !.radio = "tscc"]

\* t3_request/t3_start call t3_off before t3_begin. t3_monitor applies the
\* selected monitor option, t3_rx_sleep sleeps only while idle, and t3_stop
\* runs t3_leave/t3_off before restoring the selected channel.
LifecycleStep ==
  /\ s.lane = "lifecycle" /\ s.phase \in 0..4
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.mode = "hunt", !.t3On = TRUE]
     [] s.phase = 1 ->
       s' = [s EXCEPT !.phase = 2, !.mode = "camped", !.radio = "tscc",
                         !.monitor = TRUE]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3, !.asleep = TRUE]
     [] s.phase = 3 ->
       s' = [s EXCEPT !.phase = 4, !.asleep = FALSE, !.requested = TRUE]
     [] s.phase = 4 ->
       s' = [s EXCEPT !.phase = 5, !.t3On = FALSE, !.mode = "off",
                         !.requested = FALSE, !.monitor = FALSE]

\* t3_poll starts one status poll. t3_poll_tick closes an answered or expired
\* request and does not leave it live for a later system.
PollStep ==
  /\ s.lane = "poll" /\ s.phase \in 0..2
  /\ CASE s.phase = 0 ->
       s' = [s EXCEPT !.phase = 1, !.waiting = TRUE, !.requested = TRUE,
                         !.deadline = 2]
     [] s.phase = 1 -> s' = [s EXCEPT !.phase = 2, !.now = 1]
     [] s.phase = 2 ->
       s' = [s EXCEPT !.phase = 3, !.now = 2, !.waiting = FALSE,
                         !.requested = FALSE]

\* t3_send refuses a wrong-slot action through t3_send_refused; it reports the
\* failed action to the engine without keying or lending a list to the stack.
SendRefusedStep ==
  /\ s.lane = "send-refused" /\ s.phase = 0
  /\ s' = [s EXCEPT !.phase = 1, !.requested = FALSE]

Step == RetuneStep \/ AccessStep \/ DataConvStep \/ DataDenyStep \/ DataT3Step \/
        DataRxStep \/ DataSmsStep \/ StunStep \/ KillStep \/ EmergencyStep \/ AlsStep \/
        FallbackStep \/ LifecycleStep \/ PollStep \/ SendRefusedStep
Spec == Init /\ [][Step]_s /\ WF_s(Step)

\* 361-4 6.6.1.6 and 6.6.2.3: a committed burst list remains on its assigned
\* logical channel; a later tune action is applied after the list completes.
SendChannelStable == ~s.sending \/ s.radio = s.sendChan
HeldTuneApplied == (s.lane = "retune" /\ s.phase = 3) ~> s.radio = "payload"
ColorCodePrecedence == s.lane # "retune" \/ s.phase < 4 \/ s.radioCc = 3

\* 361-4 6.6.2.2.7: user voice starts on the payload channel only after the
\* applicable grant. dmr_follow releases keying after the engine leaves TX.
VoiceOnlyWhileGranted == s.lane # "access" \/ ~s.keyed \/ s.granted

\* 361-1 5.2 and 361-3 5.3-5.4 govern conventional admission. 361-4 6.6.3
\* assigns Tier III packet data to the granted matching payload call.
DataOnlyWhenAdmitted ==
  ~s.dataOnAir \/
    (s.admitted /\ ~s.ptt /\
      ((s.lane = "data-conv" /\ s.clear) \/
       (s.lane = "data-t3" /\ s.granted /\ s.callTarget = s.dataTarget)))
RxVerdictPreserved == s.lane # "data-rx" \/ ~s.rxDelivered \/ s.rxCrcOk
SmsOnlyWhenCamped == s.lane # "data-sms" \/ ~s.requested \/
                      (s.admitted /\ s.mode = "camped" /\ ~s.ptt)

\* 361-4 6.4.9.0 forbids user-initiated service while stunned.
StunBlocksPending == s.lane # "stun" \/ ~(s.stunned /\ s.keyed)
\* 361-4 6.4.10.0: kill removes all DMR functionality.
KillStopsDmr == ~s.killed \/ (~s.dmr /\ ~s.t3On /\ ~s.keyed)
\* 361-4 6.6.2.6.3-.4: ALS belongs to its caller and ends at its timer.
AlsBounded == s.lane # "als" \/ ~s.keyed \/
              (s.grantedCaller = s.alsCaller /\ s.now < s.deadline)
\* 361-4 6.6.6.3.2: cancel the acknowledged alarm, not another system's.
EmergencyCancelMatches == s.cancelTarget = "-" \/
                          (s.cancelTarget = s.alarmTarget /\ s.currentSys = s.alarmSys)
\* The configured fallback is product policy; this checks only its timer gate.
FallbackAfterTimer == ~s.fallback \/ s.now >= s.deadline
SleepOnlyIdle == ~s.asleep \/ (~s.keyed /\ ~s.ptt)
PollExpires == s.lane # "poll" \/ s.now < s.deadline \/ ~s.waiting
RefusalDoesNotKey == s.lane # "send-refused" \/ (~s.keyed /\ ~s.sending)
====
