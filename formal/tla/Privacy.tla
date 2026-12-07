---- MODULE Privacy ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* dmr_call.c rx_late_entry, rx_resuming, rx_pi_header, rx_voice/rx_play receive gating and transmit metadata,
\* dmrPrivacy.c/dmrAes.c key hooks, dmrData.c queue policy, and the hotspot PI-header capability split.
EXTENDS Naturals, FiniteSets

CONSTANTS SuppressClearMetadata, MutPlayNoPi, MutEarlyLate, MutDropResumePi

None == "none"
OurKey == 5
OtherKey == 7
Content == {"voice", "data", "alias", "gps"}

VARIABLES scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
          lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
          cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
          clearOut, protectedOut, blocked, hotspotCapable, hotspotPi
vars == <<scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
          lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
          cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
          clearOut, protectedOut, blocked, hotspotCapable, hotspotPi>>

Init ==
  /\ scheme = None
  /\ callOpen = FALSE
  /\ lcPrivate = FALSE
  /\ pendingPi = 0
  /\ piSeen = FALSE
  /\ piKey = 0
  /\ badAudio = FALSE
  /\ lateCount = 0
  /\ latePrivate = FALSE
  /\ lateSame = FALSE
  /\ lateStarted = FALSE
  /\ lateEvidence = 0
  /\ cut = FALSE
  /\ savedPi = FALSE
  /\ savedKey = 0
  /\ resumed = FALSE
  /\ expectedPi = FALSE
  /\ expectedKey = 0
  /\ clearOut = {}
  /\ protectedOut = {}
  /\ blocked = {}
  /\ hotspotCapable = None
  /\ hotspotPi = FALSE

Select(s) ==
  /\ scheme = None
  /\ s \in {"basic", "anytone", "aes"}
  /\ scheme' = s
  /\ UNCHANGED <<callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
                  clearOut, protectedOut, blocked, hotspotCapable, hotspotPi>>

HearPi(k) ==
  /\ k \in {OurKey, OtherKey}
  /\ IF callOpen
        THEN /\ piSeen' = TRUE /\ piKey' = k /\ pendingPi' = 0
             /\ resumed' = FALSE /\ expectedPi' = FALSE /\ expectedKey' = 0
        ELSE /\ pendingPi' = k /\ UNCHANGED <<piSeen, piKey, resumed, expectedPi, expectedKey>>
  /\ UNCHANGED <<scheme, callOpen, lcPrivate, badAudio, clearOut, protectedOut,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, blocked, hotspotCapable, hotspotPi>>

OpenRx(private, late, resume, evidence) ==
  LET pending == private /\ pendingPi # 0
      keep == resume /\ savedPi /\ ~MutDropResumePi
  IN /\ callOpen' = TRUE
     /\ lcPrivate' = private
     /\ piSeen' = (pending \/ keep)
     /\ piKey' = IF pending THEN pendingPi ELSE IF keep THEN savedKey ELSE 0
     /\ pendingPi' = 0
     /\ lateCount' = 0
     /\ lateStarted' = late
     /\ lateEvidence' = evidence
     /\ cut' = FALSE
     /\ savedPi' = FALSE
     /\ savedKey' = 0
     /\ resumed' = resume
     /\ expectedPi' = (resume /\ (pending \/ savedPi))
     /\ expectedKey' = IF pending THEN pendingPi ELSE IF savedPi THEN savedKey ELSE 0
     /\ UNCHANGED <<latePrivate, lateSame>>

StartRx(private) ==
  /\ ~callOpen
  \* A pending PI is attached only to an LC carrying the privacy service option (rx_lc).
  /\ OpenRx(private, FALSE, FALSE, 0)
  /\ UNCHANGED <<scheme, badAudio, clearOut, protectedOut, blocked,
                  hotspotCapable, hotspotPi>>

\* rx_late_entry requires two consecutive voice bursts. same says the LC is the faded call's LC.
LateBurst(private, same) ==
  /\ ~callOpen
  /\ IF lateCount = 1 /\ private = latePrivate /\ same = lateSame
        THEN /\ OpenRx(private, TRUE, cut /\ same, 2)
        ELSE IF MutEarlyLate
          THEN /\ OpenRx(private, TRUE, cut /\ same, 1)
          ELSE /\ lateCount' = 1
               /\ latePrivate' = private
               /\ lateSame' = same
               /\ lateStarted' = FALSE
               /\ lateEvidence' = 0
               /\ UNCHANGED <<callOpen, lcPrivate, pendingPi, piSeen, piKey,
                               cut, savedPi, savedKey, resumed, expectedPi, expectedKey>>
  /\ UNCHANGED <<scheme, badAudio, clearOut, protectedOut, blocked,
                  hotspotCapable, hotspotPi>>

\* rx_end after fade/sync loss leaves the PI state available to rx_resuming for the same LC.
CutRx ==
  /\ callOpen
  /\ callOpen' = FALSE
  /\ lcPrivate' = FALSE
  /\ savedPi' = piSeen
  /\ savedKey' = piKey
  /\ piSeen' = FALSE
  /\ piKey' = 0
  /\ cut' = TRUE
  /\ lateCount' = 0
  /\ lateStarted' = FALSE
  /\ lateEvidence' = 0
  /\ resumed' = FALSE
  /\ expectedPi' = FALSE
  /\ expectedKey' = 0
  /\ UNCHANGED <<scheme, pendingPi, latePrivate, lateSame, badAudio,
                  clearOut, protectedOut, blocked, hotspotCapable, hotspotPi>>

EndRx ==
  /\ callOpen
  /\ callOpen' = FALSE
  /\ lcPrivate' = FALSE
  /\ piSeen' = FALSE
  /\ piKey' = 0
  /\ lateCount' = 0
  /\ lateStarted' = FALSE
  /\ lateEvidence' = 0
  /\ cut' = FALSE
  /\ savedPi' = FALSE
  /\ savedKey' = 0
  /\ resumed' = FALSE
  /\ expectedPi' = FALSE
  /\ expectedKey' = 0
  /\ UNCHANGED <<scheme, pendingPi, badAudio, clearOut, protectedOut, blocked,
                  latePrivate, lateSame, hotspotCapable, hotspotPi>>

RxVoice ==
  /\ callOpen
  /\ LET encrypted == lcPrivate \/ piSeen
         decrypts == IF piSeen THEN scheme = "aes" /\ piKey = OurKey
                     ELSE scheme = "basic"
     IN /\ badAudio' = IF encrypted /\ ~decrypts /\ MutPlayNoPi THEN TRUE ELSE badAudio
  /\ UNCHANGED <<scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
                  clearOut, protectedOut, blocked, hotspotCapable, hotspotPi>>

TxVoice ==
  /\ scheme # None
  /\ protectedOut' = protectedOut \cup {"voice"}
  /\ UNCHANGED <<scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
                  clearOut, blocked, hotspotCapable, hotspotPi>>

TxData ==
  /\ scheme # None
  /\ IF scheme = "basic"
        THEN /\ protectedOut' = protectedOut \cup {"data"} /\ UNCHANGED blocked
        ELSE /\ blocked' = blocked \cup {"data"} /\ UNCHANGED protectedOut
  /\ UNCHANGED <<scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
                  clearOut, hotspotCapable, hotspotPi>>

TxAlias ==
  /\ scheme # None
  /\ IF SuppressClearMetadata
        THEN /\ blocked' = blocked \cup {"alias"} /\ UNCHANGED clearOut
        ELSE /\ clearOut' = clearOut \cup {"alias"} /\ UNCHANGED blocked
  /\ UNCHANGED <<scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
                  protectedOut, hotspotCapable, hotspotPi>>

TxGps ==
  /\ scheme # None
  /\ IF scheme = "aes" \/ SuppressClearMetadata
        THEN /\ blocked' = blocked \cup {"gps"} /\ UNCHANGED clearOut
        ELSE /\ clearOut' = clearOut \cup {"gps"} /\ UNCHANGED blocked
  /\ UNCHANGED <<scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
                  protectedOut, hotspotCapable, hotspotPi>>

HotspotStart(capable) ==
  /\ hotspotCapable = None
  /\ hotspotCapable' = capable
  /\ hotspotPi' = (capable = "passes")
  /\ UNCHANGED <<scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
                  clearOut, protectedOut, blocked>>

HotspotHeader ==
  /\ hotspotCapable # None
  \* hotspotSplit/hotspotSfr forward DT 0; the legacy simplex path accepts and drops it.
  /\ hotspotPi' = (hotspotCapable = "passes")
  /\ UNCHANGED <<scheme, callOpen, lcPrivate, pendingPi, piSeen, piKey, badAudio,
                  lateCount, latePrivate, lateSame, lateStarted, lateEvidence,
                  cut, savedPi, savedKey, resumed, expectedPi, expectedKey,
                  clearOut, protectedOut, blocked, hotspotCapable>>

Next ==
  (\E s \in {"basic", "anytone", "aes"} : Select(s)) \/
  (\E k \in {OurKey, OtherKey} : HearPi(k)) \/ StartRx(FALSE) \/ StartRx(TRUE) \/
  (\E private \in BOOLEAN, same \in BOOLEAN : LateBurst(private, same)) \/ CutRx \/ EndRx \/ RxVoice \/
  TxVoice \/ TxData \/ TxAlias \/ TxGps \/ HotspotStart("drops") \/ HotspotStart("passes") \/ HotspotHeader

Spec == Init /\ [][Next]_vars

\* A PI before late entry belongs only to a private LC; without PI, or with another key ID, AES voice is dropped.
NoWrongAudio == ~badAudio
\* 361-2 5.2.1.3.3.5 receives an embedded LC over four bursts; the C additionally waits for a two-voice-burst pair.
LateEntryPair == ~lateStarted \/ lateEvidence = 2
\* A same-LC resume retains the PI selected for that over; a new pending PI supersedes it.
ResumeKeepsPi == ~resumed \/ ~expectedPi \/ (piSeen /\ piKey = expectedKey)
\* An encrypted channel encrypts a data form or refuses it; AES and Anytone have no data form today.
DataCovered == scheme = None \/ "data" \notin clearOut
\* A privacy-capable hotspot path preserves the PI header. The non-capable path's documented contract drops it.
HotspotContract == hotspotCapable # "passes" \/ hotspotPi
\* Owner policy: content on an encrypted channel is encrypted or blocked, never clear.
AllContentCovered == clearOut \cap Content = {}
====
