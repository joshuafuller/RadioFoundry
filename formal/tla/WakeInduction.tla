---- MODULE WakeInduction ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
EXTENDS Wake, Apalache

Setup ==
  /\ Scenario \in {"control", "timer", "permit", "drop", "monitor"}
  /\ MaxTries \in Nat
  /\ Losses \in BOOLEAN
  /\ FixDrop \in BOOLEAN
  /\ FixCC \in BOOLEAN
  /\ Break \in BOOLEAN

TimerSetup == Setup /\ FixTimer = TRUE /\ FixBudget \in BOOLEAN
BudgetSetup == Setup /\ FixBudget = TRUE /\ FixTimer \in BOOLEAN

Phases == {"idle", "wake", "listen", "permit", "voice", "data", "drain", "drop-drain", "denied"}
Marks == {"init", "wake", "permit", "voice-start", "data-start", "held-ptt", "release", "slot", "error",
          "short-press-answer", "no-slot", "unsent-retry", "retry", "done", "wake-air", "payload-air", "drop"}
Results == {"none", "ok", "no-repeater", "rejected"}
Shape == r.phase \in Phases /\ r.mark \in Marks /\ r.result \in Results /\ r.elapsed >= 0

ArbitraryState ==
  /\ r = Gen(1)
  /\ bs \in {"ours", "sleep", "other", "fade", "gone"}
  /\ at \in {"idle", "busy", "unknown"}
  /\ requests \in Nat
  /\ outages \in Nat

TimerInvariant == Shape /\ SyncWindow
TimerIndInv == ArbitraryState /\ TimerInvariant

BudgetInvariant == Shape /\ WakeBudget
BudgetIndInv == ArbitraryState /\ BudgetInvariant
====
