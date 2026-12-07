---- MODULE ChannelState ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* User-visible channel state from radio_sm.c: load_channel, enter_vfo, leave_vfo, dmr_load_channel,
\* dmr_configure, dmr_set_manual, dmr_set_timeslot, dmr_cc_request, mode_request and monitor_request.
\* The FirmwareTargetDuringTx switch is the current radio_sm behavior, separate from the user/spec state below.
EXTENDS Naturals

CONSTANTS FirmwareTargetDuringTx, MutCarry, MutStaleSwitch, MutTxRetune, MutKeepRx,
          MutMonitor, MutContactSlot, MutModem

None == "none"
A == "A"
B == "B"
VFO == "VFO"
Idle == "idle"
Rx == "rx"
Tx == "tx"
NoManual == [id |-> 0, ts |-> 0, origin |-> None]
NoTx == [mode |-> None, cc |-> 0, ts |-> 0, target |-> 0]
NoRf == [mode |-> None, cc |-> 0, ts |-> 0]
NoEngine == [running |-> FALSE, ccFilter |-> 16, lockSlot |-> 0]

ChA == [mode |-> "DMR", cc |-> 1, ts |-> 1, target |-> 101, listen |-> {111}]
ChB == [mode |-> "DMR", cc |-> 2, ts |-> 2, target |-> 202, listen |-> {222}]
Vfo0 == [mode |-> "DMR", cc |-> 3, ts |-> 1, target |-> 303, listen |-> {}]

Loc(c, iv) == IF iv THEN VFO ELSE c
Base(c, iv, v) == IF iv THEN v ELSE IF c = A THEN ChA ELSE ChB
ModeOf(c, iv, v, tm) == IF ~iv /\ tm # None THEN tm ELSE Base(c, iv, v).mode
CcOf(c, iv, v, tc) == IF ~iv /\ tc # 16 THEN tc ELSE Base(c, iv, v).cc
TargetOf(c, iv, v, man) == IF ~iv /\ man.id # 0 THEN man.id ELSE Base(c, iv, v).target
SlotOf(c, iv, v, man, tts) ==
  IF iv THEN v.ts
  ELSE IF tts # 0 THEN tts
  ELSE IF man.id # 0 /\ man.ts # 0 THEN man.ts
  ELSE Base(c, iv, v).ts

\* The specification/user state. A picked contact's slot overrides the channel; an explicit slot overrides both.
Desired(c, iv, v, man, tc, tts, tm, mon) ==
  LET mode == ModeOf(c, iv, v, tm)
      dmr == mode = "DMR"
      target == TargetOf(c, iv, v, man)
  IN [mode |-> mode,
      cc |-> IF dmr THEN CcOf(c, iv, v, tc) ELSE 0,
      ts |-> IF dmr THEN SlotOf(c, iv, v, man, tts) ELSE 0,
      target |-> IF dmr THEN target ELSE 0,
      groups |-> IF ~dmr THEN {} ELSE IF mon THEN {0} ELSE Base(c, iv, v).listen \cup {target},
      hearAll |-> dmr /\ mon,
      anyCc |-> dmr /\ mon,
      bothTs |-> dmr /\ mon]

\* Switchable firmware mistakes used by the known-answer configs.
Applied(c, iv, v, man, tc, tts, tm, mon) ==
  LET a == Desired(c, iv, v, man, tc,
                   IF MutContactSlot /\ ~iv /\ tts = 0 /\ man.id # 0 THEN Base(c, iv, v).ts ELSE tts,
                   tm, IF MutMonitor THEN FALSE ELSE mon)
  IN a

\* radio_sm dmr_begin/dmr_reconfigure/dmr_end and dmr_call start/stop/modem_apply. Monitor widens both filters;
\* an ordinary repeater channel otherwise locks the selected color code and timeslot.
EngineOf(a) == IF a.mode # "DMR" THEN NoEngine ELSE
  [running |-> TRUE, ccFilter |-> IF a.anyCc THEN 16 ELSE a.cc,
   lockSlot |-> IF a.bothTs THEN 0 ELSE a.ts]
FirmwareEngine(a) == IF ~MutModem THEN EngineOf(a) ELSE
  IF a.mode # "DMR" THEN NoEngine ELSE [running |-> TRUE, ccFilter |-> a.cc, lockSlot |-> a.ts]

VARIABLES chan, isVfo, vfo, phase, manual, tempCc, tempTs, tempMode,
          monitor, monitorOrigin, active, txState, rxRf, engine
vars == <<chan, isVfo, vfo, phase, manual, tempCc, tempTs, tempMode,
          monitor, monitorOrigin, active, txState, rxRf, engine>>

Init ==
  /\ chan = A
  /\ isVfo = FALSE
  /\ vfo = Vfo0
  /\ phase = Idle
  /\ manual = NoManual
  /\ tempCc = 16
  /\ tempTs = 0
  /\ tempMode = None
  /\ monitor = FALSE
  /\ monitorOrigin = None
  /\ active = Applied(A, FALSE, Vfo0, NoManual, 16, 0, None, FALSE)
  /\ txState = NoTx
  /\ rxRf = NoRf
  /\ engine = FirmwareEngine(active)

TunePhase == IF phase = Rx /\ ~MutKeepRx THEN Idle ELSE phase
MayRetune == phase # Tx \/ MutTxRetune

Switch(c, iv) ==
  /\ MayRetune
  /\ LET man == IF MutCarry THEN manual ELSE NoManual
         mon == IF MutCarry THEN monitor ELSE FALSE
         monAt == IF mon THEN monitorOrigin ELSE None
         next == Applied(c, iv, vfo, man, 16, 0, None, mon)
     IN /\ chan' = c
        /\ isVfo' = iv
        /\ manual' = man
        /\ tempCc' = 16
        /\ tempTs' = 0
        /\ tempMode' = None
        /\ monitor' = mon
        /\ monitorOrigin' = monAt
        /\ active' = IF MutStaleSwitch THEN active ELSE next
        /\ engine' = FirmwareEngine(IF MutStaleSwitch THEN active ELSE next)
  /\ phase' = TunePhase
  /\ rxRf' = IF phase' = Rx THEN rxRf ELSE NoRf
  /\ UNCHANGED <<vfo, txState>>

ChannelSelect == Switch(IF chan = A THEN B ELSE A, FALSE)
ZoneSelect == \E c \in {A, B} : c # chan /\ Switch(c, FALSE)
EnterVfo == ~isVfo /\ Switch(chan, TRUE)
ExitVfo == isVfo /\ Switch(chan, FALSE)

SetMode ==
  /\ MayRetune
  /\ LET old == ModeOf(chan, isVfo, vfo, tempMode)
         mode == IF old = "DMR" THEN "FM" ELSE "DMR"
         nv == IF isVfo THEN [vfo EXCEPT !.mode = mode] ELSE vfo
         ntm == IF isVfo THEN None ELSE mode
         next == Applied(chan, isVfo, nv, NoManual, tempCc, tempTs, ntm, FALSE)
     IN /\ vfo' = nv
        /\ tempMode' = ntm
        /\ active' = next
        /\ engine' = FirmwareEngine(next)
  /\ manual' = NoManual
  /\ monitor' = FALSE
  /\ monitorOrigin' = None
  /\ phase' = TunePhase
  /\ rxRf' = IF phase' = Rx THEN rxRf ELSE NoRf
  /\ UNCHANGED <<chan, isVfo, tempCc, tempTs, txState>>

SetCc ==
  /\ MayRetune
  /\ ModeOf(chan, isVfo, vfo, tempMode) = "DMR"
  /\ LET cc == IF CcOf(chan, isVfo, vfo, tempCc) = 7 THEN 8 ELSE 7
         nv == IF isVfo THEN [vfo EXCEPT !.cc = cc] ELSE vfo
         ntc == IF isVfo THEN 16 ELSE cc
     IN /\ vfo' = nv
        /\ tempCc' = ntc
        /\ active' = Applied(chan, isVfo, nv, manual, ntc, tempTs, tempMode, monitor)
        /\ engine' = FirmwareEngine(active')
  /\ phase' = TunePhase
  /\ rxRf' = IF phase' = Rx THEN rxRf ELSE NoRf
  /\ UNCHANGED <<chan, isVfo, manual, tempTs, tempMode, monitor, monitorOrigin, txState>>

SetTs ==
  /\ MayRetune
  /\ ModeOf(chan, isVfo, vfo, tempMode) = "DMR"
  /\ LET ts == IF SlotOf(chan, isVfo, vfo, manual, tempTs) = 1 THEN 2 ELSE 1
         nv == IF isVfo THEN [vfo EXCEPT !.ts = ts] ELSE vfo
         ntts == IF isVfo THEN 0 ELSE ts
     IN /\ vfo' = nv
        /\ tempTs' = ntts
        /\ active' = Applied(chan, isVfo, nv, manual, tempCc, ntts, tempMode, monitor)
        /\ engine' = FirmwareEngine(active')
  /\ phase' = TunePhase
  /\ rxRf' = IF phase' = Rx THEN rxRf ELSE NoRf
  /\ UNCHANGED <<chan, isVfo, manual, tempCc, tempMode, monitor, monitorOrigin, txState>>

ChooseTarget(id, slot) ==
  /\ ModeOf(chan, isVfo, vfo, tempMode) = "DMR"
  /\ phase # Tx \/ FirmwareTargetDuringTx
  /\ LET here == Loc(chan, isVfo)
         man == IF isVfo THEN NoManual ELSE [id |-> id, ts |-> slot, origin |-> here]
         nv == IF isVfo THEN [vfo EXCEPT !.target = id] ELSE vfo
         next == Applied(chan, isVfo, nv, man, tempCc, tempTs, tempMode, monitor)
         rfChange == next.mode # active.mode \/ next.cc # active.cc \/ next.ts # active.ts
     IN /\ manual' = man
        /\ vfo' = nv
        /\ active' = next
        /\ engine' = FirmwareEngine(next)
        /\ phase' = IF phase = Rx /\ rfChange /\ ~MutKeepRx THEN Idle ELSE phase
  /\ rxRf' = IF phase' = Rx THEN rxRf ELSE NoRf
  /\ UNCHANGED <<chan, isVfo, tempCc, tempTs, tempMode, monitor, monitorOrigin, txState>>

PickContact == ChooseTarget(900, 2)
TypeTarget == ChooseTarget(901, 0)

ToggleMonitor ==
  /\ ModeOf(chan, isVfo, vfo, tempMode) = "DMR"
  /\ LET mon == ~monitor
         origin == IF mon THEN Loc(chan, isVfo) ELSE None
     IN /\ monitor' = mon
        /\ monitorOrigin' = origin
        /\ active' = Applied(chan, isVfo, vfo, manual, tempCc, tempTs, tempMode, mon)
        /\ engine' = FirmwareEngine(active')
  /\ UNCHANGED <<chan, isVfo, vfo, phase, manual, tempCc, tempTs, tempMode, txState, rxRf>>

StartRx ==
  /\ phase = Idle
  /\ phase' = Rx
  /\ rxRf' = [mode |-> active.mode, cc |-> active.cc, ts |-> active.ts]
  /\ UNCHANGED <<chan, isVfo, vfo, manual, tempCc, tempTs, tempMode,
                  monitor, monitorOrigin, active, txState, engine>>

EndRx ==
  /\ phase = Rx
  /\ phase' = Idle
  /\ rxRf' = NoRf
  /\ UNCHANGED <<chan, isVfo, vfo, manual, tempCc, tempTs, tempMode,
                  monitor, monitorOrigin, active, txState, engine>>

StartTx ==
  /\ phase \in {Idle, Rx}
  /\ phase' = Tx
  /\ txState' = [mode |-> active.mode, cc |-> active.cc, ts |-> active.ts, target |-> active.target]
  /\ rxRf' = NoRf
  /\ UNCHANGED <<chan, isVfo, vfo, manual, tempCc, tempTs, tempMode,
                  monitor, monitorOrigin, active, engine>>

EndTx ==
  /\ phase = Tx
  /\ phase' = Idle
  /\ txState' = NoTx
  /\ UNCHANGED <<chan, isVfo, vfo, manual, tempCc, tempTs, tempMode,
                  monitor, monitorOrigin, active, rxRf, engine>>

Next == ChannelSelect \/ ZoneSelect \/ EnterVfo \/ ExitVfo \/ SetMode \/ SetCc \/ SetTs \/
        TypeTarget \/ PickContact \/ ToggleMonitor \/ StartRx \/ EndRx \/ StartTx \/ EndTx
Spec == Init /\ [][Next]_vars

Want == Desired(chan, isVfo, vfo, manual, tempCc, tempTs, tempMode, monitor)

\* docs/spec/dmr-voice.md 2, 2.1 and TS 102 361-1 9.3.1 / 361-2 7.1.1:
\* the selected source supplies the mode, CC, TS and LC destination.
SelectedState == /\ active.mode = Want.mode
                 /\ active.cc = Want.cc
                 /\ active.ts = Want.ts
                 /\ active.target = Want.target

\* docs/spec/dmr-voice.md 1: the target/listen list and digital monitor define the receive filters.
RxFilters == /\ active.groups = Want.groups
             /\ active.hearAll = Want.hearAll
             /\ active.anyCc = Want.anyCc
             /\ active.bothTs = Want.bothTs

\* docs/user/07-channels-zones-vfo.md, Changing the channel, and docs/spec/dmr-voice.md 1/2:
\* a channel/mode change ends manual target and monitor state; VFO-owned values persist only in the VFO.
NoCarry == /\ manual.id = 0 \/ manual.origin = Loc(chan, isVfo)
           /\ ~monitor \/ monitorOrigin = Loc(chan, isVfo)

\* docs/spec/dmr-voice.md 2.1 says target requests are refused during TX; TS 102 361-1 7.1.1 and
\* TS 102 361-2 5.2.1.1/7.1.1 keep one destination in the voice LC for the over.
TxDestinationFrozen == phase # Tx \/ active.target = txState.target

\* docs/spec/dmr-voice.md 2/2.1: CC, TS and mode changes are refused during TX; TS 102 361-1 5.1.4
\* assigns the transmission to its selected logical channel.
TxRfFrozen == phase # Tx \/
  (active.mode = txState.mode /\ active.cc = txState.cc /\ active.ts = txState.ts)

\* docs/spec/dmr-voice.md 1/2: monitor/target-only filter changes apply to a reception, while a CC, TS,
\* mode, channel, zone or VFO retune ends that reception in dmr_call_configure/radio_sm tune.
RxRetuneEnds == phase # Rx \/
  (active.mode = rxRf.mode /\ active.cc = rxRf.cc /\ active.ts = rxRf.ts)

\* The radio glue and call stack apply the selected DMR filter state together; leaving DMR stops the engine.
ModemRouting == engine = EngineOf(active)
====
