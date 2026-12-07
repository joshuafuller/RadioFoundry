---- MODULE TextMsg ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* DMR text over Defined Data, UDT, and TMS over an unconfirmed data packet. The transmit lifecycle follows
\* dmrDataService.c smsEnd, smsFinish, smsTransmit, dmrDataServiceSendSMS, dmrDataServiceSendSMSFormat, smsTick and
\* smsTxDone; packet construction is checked separately by the DATA-PDU and PACKET vectors.
\* The wire shape and receiver are from TS 102 361-1 8.2/9.2 and TS 102 361-3 5.3/5.4/6.
\* StableOpen selects the UI behavior separately from the bearer model.
EXTENDS Naturals, FiniteSets, Sequences

CONSTANTS Losses, DuplicateBlocks, ReorderBlocks, AckLoss, ForeignAck, InboxArrival, StableOpen,
          BreakFraming, BreakAssembly, BreakDuplicate, BreakAck, BreakRetry, BreakTimeout

Formats == {"DD", "UDT", "TMS"}
MaxTries == 2
HeaderFor(f) == CASE f = "DD" -> "DD_HEAD"
                     [] f = "UDT" -> "UDT_HEAD"
                     [] OTHER -> "U_HEAD"
NeedsAck(f) == f \in {"DD", "TMS"}
AckKind(f) == IF f = "TMS" THEN "TMS_ACK" ELSE "C_RHEAD_ACK"

Burst(a, copy, kind, block, fmt) ==
  [attempt |-> a, copy |-> copy, kind |-> kind, block |-> block, fmt |-> fmt, msg |-> 1]
GoodList(a, fmt) ==
  <<Burst(a, 1, HeaderFor(fmt), 0, fmt),
    Burst(a, 1, "DATA", 1, fmt),
    Burst(a, 1, "DATA", 2, fmt)>>
BadList(a, fmt) ==
  <<Burst(a, 1, "DATA", 1, fmt),
    Burst(a, 1, HeaderFor(fmt), 0, fmt),
    Burst(a, 1, "DATA", 2, fmt)>>
WireOf(list) ==
  {list[i] : i \in 1..Len(list)} \cup
  (IF DuplicateBlocks
   THEN {Burst(list[2].attempt, 2, "DATA", 1, list[2].fmt)}
   ELSE {})

NoDelivery == [msg |-> 0, fmt |-> "none", blocks |-> <<>>, whole |-> TRUE, accepted |-> FALSE]
NoAck == [kind |-> "none", msg |-> 0, fmt |-> "none", seq |-> 0, peer |-> 0, whole |-> TRUE]
Ack(fmt, whole) == [kind |-> AckKind(fmt), msg |-> 1, fmt |-> fmt, seq |-> 1, peer |-> 7, whole |-> whole]
WrongAck(fmt) == [kind |-> AckKind(fmt), msg |-> 9, fmt |-> fmt, seq |-> 2, peer |-> 8, whole |-> TRUE]
Matches(a, fmt) ==
  /\ a.kind = AckKind(fmt)
  /\ a.msg = 1
  /\ a.fmt = fmt
  /\ a.seq = 1
  /\ a.peer = 7

VARIABLES fmt, txState, attempts, timer, wire, lastList,
          rxMsg, rxFmt, rxBlocks, delivered, seen, acks, wrongPending,
          lastDelivery, lastAck, inbox, opened, openedId, arrived, lastAction

vars == <<fmt, txState, attempts, timer, wire, lastList,
          rxMsg, rxFmt, rxBlocks, delivered, seen, acks, wrongPending,
          lastDelivery, lastAck, inbox, opened, openedId, arrived, lastAction>>

Init ==
  /\ fmt \in Formats
  /\ txState = "queued"
  /\ attempts = 0
  /\ timer = 0
  /\ wire = {}
  /\ lastList = <<>>
  /\ rxMsg = 0
  /\ rxFmt = "none"
  /\ rxBlocks = <<>>
  /\ delivered = <<>>
  /\ seen = {}
  /\ acks = {}
  /\ wrongPending = ForeignAck
  /\ lastDelivery = NoDelivery
  /\ lastAck = NoAck
  /\ inbox = <<2>>
  /\ opened = FALSE
  /\ openedId = 0
  /\ arrived = FALSE
  /\ lastAction = [kind |-> "none", target |-> 0]

CanStart == attempts < MaxTries \/ (BreakRetry /\ attempts = MaxTries)
Start ==
  /\ txState = "queued"
  /\ CanStart
  /\ LET n == attempts + 1
         list == IF BreakFraming THEN BadList(n, fmt) ELSE GoodList(n, fmt)
     IN /\ attempts' = n
        /\ lastList' = list
        /\ wire' = WireOf(list)
  /\ txState' = IF NeedsAck(fmt) THEN "waiting" ELSE "ok"
  /\ timer' = IF NeedsAck(fmt) THEN 2 ELSE 0
  /\ UNCHANGED <<fmt, rxMsg, rxFmt, rxBlocks, delivered, seen, acks, wrongPending,
                  lastDelivery, lastAck, inbox, opened, openedId, arrived, lastAction>>

Deliverable(b) ==
  b \in wire /\
  (ReorderBlocks \/ \A q \in wire :
    CASE b.kind = HeaderFor(fmt) -> TRUE
      [] q.kind = HeaderFor(fmt) -> FALSE
      [] OTHER -> b.block <= q.block)

DeliverHeader(b) ==
  /\ rxMsg' = b.msg
  /\ rxFmt' = b.fmt
  /\ rxBlocks' = <<>>
  /\ UNCHANGED <<delivered, seen, acks, lastDelivery>>

DeliverData(b) ==
  IF rxMsg # b.msg \/ rxFmt # b.fmt THEN
    UNCHANGED <<rxMsg, rxFmt, rxBlocks, delivered, seen, acks, lastDelivery>>
  ELSE
    LET blocks == Append(rxBlocks, b.block)
        whole == blocks = <<1, 2>>
        accept == whole \/ BreakAssembly
        fresh == b.msg \notin seen \/ BreakDuplicate
    IN IF Len(blocks) < 2 THEN
         /\ rxBlocks' = blocks
         /\ UNCHANGED <<rxMsg, rxFmt, delivered, seen, acks, lastDelivery>>
       ELSE
         /\ rxMsg' = 0
         /\ rxFmt' = "none"
         /\ rxBlocks' = <<>>
         /\ lastDelivery' = [msg |-> b.msg, fmt |-> b.fmt, blocks |-> blocks, whole |-> whole,
                             accepted |-> accept]
         /\ delivered' = IF accept /\ fresh THEN Append(delivered, b.msg) ELSE delivered
         /\ seen' = IF accept THEN seen \cup {b.msg} ELSE seen
         /\ acks' = IF accept /\ NeedsAck(b.fmt) THEN acks \cup {Ack(b.fmt, whole)} ELSE acks

DeliverBurst ==
  \E b \in wire :
    /\ Deliverable(b)
    /\ wire' = wire \ {b}
    /\ IF b.kind = HeaderFor(b.fmt) THEN DeliverHeader(b) ELSE DeliverData(b)
    /\ UNCHANGED <<fmt, txState, attempts, timer, lastList, wrongPending, lastAck,
                    inbox, opened, openedId, arrived, lastAction>>

DropBurst ==
  /\ Losses
  /\ \E b \in wire : wire' = wire \ {b}
  /\ UNCHANGED <<fmt, txState, attempts, timer, lastList, rxMsg, rxFmt, rxBlocks,
                  delivered, seen, acks, wrongPending, lastDelivery, lastAck,
                  inbox, opened, openedId, arrived, lastAction>>

AckChoice == acks \cup (IF wrongPending THEN {WrongAck(fmt)} ELSE {})
DeliverAck ==
  /\ txState = "waiting"
  /\ \E a \in AckChoice :
       /\ acks' = acks \ {a}
       /\ wrongPending' = IF a = WrongAck(fmt) THEN FALSE ELSE wrongPending
       /\ IF Matches(a, fmt) \/ BreakAck THEN
            /\ txState' = "ok"
            /\ timer' = 0
            /\ lastAck' = a
          ELSE
            UNCHANGED <<txState, timer, lastAck>>
  /\ UNCHANGED <<fmt, attempts, wire, lastList, rxMsg, rxFmt, rxBlocks,
                  delivered, seen, lastDelivery, inbox, opened, openedId, arrived, lastAction>>

DropAck ==
  /\ AckLoss
  /\ acks # {}
  /\ \E a \in acks : acks' = acks \ {a}
  /\ UNCHANGED <<fmt, txState, attempts, timer, wire, lastList, rxMsg, rxFmt, rxBlocks,
                  delivered, seen, wrongPending, lastDelivery, lastAck,
                  inbox, opened, openedId, arrived, lastAction>>

Tick ==
  /\ txState = "waiting"
  /\ IF timer > 1 THEN
       /\ timer' = timer - 1
       /\ UNCHANGED txState
     ELSE IF BreakTimeout THEN
       /\ timer' = 0
       /\ UNCHANGED txState
     ELSE
       /\ timer' = 0
       /\ txState' = IF attempts < MaxTries \/ BreakRetry THEN "queued" ELSE "failed"
  /\ wire' = IF timer = 1 THEN {} ELSE wire
  /\ IF timer = 1 THEN
       /\ rxMsg' = 0
       /\ rxFmt' = "none"
       /\ rxBlocks' = <<>>
     ELSE UNCHANGED <<rxMsg, rxFmt, rxBlocks>>
  /\ UNCHANGED <<fmt, attempts, lastList, delivered, seen, acks, wrongPending,
                  lastDelivery, lastAck, inbox, opened, openedId, arrived, lastAction>>

Open ==
  /\ ~opened
  /\ inbox # <<>>
  /\ opened' = TRUE
  /\ openedId' = Head(inbox)
  /\ UNCHANGED <<fmt, txState, attempts, timer, wire, lastList, rxMsg, rxFmt, rxBlocks,
                  delivered, seen, acks, wrongPending, lastDelivery, lastAck,
                  inbox, arrived, lastAction>>

Arrival ==
  /\ InboxArrival
  /\ opened
  /\ ~arrived
  /\ inbox' = <<3>> \o inbox
  /\ arrived' = TRUE
  /\ UNCHANGED <<fmt, txState, attempts, timer, wire, lastList, rxMsg, rxFmt, rxBlocks,
                  delivered, seen, acks, wrongPending, lastDelivery, lastAck,
                  opened, openedId, lastAction>>

Shown == IF ~opened THEN 0 ELSE IF StableOpen THEN openedId ELSE Head(inbox)
Act ==
  /\ opened
  /\ arrived
  /\ lastAction.kind = "none"
  /\ \E k \in {"reply", "delete"} : lastAction' = [kind |-> k, target |-> Shown]
  /\ UNCHANGED <<fmt, txState, attempts, timer, wire, lastList, rxMsg, rxFmt, rxBlocks,
                  delivered, seen, acks, wrongPending, lastDelivery, lastAck,
                  inbox, opened, openedId, arrived>>

Next == Start \/ DeliverBurst \/ DropBurst \/ DeliverAck \/ DropAck \/ Tick \/ Open \/ Arrival \/ Act
Spec == Init /\ [][Next]_vars

\* TS 102 361-1 8.2, 9.2.6, 9.2.12-9.2.14: a header precedes the packet's data blocks.
HeaderAndBlocks ==
  lastList = <<>> \/
  /\ Len(lastList) = 3
  /\ lastList[1].kind = HeaderFor(lastList[1].fmt)
  /\ lastList[2].kind = "DATA" /\ lastList[2].block = 1
  /\ lastList[3].kind = "DATA" /\ lastList[3].block = 2
  /\ \A i \in 1..3 : lastList[i].msg = 1 /\ lastList[i].fmt = fmt

\* TS 102 361-1 8.2.2 and TS 102 361-3 5.3, 6.0: only a whole packet whose message CRC passes is delivered.
DeliveredWhole == ~lastDelivery.accepted \/ lastDelivery.whole

\* TS 102 361-1 9.3.23-9.3.24 and RadioFoundry dmr-data.md 3/5: a retry is acknowledged again, not stored twice.
AtMostOnce == \A i, j \in 1..Len(delivered) : i # j => delivered[i] # delivered[j]

\* TS 102 361-3 5.4.2.2 and 6.4: ACK follows successful block and fragment checks; dmr-data.md 5.1 does the same for TMS.
ResponseAfterWhole == \A a \in acks : a.whole

\* TS 102 361-3 5.4.1.3/5.4.2.1: a response credits the addressed request; dmr-data.md 5.1 adds the TMS sequence.
CreditMatchesMessage == lastAck.kind = "none" \/ Matches(lastAck, fmt)

\* TS 102 361-3 5.4.2.1: attempts stop at N_RtryLmt; RadioFoundry dmr-data.md 5.1/5.2 sets that limit to two.
RetryLimit == attempts <= MaxTries /\ (txState = "failed" => attempts = MaxTries)

\* TS 102 361-3 5.4.2.1: expiry either starts a permitted retry or denies the transmission.
TimeoutResolved == txState # "waiting" \/ timer > 0

\* RadioFoundry dmr-data.md 5 and dmr_data_api.h's inbox contract: an arrival does not replace the message being read.
OpenIdentity == ~opened \/ Shown = openedId

\* RadioFoundry dmr-data.md 5 and dmr_data_api.h's reply/delete contract: actions apply to the opened message.
ActionTargetsOpen == lastAction.kind = "none" \/ lastAction.target = openedId
====
