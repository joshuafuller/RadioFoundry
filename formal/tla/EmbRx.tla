---- MODULE EmbRx ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Embedded LC reassembly (TS 102 361-1 B.2.1, 9.3.6): bursts B-E of one superframe carry the four fragments,
\* LCSS first/continuation/continuation/last. The receiver below is the rule dmr_emb_rx_push uses (LCSS and a
\* fragment count only). Property: an LC is only assembled from the four fragments of one superframe.
EXTENDS Naturals, Sequences
CONSTANTS SF   \* superframes sent
LCSS(i) == CASE i = 1 -> "first" [] i = 4 -> "last" [] OTHER -> "cont"
VARIABLES sf, idx, next, held, done
vars == <<sf, idx, next, held, done>>
Init == sf = 1 /\ idx = 1 /\ next = 0 /\ held = <<>> /\ done = {}
Advance == IF idx = 4 THEN sf' = sf + 1 /\ idx' = 1 ELSE sf' = sf /\ idx' = idx + 1
Lose == sf <= SF /\ Advance /\ UNCHANGED <<next, held, done>>
Receive == sf <= SF /\ Advance /\
  CASE LCSS(idx) = "first" -> next' = 1 /\ held' = <<sf>> /\ UNCHANGED done
    [] LCSS(idx) = "cont" -> IF next \in {1, 2} THEN next' = next + 1 /\ held' = Append(held, sf) /\ UNCHANGED done
                             ELSE next' = 0 /\ held' = <<>> /\ UNCHANGED done
    [] LCSS(idx) = "last" -> IF next = 3 THEN done' = done \cup {Append(held, sf)} /\ next' = 0 /\ held' = <<>>
                             ELSE next' = 0 /\ held' = <<>> /\ UNCHANGED done
Next == Lose \/ Receive \/ (sf > SF /\ UNCHANGED vars)
Spec == Init /\ [][Next]_vars
OneSuperframe == \A a \in done : \A i \in 1..4 : a[i] = a[1]
====
