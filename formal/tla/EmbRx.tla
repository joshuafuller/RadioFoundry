---- MODULE EmbRx ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Embedded LC reassembly. From the spec (TS 102 361-1 B.2.1, 9.3.6): bursts B-E (index 1-4) of a voice superframe carry
\* the four fragments with LCSS first/continuation/continuation/last; A (sync) and F (index 5) carry none.
\* The receiver is written from the C (dmr_emb_rx_push and its hotspot caller): LCSS and a count only, A and F ignored.
\* Fixed = TRUE adds a reset on any arrival gap (a burst lost before this one), the fix under test.
\* Property: an LC is only assembled from the four fragments of one superframe.
EXTENDS Naturals, Sequences
CONSTANTS SF, Fixed
LCSS(i) == CASE i = 1 -> "first" [] i = 4 -> "last" [] i \in {2, 3} -> "cont" [] OTHER -> "none"
VARIABLES sf, idx, next, held, done, gap
vars == <<sf, idx, next, held, done, gap>>
Init == sf = 1 /\ idx = 0 /\ next = 0 /\ held = <<>> /\ done = {} /\ gap = FALSE
Advance == IF idx = 5 THEN sf' = sf + 1 /\ idx' = 0 ELSE sf' = sf /\ idx' = idx + 1
Lose == sf <= SF /\ Advance /\ gap' = TRUE /\ UNCHANGED <<next, held, done>>
Push(n) ==   \* n: the count after a gap reset (if fixed) or as held
  CASE LCSS(idx) = "first" -> next' = 1 /\ held' = <<sf>> /\ UNCHANGED done
    [] LCSS(idx) = "cont" -> IF n \in {1, 2} THEN next' = n + 1 /\ held' = Append(held, sf) /\ UNCHANGED done
                             ELSE next' = 0 /\ held' = <<>> /\ UNCHANGED done
    [] LCSS(idx) = "last" -> IF n = 3 THEN done' = done \cup {Append(held, sf)} /\ next' = 0 /\ held' = <<>>
                             ELSE next' = 0 /\ held' = <<>> /\ UNCHANGED done
    [] OTHER -> UNCHANGED <<next, held, done>>
Receive == sf <= SF /\ Advance /\ gap' = FALSE /\ Push(IF Fixed /\ gap THEN 0 ELSE next)
Next == Lose \/ Receive \/ (sf > SF /\ UNCHANGED vars)
Spec == Init /\ [][Next]_vars
OneSuperframe == \A a \in done : \A i \in 1..4 : a[i] = a[1]
====
