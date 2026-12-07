---- MODULE CnfRx ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Confirmed single-fragment IP to us (S=0, FSN=1000), two data blocks, one rate, destination and SAP.
\* dmrData.c: confirmedHeader, confirmedBlock, confirmedFinish, cnfAll, dmrDataRxConfirmedActive/End/RetryFlags.
\* dmrDataService.c: dmrDataServiceRxBurst/Tick (CNF_RX_STALL_MS), rxResult, handlePacket, rxDuplicate/peerFind.
\* Each step represents one ordered transmission and its receive/stall (if BF bursts did not arrive, silence >300 ms).
\* Only responses can be late. A lost header leaves the preceding hold untouched and its data bursts are ignored
\* (the preceding collection has already ended). Try 2 follows the response or sender's wait limit. After try 2 the
\* script may move on: the sender either got an ACK or used its retry limit. Only a received SACK selects a subset.
EXTENDS Naturals, FiniteSets, Sequences
CONSTANTS Scenario, Losses, StrictCRC9, ZeroFullOnly, KeepPeer, BreakSack
Slots == 1..2                   \* zero-based on air; 1-based indices here
Plans == CASE Scenario = "giveup" -> <<1, 1, 2, 2>>
           [] Scenario = "age" -> <<1, 1>>
           [] Scenario = "evict" -> <<1, 2, 3, 4, 5, 1>>
           [] OTHER -> <<1, 2, 1, 3, 3, 4>>
Sender(m) == CASE Scenario = "evict" -> m
               [] Scenario = "rx" /\ m = 2 -> 2
               [] OTHER -> 1
ZeroSender(m) == Scenario = "giveup" \/ (Scenario = "rx" /\ Sender(m) = 2)
NS(m) == IF ZeroSender(m) \/ Scenario # "rx" THEN 0
         ELSE CASE m = 1 -> 0 [] m = 3 -> 1 [] OTHER -> 2
Key(m) == <<Sender(m), NS(m)>>
Msgs == 1..5
Empty == [id |-> 0, serial |-> 0, check |-> "empty"]
Blank == [i \in Slots |-> Empty]
Reply(m, k, s) == [id |-> m, kind |-> k, mask |-> s]
NoReply == Reply(0, "timeout", {})
Good(b) == {i \in Slots : b[i].check \in {"ok", "crc32"}}
Filled(b) == {i \in Slots : b[i] # Empty}
VARIABLES step, held, buf, replies, peers, nextPeer, delivered, last
vars == <<step, held, buf, replies, peers, nextPeer, delivered, last>>
Init == /\ step = 1 /\ held = 0 /\ buf = Blank /\ replies = {}
        /\ peers = [i \in 1..5 |-> 0] /\ nextPeer = 1 /\ delivered = <<>> /\ last = [kind |-> "start"]
First == step = 1 \/ \A i \in 1..(step - 1) : Plans[i] # Plans[step]
Answers(m) ==
  LET matching == {r \in replies : Key(r.id) = Key(m)} IN
  IF First THEN {NoReply}
  ELSE IF Losses THEN matching \cup {NoReply}
  ELSE {r \in matching : r.id = m}
\* An answer not chosen may arrive later or never. The "giveup" scenario includes a late old SACK with N(S)=0.
\* crc9: check bits only; payload: CRC-9 and payload bad; crc32: payload damaged but CRC-9 passes.
\* The giveup/age/evict scenarios use only erasures so their counterexamples don't need bit damage.
Outcomes ==
  IF ~Losses \/ Scenario \in {"age", "evict"} THEN {"ok"}
  ELSE IF Scenario = "giveup" THEN {"ok", "lost"}
  ELSE {"ok", "lost", "crc9", "payload", "crc32"}
Headers == IF Losses /\ Scenario \in {"rx", "giveup"} THEN BOOLEAN ELSE {TRUE}
RECURSIVE Intake(_, _, _, _, _, _, _)
Intake(b, m, retry, sent, q, i, arrived) ==
  IF i > 2 THEN b
  ELSE IF i \notin sent \/ q[i] = "lost" THEN Intake(b, m, retry, sent, q, i+1, arrived)
  ELSE LET good == q[i] \in {"ok", "crc32"}
           pos == IF good THEN i ELSE IF retry THEN 0 ELSE arrived
           put == IF pos \in Slots \ Good(b)
                  THEN [b EXCEPT ![pos] = [id |-> m, serial |-> i, check |-> q[i]]]
                  ELSE b
       IN Intake(put, m, retry, sent, q, i+1, arrived+1)
\* Byte abstraction: packet prefixes differ, no CRC-32 collision or valid shorter prefix.
\* CRC-9-only errors leave bytes unchanged. Even a correctly placed, CRC-9-good old block can fail the new CRC-32.
DataIntact(b, m) ==
  \A i \in Slots : /\ b[i].id = m /\ b[i].serial = i /\ b[i].check \in {"ok", "crc9"}
Outcome(b, m, unmatched) ==
  IF DataIntact(b, m) /\ (~StrictCRC9 \/ Good(b) = Slots) THEN "ack"
  ELSE IF Good(b) = Slots \/ unmatched \/ (ZeroFullOnly /\ ZeroSender(m)) THEN "nack"
  ELSE "sack"
PeerIndex(m) ==
  IF KeepPeer THEN Sender(m)
  ELSE LET found == {i \in 1..4 : peers[i] # 0 /\ Sender(peers[i]) = Sender(m)} IN
       IF found = {} THEN nextPeer ELSE CHOOSE i \in found : TRUE
Accept(m) ==
  LET i == PeerIndex(m)
      old == peers[i]
      used == old # 0 /\ Sender(old) = Sender(m)
      \* Each modeled packet has a distinct folded payload CRC, except its own retries.
      dup == used /\ old = m /\ (KeepPeer \/ Scenario # "age" \/ First)
  IN /\ peers' = [peers EXCEPT ![i] = m]
     /\ nextPeer' = (IF used \/ KeepPeer THEN nextPeer ELSE (nextPeer % 4) + 1)
     /\ delivered' = (IF dup THEN delivered ELSE Append(delivered, m))
Skip(m, a) ==
  /\ a.kind = "ack"
  /\ last' = [kind |-> "sender got ACK", id |-> m, answer |-> a]
  /\ replies' = replies \ {a}
  /\ UNCHANGED <<held, buf, peers, nextPeer, delivered>>
Air(m, a) ==
  /\ a.kind # "ack"
  /\ LET sent == IF a.kind = "sack" THEN a.mask ELSE Slots IN
     \E header \in Headers, q \in [Slots -> Outcomes] :
       /\ sent # {}
       /\ \A i \in Slots \ sent : q[i] = "ok"
       /\ LET retry == ~First /\ held # 0 /\ Key(held) = Key(m)
              start == IF retry THEN buf ELSE Blank
              b == Intake(start, m, retry, sent, q, 1, 1)
              k == Outcome(b, m, ~First /\ ~retry)
              mask == IF k # "sack" THEN {} ELSE IF BreakSack THEN Slots ELSE Slots \ Good(b)
          IN IF ~header THEN
               /\ last' = [kind |-> "lost header", id |-> m, first |-> First]
               /\ replies' = replies \ {a}
               /\ UNCHANGED <<buf, held, peers, nextPeer, delivered>>
             ELSE
               /\ held' = (IF k = "sack" THEN m ELSE 0)
               /\ buf' = (IF k = "sack" THEN [i \in Slots |-> IF i \in Good(b) THEN b[i] ELSE Empty] ELSE Blank)
               /\ replies' = (replies \ {a}) \cup {Reply(m, k, mask)}
               /\ last' = [kind |-> k, id |-> m, first |-> First, matched |-> retry, prior |-> held,
                           sent |-> sent, check |-> q, start |-> start, blocks |-> b, mask |-> mask, answer |-> a]
               /\ IF k = "ack" THEN Accept(m) ELSE UNCHANGED <<peers, nextPeer, delivered>>
Send == step <= Len(Plans) /\ step' = step+1 /\ LET m == Plans[step] IN \E a \in Answers(m) : Skip(m, a) \/ Air(m, a)
Next == Send \/ (step > Len(Plans) /\ UNCHANGED vars)
Spec == Init /\ [][Next]_vars

\* TS 102 361-1 9.3.24: "N(S) = VI, then the packet is a duplicate"; 9.3.23: S "disables the rejection
\* of duplicate messages when it is asserted" (S is clear in this lane).
AtMostOnce == \A i, j \in 1..Len(delivered) : i # j => delivered[i] # delivered[j]
\* TS 102 361-1 9.2.2-9.2.3: "The CRC-9 shall be used for DBSN and user data";
\* TS 102 361-3 5.4.2.2 / 5.4.3.2: Block CRC Failures => SACK, Fragment CRC Passed => ACK (fig. 5.9/5.12).
Checked == last.kind = "ack" => Good(last.blocks) = Slots /\ DataIntact(last.blocks, last.id)
\* TS 102 361-1 8.2.2.3/table 8.3: a flag "is set to 0[2] to indicate that the block should be retried";
\* TS 102 361-3 5.4.1: "the list of blocks whose CRC is not matching" (also include missing blocks).
ExactSack == last.kind = "sack" =>
  last.mask = {i \in Slots : last.blocks[i].id # last.id \/ last.blocks[i].serial # i \/
                            last.blocks[i].check \notin {"ok", "crc32"}}
\* TS 102 361-3 5.4.1: "the sender retransmits the listed block(s)"; TS 102 361-1 8.2.2.2:
\* "On subsequent retries, the sender sends the corrupted blocks with their serial numbers."
SelectiveWrites == last.kind \in {"ack", "nack", "sack"} /\ last.matched =>
  \A i \in Slots : last.blocks[i] # last.start[i] => i \in last.sent \ Good(last.start)
\* TS 102 361-1 9.3.24: N(S) is "used to identify each request packet"; TS 102 361-3 5.4.1:
\* C_HEAD F=0 indicates "a partial message with regards to the DLL", not a different packet.
OnePacket == last.kind \in {"ack", "nack", "sack"} =>
  \A i \in Filled(last.blocks) : last.blocks[i].id = last.id
\* TS 102 361-3 5.4.3.1.3: at N_RtryLmt "the number of air interface retries was exhausted";
\* TS 102 361-1 9.3.24: N(S) "is incremented modulo 8 for each new data packet" (the zero sender doesn't).
NoOldHold == Scenario = "giveup" /\ last.kind \in {"ack", "nack", "sack"} /\ last.id = 2 =>
  ~last.matched \/ last.prior = 2 \/ Filled(last.start) = {}
====
