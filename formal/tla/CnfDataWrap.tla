---- MODULE CnfDataWrap ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
EXTENDS CnfData

\* Keep message 1's ACK while giving up messages 1–8. Lose message 9, then deliver
\* the retained ACK. Every action is an unchanged transition from CnfData.
WrapNext ==
  CASE st = "idle" -> SendNew
    [] pkt # None /\ next = 1 -> Receive
    [] pkt # None -> Lose /\ pkt' = None
    [] next = NMsg -> GetResp
    [] OTHER -> GiveUp
====
