---- MODULE CnfResponse ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* The on-wire discriminator in the single-peer confirmed-data model.
LinkAck(st, ns, kind, seq) == st = "wait" /\ kind = "ack" /\ seq = ns
====
