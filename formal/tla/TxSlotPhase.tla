---- MODULE TxSlotPhase ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Direct-mode aligned TX slot phase in hrc7000_dmr.c and hrc6000_dmr.c.
\* A tick is a 30 ms boundary. A burst reported at tick k occupied k-1..k; a burst armed at k is on air k+1..k+2.
EXTENDS Naturals, Sequences
CONSTANTS UseReportTick, PriorOwnTx, Cases, MaxTick

ChipSlots == 0..1
Engines == {"hrc6000", "hrc7000"}
HeardTs == 2
ReplyTs(c) == IF c = "same" THEN HeardTs ELSE 3 - HeardTs
B31(t) == t % 2

VARIABLES engine, scenario, tick, reports, chipField, reportPhase, running, txChipSlot, air
vars == <<engine, scenario, tick, reports, chipField, reportPhase, running, txChipSlot, air>>

Init ==
  /\ engine \in Engines
  /\ scenario \in Cases
  /\ tick = 0
  /\ reports = <<>>
  /\ chipField = 0
  /\ reportPhase = 0
  /\ running = FALSE
  /\ txChipSlot = 0
  /\ air = <<>>

\* RX_TYPE_INFO.b19 is fresh before our own TX and may be either chip slot afterward. LAYER2_STATUS.b31 remains the
\* alternating phase at the report. The HR_C6000 derives the equivalent phase from (report tick - 1) and corrects
\* phase_ts with TS1/TS2 sync, so it does not consume the abstract chip field.
ReportBoundary(field) ==
  /\ tick < MaxTick
  /\ running \/ Len(reports) < 2
  /\ B31(tick + 1) = 0
  /\ field \in ChipSlots
  /\ (~PriorOwnTx => field = B31(tick + 1))
  /\ tick' = tick + 1
  /\ reports' = Append(reports,
       [startAt |-> tick, endAt |-> tick + 1, ts |-> HeardTs,
        b31 |-> B31(tick + 1), chipField |-> field, slot |-> 1 - B31(tick + 1)])
  /\ chipField' = field
  /\ reportPhase' = B31(tick + 1)
  /\ air' = IF running /\ B31(tick + 1) = txChipSlot
             THEN Append(air, [armAt |-> tick + 1, startAt |-> tick + 2, endAt |-> tick + 3,
                               slot |-> 1 - B31(tick + 1)])
             ELSE air
  /\ UNCHANGED <<engine, scenario, running, txChipSlot>>

QuietBoundary ==
  /\ tick < MaxTick
  /\ running \/ Len(reports) < 2
  /\ B31(tick + 1) = 1
  /\ tick' = tick + 1
  /\ air' = IF running /\ B31(tick + 1) = txChipSlot
             THEN Append(air, [armAt |-> tick + 1, startAt |-> tick + 2, endAt |-> tick + 3,
                               slot |-> 1 - B31(tick + 1)])
             ELSE air
  /\ UNCHANGED <<engine, scenario, reports, chipField, reportPhase, running, txChipSlot>>

Boundary == (\E field \in ChipSlots : ReportBoundary(field)) \/ QuietBoundary

\* hrc7000_dmr_tx_begin chooses the received chip slot for the same TS and its complement for the other TS;
\* tx_tick arms when b31 equals that choice. The fixed rule takes both values from the same b31 convention.
\* hrc6000_dmr.c reaches the same choice through take's report-tick phase_ts map and tx_tick's next_phase.
Begin ==
  /\ ~running
  /\ Len(reports) = 2
  /\ LET phase == IF engine = "hrc6000" \/ UseReportTick THEN reportPhase ELSE chipField
         chosen == IF ReplyTs(scenario) = HeardTs THEN phase ELSE 1 - phase
     IN /\ txChipSlot' = chosen
        /\ running' = TRUE
  /\ UNCHANGED <<engine, scenario, tick, reports, chipField, reportPhase, air>>

Done == tick = MaxTick /\ UNCHANGED vars
Next == Begin \/ Boundary \/ Done
Spec == Init /\ [][Next]_vars /\ WF_vars(Begin) /\ WF_vars(Boundary)

TypeOk ==
  /\ engine \in Engines
  /\ scenario \in Cases
  /\ tick \in 0..MaxTick
  /\ chipField \in ChipSlots
  /\ reportPhase \in ChipSlots
  /\ txChipSlot \in ChipSlots

\* The heard station occupies one physical slot every two ticks and reports it at the ending boundary.
ReportCadence ==
  /\ \A i \in DOMAIN reports :
       /\ reports[i].endAt = 2 * i
       /\ reports[i].startAt = reports[i].endAt - 1
       /\ reports[i].ts = HeardTs
       /\ reports[i].b31 = B31(reports[i].endAt)
       /\ reports[i].slot = 1 - reports[i].b31
  /\ \A i \in DOMAIN air :
       /\ air[i].startAt = air[i].armAt + 1
       /\ air[i].endAt = air[i].armAt + 2
       /\ air[i].slot = 1 - B31(air[i].armAt)

ReplyOtherTsSlot == scenario = "other" => \A i \in DOMAIN air : air[i].slot # reports[1].slot
ReplySameTsSlot == scenario = "same" => \A i \in DOMAIN air : air[i].slot = reports[1].slot
ReplyEventuallyAirs == <> (running /\ Len(air) > 0)
====
