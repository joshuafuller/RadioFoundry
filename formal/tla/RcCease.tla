---- MODULE RcCease ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* A voice transmitter which has accepted a reverse-channel cease. This follows
\* core/dmr/call/dmr_call.c: rc_heard, tx_fill, tx_terminate, and tx_finished.
\* A call is one voice superframe because the interrupt ordering, not call length, is the scope.
EXTENDS FiniteSets, Naturals, Sequences
CONSTANT HonorFirst
Calls == 2
Ahead == 2
Burst(k, c, i) == [kind |-> k, call |-> c, index |-> i, lc |-> c]
Voice(c, i) == Burst("V", c, i)
Term(c) == Burst("T", c, 6)
VARIABLES phase, call, ptt, next, voiceN, q, air, heard, first, cease, honored, completed
vars == <<phase, call, ptt, next, voiceN, q, air, heard, first, cease, honored, completed>>

Init == phase = "tx" /\ call = 1 /\ ptt = TRUE /\ next = 0 /\ voiceN = 0 /\ q = <<>> /\ air = <<>>
        /\ heard = [c \in 1..Calls |-> 0] /\ first = 0 /\ cease = 0
        /\ honored = {} /\ completed = {}

\* DMR_EV_RC while TX_ON. HonorFirst = FALSE is the C's two-message confirmation policy.
Rc == phase = "tx" /\ Len(air) > 0 /\ air[Len(air)].kind = "V" /\ heard[call] < 2
      /\ heard' = [heard EXCEPT ![call] = @ + 1]
      /\ (IF HonorFirst \/ heard[call] = 1
             THEN cease' = call /\ honored' = honored \cup {call} /\ UNCHANGED first
             ELSE first' = call /\ UNCHANGED <<cease, honored>>)
      /\ UNCHANGED <<phase, call, ptt, next, voiceN, q, air, completed>>

\* tx_fill pads through F. When its next queued voice would be A, it queues one terminator instead.
Fill == phase = "tx" /\ Len(q) < Ahead /\ (cease = call \/ voiceN < 6) /\
        IF cease = call /\ next = 0
        THEN q' = Append(q, Term(call)) /\ phase' = "drain"
             /\ UNCHANGED <<call, ptt, next, voiceN, air, heard, first, cease, honored, completed>>
        ELSE q' = Append(q, Voice(call, next)) /\ next' = (next + 1) % 6 /\ voiceN' = voiceN + 1
             /\ UNCHANGED <<phase, call, ptt, air, heard, first, cease, honored, completed>>

Slot == Len(q) > 0 /\ air' = Append(air, Head(q)) /\ q' = Tail(q)
        /\ UNCHANGED <<phase, call, ptt, next, voiceN, heard, first, cease, honored, completed>>
Finish == phase = "drain" /\ q = <<>> /\ phase' = "denied"
          /\ completed' = completed \cup {call}
          /\ UNCHANGED <<call, ptt, next, voiceN, q, air, heard, first, cease, honored>>

\* tx_finished does not restart a ceased over while PTT remains held. A release and new press starts a new call.
Release == phase = "denied" /\ ptt = TRUE /\ ptt' = FALSE /\ phase' = "idle"
           /\ UNCHANGED <<call, next, voiceN, q, air, heard, first, cease, honored, completed>>
Start == phase = "idle" /\ ptt = FALSE /\ call < Calls /\ ptt' = TRUE /\ phase' = "tx" /\ call' = call + 1
         /\ next' = 0 /\ voiceN' = 0 /\ q' = <<>> /\ first' = 0 /\ cease' = 0
         /\ UNCHANGED <<air, heard, honored, completed>>

Next == Rc \/ Fill \/ Slot \/ Finish \/ Release \/ Start
Spec == Init /\ [][Next]_vars /\ WF_vars(Fill) /\ WF_vars(Slot) /\ WF_vars(Finish)

\* TS 102 361-2 6.3.4: a cease command shall be obeyed. Clause 6.3.5 permits one RC burst.
HonorsCease == \A c \in 1..Calls : heard[c] > 0 => c \in honored

\* TS 102 361-2 5.2.1.1/5.2.2.1 and 5.2.1.3.3.6: pad through F, then one matching terminator.
AtBoundary == \A i \in DOMAIN air : air[i].kind = "T" =>
                i > 1 /\ air[i - 1].kind = "V" /\ air[i - 1].index = 5
                /\ air[i - 1].call = air[i].call
TermCount(c) == Cardinality({i \in DOMAIN air : air[i].kind = "T" /\ air[i].call = c})
TerminatorRules ==
  /\ \A i \in DOMAIN air : air[i].kind = "T" => air[i].lc = air[i].call
  /\ \A c \in 1..Calls : TermCount(c) <= 1 /\ (c \in completed => TermCount(c) = 1)

\* A cease belongs to the call active when it was heard; both the confirmation latch and stop reset at a new call.
CeaseScoped == (first = 0 \/ first = call) /\ (cease = 0 \/ (cease = call /\ heard[call] > 0))

\* No burst of an interrupted over follows its terminator, and held PTT cannot restart that call.
NoResume ==
  /\ (phase = "tx" => call \notin completed)
  /\ \A i \in DOMAIN air : air[i].kind = "T" =>
       \A j \in (i + 1)..Len(air) : air[j].call # air[i].call

Stops == \A c \in 1..Calls : c \in honored ~> c \in completed
====
