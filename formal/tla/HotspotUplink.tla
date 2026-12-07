---- MODULE HotspotUplink ----
\* SPDX-License-Identifier: MIT
\* Copyright (c) 2026 The RadioFoundry Authors
\* RF -> MMDVM host: hotspotUplinkBurst, callOpen/callClose, hotspotUplinkLost and hotspotUplinkData (split),
\* hotspotUplinkReset, hotspotSplit rx_lost/rx_voice/rx_burst/rx_poll, and sfrUplinkBurst/sfrRunner/up_burst (SFR).
\* The RF program is the protocol input. Path/Firmware select only the implementation transducer.
EXTENDS Naturals, Sequences, FiniteSets
CONSTANTS Path, Firmware, Scenarios, Mutant

Calls == 1..2
Other(c) == 3 - c
Evt(k, c, i, known, dt) == [k |-> k, c |-> c, i |-> i, known |-> known, dt |-> dt]
H(c) == Evt("H", c, 0, TRUE, 0)
V(c, i, known, dt) == Evt("V", c, i, known, dt)
T(c) == Evt("T", c, 0, TRUE, 60)
P == Evt("P", 0, 0, FALSE, 60)
D(i, dt) == Evt("D", 0, i, FALSE, dt) \* 0 Idle, 1 CRC-bearing anchor, 2 data block
VR(c) == [j \in 1..6 |-> V(c, j - 1, TRUE, 60)]
Polls(n) == [j \in 1..n |-> P]

Program(s) ==
  CASE s = "control" -> <<H(1)>> \o VR(1) \o <<T(1)>>
    [] s = "missed" -> <<H(1), V(1, 0, TRUE, 60), V(1, 1, TRUE, 60),
                          V(1, 3, TRUE, 120), V(1, 4, TRUE, 60), V(1, 5, TRUE, 60), T(1)>>
    [] s = "late" -> <<V(1, 0, FALSE, 0), V(1, 1, FALSE, 60), V(1, 2, FALSE, 60),
                        V(1, 3, FALSE, 60), V(1, 4, FALSE, 60), V(1, 5, TRUE, 60), T(1)>>
    [] s = "handoff" -> <<H(1), V(1, 0, TRUE, 60), H(2)>> \o VR(2) \o <<T(2)>>
    [] s = "extraTerm" -> <<H(1)>> \o VR(1) \o <<T(1), T(1), T(1)>>
    [] s = "wrongTerm" -> <<H(1)>> \o VR(1) \o <<T(2)>>
    [] s = "lost" -> <<H(1), V(1, 0, TRUE, 60)>> \o Polls(10)
    [] s = "unknown" -> <<V(1, 0, FALSE, 0), V(1, 1, FALSE, 60)>> \o Polls(10)
    [] s = "data" -> <<D(2, 0), D(0, 1), D(1, 1), D(2, 400), D(2, 401), D(1, 1), D(2, 400)>>

Frame(k, c, i, at, since, fill, timed) ==
  [k |-> k, c |-> c, i |-> i, at |-> at, since |-> since, fill |-> fill, timed |-> timed]
FH(c, at) == Frame("H", c, 0, at, 0, FALSE, FALSE)
FV(c, i, at, fill) == Frame("V", c, i, at, 0, fill, FALSE)
FT(c, at) == Frame("T", c, 0, at, 0, FALSE, FALSE)
FL(c, at, since, timed) == Frame("L", c, 0, at, since, FALSE, timed)
Fill(c, first, stop, at) ==
  LET n == (stop + 6 - first) % 6
  IN [j \in 1..n |-> FV(c, (first + j - 1) % 6, at, TRUE)]

U0 == [open |-> FALSE, announced |-> FALSE, voiced |-> FALSE, call |-> 0,
       last |-> 5, at |-> 0, held |-> FALSE, dataOpen |-> FALSE, dataAt |-> 0]
Opened(u, c, at) == [u EXCEPT !.open = TRUE, !.announced = FALSE, !.voiced = FALSE,
                     !.call = c, !.last = 5, !.at = at, !.held = FALSE]
Closed(u, at) == [u EXCEPT !.open = FALSE, !.announced = FALSE, !.voiced = FALSE,
                  !.last = 5, !.at = at, !.held = FALSE]
Announced(u, c, i, at) == [u EXCEPT !.open = TRUE, !.announced = TRUE, !.voiced = TRUE,
                           !.call = c, !.last = i, !.at = at, !.held = FALSE]
Result(u, fs) == [u |-> u, frames |-> fs]

ProtocolLimit == IF Path = "split" THEN 500 ELSE 300
FirmwareLimit == IF Mutant = "earlyLost" THEN 120 ELSE ProtocolLimit

PollStep(u, at, announceOnly) ==
  IF u.open /\ at - u.at > FirmwareLimit
  THEN LET fs == IF ~announceOnly \/ u.announced THEN <<FL(u.call, at, at - u.at, TRUE)>> ELSE <<>>
       IN Result(Closed(u, at), fs)
  ELSE Result(u, <<>>)

SplitHeader(u, e, at) ==
  LET handoff == u.open /\ u.announced /\ u.call # e.c
      fs == (IF handoff THEN <<FL(u.call, at, 0, FALSE)>> ELSE <<>>) \o <<FH(e.c, at)>>
      x == IF handoff \/ ~u.open THEN Opened(u, e.c, at) ELSE u
  IN Result([x EXCEPT !.announced = TRUE, !.call = e.c, !.last = 5, !.at = at], fs)

SplitVoice(u, e, at) ==
  LET x == IF u.open THEN u ELSE Opened(u, e.c, at)
  IN IF ~x.announced
     THEN IF ~e.known THEN Result([x EXCEPT !.at = at], <<>>)
          ELSE Result(Announced(x, e.c, e.i, at),
                      <<FH(e.c, at)>> \o Fill(e.c, 0, e.i, at) \o <<FV(e.c, e.i, at, FALSE)>>)
     ELSE LET expected == (x.last + 1) % 6
              missing == (e.i + 6 - expected) % 6
              fill == IF missing > 0 /\ e.dt + 30 >= (missing + 1) * 60
                      THEN Fill(x.call, expected, e.i, at) ELSE <<>>
          IN Result([x EXCEPT !.voiced = TRUE, !.last = e.i, !.at = at],
                    fill \o <<FV(x.call, e.i, at, FALSE)>>)

SplitStep(u, e, at) ==
  CASE e.k = "P" -> PollStep(u, at, TRUE)
    [] e.k = "H" -> SplitHeader(u, e, at)
    [] e.k = "V" -> SplitVoice(u, e, at)
    [] e.k = "T" ->
       IF ~u.open THEN Result(u, <<>>)
       ELSE LET fs == IF u.announced THEN <<FT(u.call, at)>> ELSE <<>> IN Result(Closed(u, at), fs)

SfrReady(u, e, at) ==
  IF ~u.open /\ ~u.held /\ e.i = 0
  THEN Result([u EXCEPT !.held = TRUE], <<>>)
  ELSE Result(IF u.open THEN u ELSE Opened(u, e.c, at), <<>>)

SfrVoice(u, e, at, fixed) ==
  LET ready == SfrReady(u, e, at)
      x == ready.u
  IN IF ~x.open
     THEN ready
     ELSE IF ~x.announced
          THEN IF ~e.known THEN Result([x EXCEPT !.at = at], <<>>)
               ELSE LET fill == IF fixed THEN Fill(e.c, 0, e.i, at) ELSE <<>>
                    IN Result(Announced(x, e.c, e.i, at),
                              <<FH(e.c, at)>> \o fill \o <<FV(e.c, e.i, at, FALSE)>>)
          ELSE LET expected == (x.last + 1) % 6
                   missing == (e.i + 6 - expected) % 6
                   fill == IF fixed /\ missing > 0 /\ e.dt + 30 >= (missing + 1) * 60
                           THEN Fill(x.call, expected, e.i, at) ELSE <<>>
               IN Result([x EXCEPT !.voiced = TRUE, !.last = e.i, !.at = at],
                         fill \o <<FV(x.call, e.i, at, FALSE)>>)

SfrHeader(u, e, at, fixed) ==
  LET handoff == fixed /\ u.open /\ u.announced /\ (u.voiced \/ u.call # e.c)
      fs == (IF handoff THEN <<FL(u.call, at, 0, FALSE)>> ELSE <<>>) \o <<FH(e.c, at)>>
      x == IF handoff \/ ~u.open THEN Opened(u, e.c, at) ELSE u
  IN Result([x EXCEPT !.announced = TRUE, !.voiced = FALSE, !.call = e.c, !.last = 5, !.at = at], fs)

SfrTerm(u, e, at, fixed) ==
  IF ~u.open
  THEN Result(u, <<>>) \* sfrEngineRfBurst filters the extra RF terminators before the uplink.
  ELSE IF fixed
       THEN LET fs == IF u.announced THEN <<FT(u.call, at)>> ELSE <<>> IN Result(Closed(u, at), fs)
       ELSE LET fs == IF u.announced THEN <<FT(e.c, at)>> ELSE <<FH(e.c, at), FT(e.c, at)>>
            IN Result(Closed([u EXCEPT !.call = e.c], at), fs)

SfrStep(u, e, at, fixed) ==
  CASE e.k = "P" -> PollStep(u, at, fixed)
    [] e.k = "H" -> SfrHeader(u, e, at, fixed)
    [] e.k = "V" -> SfrVoice(u, e, at, fixed)
    [] e.k = "T" -> SfrTerm(u, e, at, fixed)

FirmwareStep(u, e, at) ==
  IF e.k = "D" THEN
    IF e.i = 0 THEN Result(u, <<>>)
    ELSE IF e.i = 2 /\ Mutant # "looseData" /\ (~u.dataOpen \/ at - u.dataAt > 400)
         THEN Result([u EXCEPT !.dataOpen = FALSE], <<>>)
         ELSE Result([u EXCEPT !.dataOpen = TRUE, !.dataAt = at],
                     <<Frame("D", 0, e.i, at, 0, FALSE, FALSE)>>)
  ELSE IF Path = "split" THEN SplitStep(u, e, at)
  ELSE SfrStep(u, e, at, Firmware = "combined")

Mutate(fs, e, at) ==
  CASE Mutant = "noHeader" -> SelectSeq(fs, LAMBDA f : f.k # "H")
    [] Mutant = "noFill" -> SelectSeq(fs, LAMBDA f : ~f.fill)
    [] Mutant = "wrongLc" -> [j \in 1..Len(fs) |->
         IF fs[j].k \in {"V", "T"} THEN [fs[j] EXCEPT !.c = Other(fs[j].c)] ELSE fs[j]]
    [] Mutant = "doubleClose" /\ e.k = "T" -> fs \o <<FT(e.c, at)>>
    [] OTHER -> fs

W0 == [open |-> 0, phase |-> 0, voice |-> FALSE, framing |-> TRUE, order |-> TRUE,
       embedded |-> TRUE, closes |-> [c \in Calls |-> 0], announced |-> {}, timeout |-> TRUE,
       dataOpen |-> FALSE, dataAnchored |-> TRUE]
Observe(w, f) ==
  CASE f.k = "H" ->
       [w EXCEPT !.framing = @ /\ (w.open \in {0, f.c}),
                 !.open = f.c,
                 !.phase = IF w.open = 0 THEN 0 ELSE @,
                 !.voice = IF w.open = 0 THEN FALSE ELSE @,
                 !.announced = @ \cup {f.c}]
    [] f.k = "V" ->
       [w EXCEPT !.framing = @ /\ w.open = f.c /\ f.c # 0,
                 !.order = @ /\ f.i = w.phase,
                 !.embedded = @ /\ w.open = f.c,
                 !.phase = (f.i + 1) % 6,
                 !.voice = TRUE]
    [] f.k \in {"T", "L"} ->
       [w EXCEPT !.framing = @ /\ (w.open = 0 \/ (w.open = f.c /\ f.c # 0)),
                 !.order = @ /\ (f.k = "L" \/ ~w.voice \/ w.phase = 0),
                 !.closes[f.c] = @ + 1,
                 !.timeout = @ /\ (~f.timed \/
                    (f.since > ProtocolLimit /\ f.since <= ProtocolLimit + 60)),
                 !.open = 0,
                 !.voice = FALSE,
                 !.phase = 0]
    [] f.k = "D" ->
       [w EXCEPT !.dataAnchored = @ /\ (f.i = 1 \/ w.dataOpen),
                 !.dataOpen = TRUE]

VARIABLES scenario, pos, clock, uplink, pending, watch
vars == <<scenario, pos, clock, uplink, pending, watch>>
Init == /\ scenario \in Scenarios
        /\ pos = 1 /\ clock = 0 /\ uplink = U0 /\ pending = <<>> /\ watch = W0
Done == pos > Len(Program(scenario)) /\ Len(pending) = 0

TakeInput ==
  /\ Len(pending) = 0 /\ pos <= Len(Program(scenario))
  /\ LET e == Program(scenario)[pos]
         at == clock + e.dt
         r == FirmwareStep(uplink, e, at)
     IN /\ pos' = pos + 1 /\ clock' = at /\ uplink' = r.u
        /\ pending' = Mutate(r.frames, e, at)
  /\ UNCHANGED <<scenario, watch>>
Send ==
  /\ Len(pending) > 0
  /\ watch' = Observe(watch, Head(pending))
  /\ pending' = Tail(pending)
  /\ UNCHANGED <<scenario, pos, clock, uplink>>
Next == TakeInput \/ Send \/ (Done /\ UNCHANGED vars)
Spec == Init /\ [][Next]_vars

\* TS 102 361-1 5.1.2.2; MMDVM 2.8 and 3.7: header first, and close before another call starts.
StreamFraming == watch.framing
\* TS 102 361-1 5.1.2.1 and 5.1.2.3; Part 2 5.2.1.1/5.2.2.1; MMDVM 2.8: A-F, then EOT.
VoiceOrder == watch.order
\* TS 102 361-1 7.1.3.0; Part 2 5.2.1.1/5.2.2.1; MMDVM 2.8: embedded LC is the call's LC.
EmbeddedMatchesCall == watch.embedded
\* Part 2 5.2.1.1/5.2.2.1; MMDVM 2.8, 2.9 and 3.7: one terminator or DMR_LOST per announced call.
OneClosePerCall ==
  /\ \A c \in Calls : watch.closes[c] <= 1 /\ (c \notin watch.announced => watch.closes[c] = 0)
  /\ (Done => \A c \in watch.announced : watch.closes[c] = 1)
\* MMDVM 2.9, SFR 2, split-duplex 4.2/7: 300 ms SFR or 500 ms split, at the next 60 ms poll.
TimeoutWindow == watch.timeout
\* TS 102 361-1 8.2.2: data blocks follow a data header; C uses a CRC-bearing burst as its local noise guard.
DataHasAnchor == watch.dataAnchored
====
