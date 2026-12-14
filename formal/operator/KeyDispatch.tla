---- MODULE KeyDispatch ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* One stored alternate TG. Home and the picker have different C save paths.
\* docs/user/05-keys-and-navigation.md lines 9-12 and 108-110, 09-dmr.md lines 61-72.
EXTENDS Naturals
CONSTANT Fault
VARIABLES phase, tg, saved, shown, held, shorts, longs, source, power, want, dst
vars == <<phase,tg,saved,shown,held,shorts,longs,source,power,want,dst>>
Init == /\ phase = "idle" /\ tg = 201 /\ saved = 201 /\ shown = 201
        /\ held = FALSE /\ shorts = 0 /\ longs = 0 /\ source = "home" /\ power = FALSE
        /\ want = 201 /\ dst = 0
Step == /\ phase = "idle" /\ phase' = "chosen" /\ tg' = 9 /\ shown' = 9
        /\ UNCHANGED <<saved,held,shorts,longs,source,power,want,dst>>
Picker == /\ phase = "idle" /\ phase' = "chosen" /\ shown' = 9 /\ source' = "picker"
          /\ UNCHANGED <<saved,tg,held,shorts,longs,power,want,dst>>
Power == /\ phase = "chosen" /\ source = "home" /\ power' = TRUE
         /\ UNCHANGED <<phase,tg,saved,shown,held,shorts,longs,source,want,dst>>
Down == /\ phase = "chosen" /\ phase' = "down"
        /\ UNCHANGED <<tg,saved,shown,held,shorts,longs,source,power,want,dst>>
Threshold ==
  /\ phase = "down" /\ phase' = "held" /\ longs' = 1 /\ held' = TRUE
  /\ tg' = IF Fault = "advance" THEN 201 ELSE shown
  /\ want' = shown
  /\ UNCHANGED <<shorts,shown,saved,source,power,dst>>
Release ==
  /\ phase \in {"down","held"} /\ phase' = "released"
  /\ shorts' = IF held /\ Fault # "double" THEN 0 ELSE 1
  /\ tg' = IF source = "picker" /\ ~held THEN shown ELSE tg
  /\ UNCHANGED <<held,saved,longs,shown,source,power,want,dst>>
Flush ==
  /\ phase = "released" /\ phase' = "done"
  \* ui_try_save_channel skips target-only, save_channel_job omits contact if power changed too.
  /\ saved' = IF ~held \/ (source = "home" /\ Fault = "omitHome") THEN saved ELSE tg
  /\ UNCHANGED <<tg,shown,held,shorts,longs,source,power,want,dst>>
Use == /\ phase = "done" /\ phase' = "sent" /\ dst' = tg
       /\ UNCHANGED <<tg,saved,shown,held,shorts,longs,source,power,want>>
Return == /\ phase = "sent" /\ phase' = "reselected" /\ tg' = saved /\ dst' = saved
          /\ UNCHANGED <<saved,shown,held,shorts,longs,source,power,want>>
Next == Step \/ Picker \/ Power \/ Down \/ Threshold \/ Release \/ Flush \/ Use \/ Return
        \/ (phase = "reselected" /\ UNCHANGED vars)
Single == shorts + longs <= 1 /\ (phase = "released" => shorts + longs = 1)
NoAdvance == (phase = "held" => tg = shown) /\ (phase = "sent" => dst = shown)
Keep == (phase \in {"done","sent","reselected"} => saved = want) /\ (phase = "reselected" => dst = want)
====
