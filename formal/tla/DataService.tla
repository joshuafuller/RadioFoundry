---- MODULE DataService ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Packet-data service policy around the existing PACKET and CNF-TX models.
\* dmrDataService.c: isForUs, queueReply/queueReplyEntry, txGiveUp, udpTick/udpTxDone.
EXTENDS Naturals, Sequences

CONSTANTS Fixed, Known
VARIABLES lane, phase, packet, accepted, replyIndex, replyQueue, replies, udpCase, udpState
vars == <<lane, phase, packet, accepted, replyIndex, replyQueue, replies, udpCase, udpState>>

Us == 1
TalkGroup == 9
AllCall == 15  \* finite representative of the 24-bit value FFFFFF

Packet(src, dst, group, member, ask, result) ==
  [src |-> src, dst |-> dst, group |-> group, member |-> member, ask |-> ask, result |-> result]
None == Packet(0, 0, FALSE, FALSE, FALSE, "none")
Packets == {
  Packet(2, Us, FALSE, FALSE, TRUE, "ack"),
  Packet(Us, Us, FALSE, FALSE, TRUE, "ack"),
  Packet(2, TalkGroup, TRUE, FALSE, TRUE, "ack"),
  Packet(2, 10, TRUE, TRUE, TRUE, "ack"),
  Packet(2, 10, TRUE, FALSE, TRUE, "ack"),
  Packet(2, AllCall, TRUE, FALSE, TRUE, "ack") }

CurrentForUs(p) ==
  p.src # Us /\ IF p.group THEN (TalkGroup # 0 /\ p.dst = TalkGroup) \/ p.member ELSE p.dst = Us
ExpectedForUs(p) ==
  p.src # Us /\ IF p.group THEN p.dst = AllCall \/ (TalkGroup # 0 /\ p.dst = TalkGroup) \/ p.member ELSE p.dst = Us
ObservedForUs(p) ==
  IF Known THEN p.src # Us
  ELSE IF Fixed THEN ExpectedForUs(p)
  ELSE CurrentForUs(p)

ReplyRequests == <<
  Packet(2, Us, FALSE, FALSE, TRUE, "ack"),
  Packet(3, Us, FALSE, FALSE, FALSE, "ack"),
  Packet(4, TalkGroup, TRUE, FALSE, TRUE, "ack"),
  Packet(5, 10, FALSE, FALSE, TRUE, "ack"),
  Packet(6, Us, FALSE, FALSE, TRUE, "sack"),
  Packet(7, Us, FALSE, FALSE, TRUE, "nack"),
  Packet(8, Us, FALSE, FALSE, TRUE, "ack"),
  Packet(9, Us, FALSE, FALSE, TRUE, "ack"),
  Packet(10, Us, FALSE, FALSE, TRUE, "ack") >>
ReplyRequired(p) == ExpectedForUs(p) /\ ~p.group /\ p.ask /\ p.result \in {"ack", "sack", "nack"}
Reply(p) == [dst |-> p.src, kind |-> p.result, required |-> ReplyRequired(p)]

Init ==
  /\ lane \in {"address", "reply", "udp"}
  /\ phase = "start"
  /\ packet = None
  /\ accepted = FALSE
  /\ replyIndex = 1
  /\ replyQueue = <<>>
  /\ replies = <<>>
  /\ udpCase \in {"ok", "txfail", "giveup", "timeout"}
  /\ udpState = "queued"

Address ==
  /\ lane = "address" /\ phase = "start"
  /\ \E p \in Packets : packet' = p /\ accepted' = ObservedForUs(p)
  /\ phase' = "done"
  /\ UNCHANGED <<lane, replyIndex, replyQueue, replies, udpCase, udpState>>

ReplyReceive ==
  /\ lane = "reply" /\ replyIndex <= Len(ReplyRequests)
  /\ LET p == ReplyRequests[replyIndex]
         enqueue == ReplyRequired(p) \/ Known
     IN /\ packet' = p
        /\ replyQueue' = IF enqueue /\ Len(replyQueue) < 4 THEN Append(replyQueue, Reply(p)) ELSE replyQueue
  /\ replyIndex' = replyIndex + 1
  /\ phase' = IF replyIndex = Len(ReplyRequests) THEN "drain" ELSE phase
  /\ UNCHANGED <<lane, accepted, replies, udpCase, udpState>>

ReplySend ==
  /\ lane = "reply" /\ replyQueue # <<>>
  /\ replies' = Append(replies, Head(replyQueue))
  /\ replyQueue' = Tail(replyQueue)
  /\ UNCHANGED <<lane, phase, packet, accepted, replyIndex, udpCase, udpState>>

UdpStart ==
  /\ lane = "udp" /\ phase = "start" /\ udpCase # "timeout"
  /\ phase' = "sending" /\ udpState' = "sending"
  /\ UNCHANGED <<lane, packet, accepted, replyIndex, replyQueue, replies, udpCase>>
UdpDone ==
  /\ lane = "udp" /\ phase = "sending"
  /\ phase' = "done"
  /\ udpState' = IF udpCase = "ok" THEN "ok" ELSE IF Known /\ udpCase = "giveup" THEN "ok" ELSE "failed"
  /\ UNCHANGED <<lane, packet, accepted, replyIndex, replyQueue, replies, udpCase>>
UdpTimeout ==
  /\ lane = "udp" /\ phase = "start" /\ udpCase = "timeout"
  /\ phase' = "done" /\ udpState' = "failed"
  /\ UNCHANGED <<lane, packet, accepted, replyIndex, replyQueue, replies, udpCase>>

Next == Address \/ ReplyReceive \/ ReplySend \/ UdpStart \/ UdpDone \/ UdpTimeout
Spec == Init /\ [][Next]_vars

Addressing == lane = "address" /\ phase = "done" => accepted = ExpectedForUs(packet)
RepliesAreRequired == lane = "reply" =>
  /\ \A i \in 1..Len(replyQueue) : replyQueue[i].required
  /\ \A i \in 1..Len(replies) : replies[i].required
ReplyQueueBound == lane = "reply" => Len(replyQueue) <= 4
UdpResult == lane = "udp" /\ phase = "done" =>
  udpState = (IF udpCase = "ok" THEN "ok" ELSE "failed")
====
