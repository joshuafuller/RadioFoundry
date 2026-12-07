---- MODULE CsbkFields ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Field-width control for the CSBK and MBC layouts proved bit-for-bit in Lean.
EXTENDS Integers, Sequences

CONSTANT Mutant

Fields ==
  << [name |-> "common-op", width |-> 6],
     [name |-> "common-fid", width |-> 8],
     [name |-> "radio-form", width |-> 1],
     [name |-> "radio-first", width |-> 24],
     [name |-> "radio-second", width |-> 24],
     [name |-> "emergency-group", width |-> 1],
     [name |-> "address-dst", width |-> 24],
     [name |-> "address-src", width |-> 24],
     [name |-> "aloha-version", width |-> 3],
     [name |-> "aloha-mask", width |-> 5],
     [name |-> "aloha-service", width |-> 2],
     [name |-> "aloha-wait", width |-> 4],
     [name |-> "aloha-backoff", width |-> 4],
     [name |-> "aloha-syscode", width |-> 16],
     [name |-> "ahoy-options", width |-> 7],
     [name |-> "ahoy-blocks", width |-> 2],
     [name |-> "ahoy-kind", width |-> 4],
     [name |-> "ack-info", width |-> 7],
     [name |-> "ack-reason", width |-> 8],
     [name |-> "mbc-channel", width |-> 12],
     [name |-> "mbc-mhz", width |-> 10],
     [name |-> "mbc-step", width |-> 13] >>

VARIABLE index
vars == <<index>>

Field == Fields[((index - 1) \div 2) + 1]
Value == IF index % 2 = 1 THEN 0 ELSE (2 ^ Field.width) - 1
WireWidth == IF Mutant /\ Field.name = "ack-reason" THEN Field.width - 1 ELSE Field.width
Decoded == Value % (2 ^ WireWidth)

Init == index = 1
Next == index < 2 * Len(Fields) /\ index' = index + 1
Spec == Init /\ [][Next]_vars

RoundTrip == Decoded = Value
FieldRange == Decoded \in 0..((2 ^ Field.width) - 1)
====
