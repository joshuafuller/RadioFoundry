---- MODULE RcCease ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* A voice transmitter which has accepted a reverse-channel cease. This follows
\* core/dmr/call/dmr_call.c: rc_heard, tx_fill, tx_terminate, and tx_finished.
\* A call is one voice superframe because the interrupt ordering, not call length, is the scope.
\* An RC reaches rc_heard as a dedicated RC burst ("D": BPTC, CRC-7 and color code checked) or embedded in voice
\* burst F ("E": CRC-7 only). An ordinary burst F's null fragment passes that CRC once in 128 ("N": noise).
\* Policy: "Two" needs a second cease of any kind (C before #1559); "First" obeys any one; "Kind" obeys a dedicated
\* one at once and an embedded one when a second embedded one follows (#1559).
EXTENDS FiniteSets, Naturals, Sequences
CONSTANT Policy
Calls == 2
Ahead == 2
Burst(k, c, i) == [kind |-> k, call |-> c, index |-> i, lc |-> c]
Voice(c, i) == Burst("V", c, i)
Term(c) == Burst("T", c, 6)
VARIABLES phase, call, ptt, next, voiceN, q, air, realD, realE, noise, seen, embSeen, cease, honored, completed
vars == <<phase, call, ptt, next, voiceN, q, air, realD, realE, noise, seen, embSeen, cease, honored, completed>>
Zero == [c \in 1..Calls |-> 0]

Init == phase = "tx" /\ call = 1 /\ ptt = TRUE /\ next = 0 /\ voiceN = 0 /\ q = <<>> /\ air = <<>>
        /\ realD = Zero /\ realE = Zero /\ noise = Zero /\ seen = Zero /\ embSeen = Zero /\ cease = 0
        /\ honored = {} /\ completed = {}

Obey(k) == CASE Policy = "First" -> TRUE
             [] Policy = "Two"   -> seen[call] >= 1
             [] Policy = "Kind"  -> k = "D" \/ embSeen[call] >= 1

\* DMR_EV_RC while TX_ON and not yet stopping. The sender may send a dedicated RC only once (361-2 6.3.5); the site
\* repeats an embedded one each superframe; two noise hits in one window are left out (1 in 16,384)
Hear(k) == phase = "tx" /\ Len(air) > 0 /\ air[Len(air)].kind = "V" /\ cease # call
      /\ (CASE k = "D" -> realD[call] = 0 /\ realD' = [realD EXCEPT ![call] = 1] /\ UNCHANGED <<realE, noise>>
             [] k = "E" -> realE[call] < 2 /\ realE' = [realE EXCEPT ![call] = @ + 1] /\ UNCHANGED <<realD, noise>>
             [] k = "N" -> noise[call] = 0 /\ noise' = [noise EXCEPT ![call] = 1] /\ UNCHANGED <<realD, realE>>)
      /\ seen' = [seen EXCEPT ![call] = @ + 1]
      /\ embSeen' = (IF k = "D" THEN embSeen ELSE [embSeen EXCEPT ![call] = @ + 1])
      /\ (IF Obey(IF k = "D" THEN "D" ELSE "E")
             THEN cease' = call /\ honored' = honored \cup {call}
             ELSE UNCHANGED <<cease, honored>>)
      /\ UNCHANGED <<phase, call, ptt, next, voiceN, q, air, completed>>
Rc == \E k \in {"D", "E", "N"} : Hear(k)

\* tx_fill pads through F. When its next queued voice would be A, it queues one terminator instead.
Fill == phase = "tx" /\ Len(q) < Ahead /\ (cease = call \/ voiceN < 6) /\
        IF cease = call /\ next = 0
        THEN q' = Append(q, Term(call)) /\ phase' = "drain"
             /\ UNCHANGED <<call, ptt, next, voiceN, air, realD, realE, noise, seen, embSeen, cease, honored, completed>>
        ELSE q' = Append(q, Voice(call, next)) /\ next' = (next + 1) % 6 /\ voiceN' = voiceN + 1
             /\ UNCHANGED <<phase, call, ptt, air, realD, realE, noise, seen, embSeen, cease, honored, completed>>

Slot == Len(q) > 0 /\ air' = Append(air, Head(q)) /\ q' = Tail(q)
        /\ UNCHANGED <<phase, call, ptt, next, voiceN, realD, realE, noise, seen, embSeen, cease, honored, completed>>
Finish == phase = "drain" /\ q = <<>> /\ phase' = "denied"
          /\ completed' = completed \cup {call}
          /\ UNCHANGED <<call, ptt, next, voiceN, q, air, realD, realE, noise, seen, embSeen, cease, honored>>

\* tx_finished does not restart a ceased over while PTT remains held. A release and new press starts a new call.
Release == phase = "denied" /\ ptt = TRUE /\ ptt' = FALSE /\ phase' = "idle"
           /\ UNCHANGED <<call, next, voiceN, q, air, realD, realE, noise, seen, embSeen, cease, honored, completed>>
Start == phase = "idle" /\ ptt = FALSE /\ call < Calls /\ ptt' = TRUE /\ phase' = "tx" /\ call' = call + 1
         /\ next' = 0 /\ voiceN' = 0 /\ q' = <<>> /\ cease' = 0
         /\ UNCHANGED <<air, realD, realE, noise, seen, embSeen, honored, completed>>

Next == Rc \/ Fill \/ Slot \/ Finish \/ Release \/ Start
Spec == Init /\ [][Next]_vars /\ WF_vars(Fill) /\ WF_vars(Slot) /\ WF_vars(Finish)

\* TS 102 361-2 6.3.4: a cease command shall be obeyed; 6.3.5 permits one RC burst. An embedded one the site repeats
\* is obeyed by its second copy
HonorsCease == \A c \in 1..Calls : (realD[c] > 0 \/ realE[c] >= 2) => c \in honored

\* Burst F noise alone never stops an over
NoFalseStop == \A c \in honored : realD[c] + realE[c] > 0

\* TS 102 361-2 5.2.1.1/5.2.2.1 and 5.2.1.3.3.6: pad through F, then one matching terminator.
AtBoundary == \A i \in DOMAIN air : air[i].kind = "T" =>
                i > 1 /\ air[i - 1].kind = "V" /\ air[i - 1].index = 5
                /\ air[i - 1].call = air[i].call
TermCount(c) == Cardinality({i \in DOMAIN air : air[i].kind = "T" /\ air[i].call = c})
TerminatorRules ==
  /\ \A i \in DOMAIN air : air[i].kind = "T" => air[i].lc = air[i].call
  /\ \A c \in 1..Calls : TermCount(c) <= 1 /\ (c \in completed => TermCount(c) = 1)

\* A stop belongs to the call active when its cease was heard.
CeaseScoped == cease = 0 \/ (cease = call /\ seen[call] > 0)

\* No burst of an interrupted over follows its terminator, and held PTT cannot restart that call.
NoResume ==
  /\ (phase = "tx" => call \notin completed)
  /\ \A i \in DOMAIN air : air[i].kind = "T" =>
       \A j \in (i + 1)..Len(air) : air[j].call # air[i].call

Stops == \A c \in 1..Calls : c \in honored ~> c \in completed
====
