---- MODULE MenuNavigation ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* Brightness and dimmed Voice prompts. One nested group of the Settings tree.
\* docs/user/05-keys-and-navigation.md lines 9-23 and 17-settings.md lines 11-25,49,57.
EXTENDS Naturals
CONSTANT Fault
VARIABLES typed, depth, focus, editing, draft, live, stored, expected, heard, voice, backOK
vars == <<typed,depth,focus,editing,draft,live,stored,expected,heard,voice,backOK>>
Init == /\ typed = 100 /\ depth = 2 /\ focus \in {"brightness","voice"} /\ editing = FALSE
        /\ draft = 100 /\ live = 100 /\ stored = 100 /\ expected = 100
        /\ heard = FALSE /\ voice = FALSE /\ backOK = TRUE
Enter == /\ depth < 3 /\ depth' = depth+1
         /\ UNCHANGED <<typed,focus,editing,draft,live,stored,expected,heard,voice,backOK>>
Open == /\ depth = 3 /\ ~editing
        /\ editing' = (focus = "brightness") /\ draft' = live /\ typed' = live
        /\ voice' = (focus = "voice" /\ Fault = "disabled")
        /\ UNCHANGED <<depth,focus,live,stored,expected,heard,backOK>>
Type(n) == /\ editing /\ draft' = n /\ typed' = n
           /\ UNCHANGED <<depth,focus,editing,live,stored,expected,heard,voice,backOK>>
Call == /\ editing /\ heard' = ~heard
        /\ live' = IF Fault = "leak" THEN draft ELSE live
        /\ draft' = IF Fault = "dropDraft" THEN live ELSE draft
        /\ UNCHANGED <<typed,depth,focus,editing,stored,expected,voice,backOK>>
Valid(n) == n >= 10 /\ n <= 100 /\ n % 10 = 0
Confirm == /\ editing /\ editing' = FALSE
           /\ expected' = IF Valid(draft) THEN draft ELSE expected
           /\ live' = IF Valid(draft) \/ Fault = "badStep" THEN draft ELSE live
           /\ stored' = live'
           /\ UNCHANGED <<typed,depth,focus,draft,heard,voice,backOK>>
Back(long) ==
  /\ depth > 0 /\ editing' = FALSE
  /\ depth' = IF long /\ Fault # "trapped" THEN 0 ELSE IF editing THEN depth ELSE depth-1
  /\ backOK' = IF long THEN depth' = 0 ELSE IF editing THEN depth' = 3 ELSE depth'+1 = depth
  /\ stored' = IF editing /\ Fault = "saveOnBack" THEN draft ELSE stored
  /\ UNCHANGED <<typed,focus,draft,live,expected,heard,voice>>
Restart == /\ depth' = 0 /\ live' = stored /\ editing' = FALSE /\ heard' = FALSE
           /\ UNCHANGED <<typed,focus,draft,stored,expected,voice,backOK>>
Next == Enter \/ Open \/ (\E n \in {0,10,50,55,100,110}: Type(n)) \/ Call \/ Confirm
        \/ Back(TRUE) \/ Back(FALSE) \/ Restart
Committed == stored = expected /\ live = expected /\ Valid(stored)
Disabled == ~voice
Exit == backOK /\ (editing => depth = 3 /\ focus = "brightness")
Preserved == editing => draft = typed
====
