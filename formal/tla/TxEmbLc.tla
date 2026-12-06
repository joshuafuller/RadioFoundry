---- MODULE TxEmbLc ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Issue #898: a call went out whose LC addressing held the talker alias text. This models the transmit handoff on
\* the HR_C7000 path, written from the C:
\*   call task  core/dmr/call/dmr_call.c   tx_begin sets the voice LC; tx_superframe_lc sets the LC for each
\*              superframe (voice, alias, voice, alias ...) before its burst A is queued; headers are queued with
\*              the voice LC copied into the burst
\*   driver     drivers/modem/hrc7000/hrc7000_dmr.c   set_embedded_lc copies 9 bytes into emb_lc under lock();
\*              the slot interrupt (tx_tick -> arm) takes the next queued burst; arming burst A reads emb_lc
\*   lock       platform/hrc7000/dmr_glue.c   masks the modem interrupts (29-32: SYS, TS_TX, TS_RX)
\* The LC is three parts (octets 0-2, 3-5, 6-8), so a copy can be cut between them. Locked = FALSE removes the lock.
\* Invariants: every LC armed for a burst A is one LC whole; every header carries the voice LC.
EXTENDS Naturals, Sequences
CONSTANTS SF, QMAX, Locked
Whole(v) == <<v, v, v>>
VARIABLES emb, copying, cpos, want, lockHeld, q, sf, pc, armed
vars == <<emb, copying, cpos, want, lockHeld, q, sf, pc, armed>>
Init == emb = Whole("V") /\ copying = FALSE /\ cpos = 0 /\ want = "V" /\ lockHeld = FALSE /\ q = <<>>
        /\ sf = 0 /\ pc = "hdr1" /\ armed = {}
Enq(b) == Len(q) < QMAX /\ q' = Append(q, b)
\* Call task
Hdr == pc \in {"hdr1", "hdr2"} /\ Enq([k |-> "H", lc |-> Whole("V")])
       /\ pc' = (IF pc = "hdr1" THEN "hdr2" ELSE "sflc") /\ UNCHANGED <<emb, copying, cpos, want, lockHeld, sf, armed>>
SfLc == pc = "sflc" /\ sf < SF /\
        LET w == IF sf % 2 = 1 THEN "T" ELSE "V" IN
        IF w = emb[1] /\ w = emb[2] /\ w = emb[3]
        THEN pc' = "a" /\ UNCHANGED <<emb, copying, cpos, want, lockHeld, q, sf, armed>>
        ELSE (~Locked \/ ~lockHeld) /\ copying' = TRUE /\ cpos' = 1 /\ want' = w /\ lockHeld' = Locked
             /\ pc' = "copy" /\ UNCHANGED <<emb, q, sf, armed>>
Copy == pc = "copy" /\ emb' = [emb EXCEPT ![cpos] = want] /\
        (IF cpos = 3 THEN copying' = FALSE /\ cpos' = 0 /\ lockHeld' = FALSE /\ pc' = "a"
         ELSE cpos' = cpos + 1 /\ UNCHANGED <<copying, lockHeld, pc>>)
        /\ UNCHANGED <<want, q, sf, armed>>
QueueA == pc = "a" /\ Enq([k |-> "A", lc |-> <<>>]) /\ pc' = "rest" /\ UNCHANGED <<emb, copying, cpos, want, lockHeld, sf, armed>>
QueueRest == pc = "rest" /\ Enq([k |-> "BF", lc |-> <<>>]) /\ sf' = sf + 1 /\ pc' = "sflc"
             /\ UNCHANGED <<emb, copying, cpos, want, lockHeld, armed>>
\* Slot interrupt: masked while the lock is held
Arm == Len(q) > 0 /\ ~lockHeld /\ q' = Tail(q) /\
       armed' = armed \cup {[k |-> Head(q).k, lc |-> (IF Head(q).k = "A" THEN emb ELSE Head(q).lc)]}
       /\ UNCHANGED <<emb, copying, cpos, want, lockHeld, sf, pc>>
Done == pc = "sflc" /\ sf = SF /\ q = <<>> /\ UNCHANGED vars
Next == Hdr \/ SfLc \/ Copy \/ QueueA \/ QueueRest \/ Arm \/ Done
Spec == Init /\ [][Next]_vars
NoTornLc == \A b \in armed : b.k = "A" => (b.lc = Whole("V") \/ b.lc = Whole("T"))
HeaderIsVoice == \A b \in armed : b.k = "H" => b.lc = Whole("V")
====
