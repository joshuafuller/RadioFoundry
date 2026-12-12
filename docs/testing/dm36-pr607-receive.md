<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# DM-36 receive levels for P25 and DMR

[RadioFoundry PR #607](https://github.com/RadioFoundry/RadioFoundry/pull/607) · [Tested firmware 0d7da615](https://github.com/joshuafuller/RadioFoundry/commit/0d7da61572725b8e6a0d6ba2765c353a2bb0a984) · December 12, 2026

**Keep the shared setting at `0xB2F8 / 0x26` for bring-up.** Lowering the AF level improved P25 on this DM-36. The DMR results depended on the waveform and frequency offset. AF 6 merits a separate P25 trial.

## Results

Values are **bad + missing voice frames out of 540** across five frequency offsets. Each column uses the same 108-frame call at each offset. The DMR matrix uses a continuous carrier.

| AF / gain | P25 strong | P25 weak | DMR strong | DMR weak |
| --- | ---: | ---: | ---: | ---: |
| B2F8 / 26 | 17 + 0 | 40 + 108 | 0 + 0 | 1 + 3 |
| B2F6 / 26 | 7 + 0 | 19 + 108 | 0 + 0 | 0 + 111 |
| B2F6 / 38 | 5 + 0 | 28 + 45 | 0 + 0 | 2 + 0 |
| B2F8 / 4C | 11 + 9 | 40 + 81 | 0 + 540 | 0 + 540 |

## What changed when we varied the levels

- **P25.** At modem gain `0x26`, the strong runs showed 7, 11, 17, 33, 69 and 90 bad frames as the AF level rose from 6 through 11. All 540 frames reached the decoder at each setting. This trend suggests that the demodulated signal may be too large at the modem input. Confirming clipping would require sample measurements.
- **Continuous DMR.** With AF 8 fixed, switching gain from `0x26` to `0x4C` and back on three strong center-frequency calls gave 270, 0 and 270 received frames. A DM-32UV listening alongside received all 270 frames each time. At `B2F6 / 38`, a longer call at +1 kHz lost three of 270 frames.
- **Burst DMR.** On one strong simulated direct call at −1 kHz, `B2F6 / 38` joined late, received 36 frames and flagged four as bad. The current setting received 108 with 17 bad. On the next repeat, `B2F6 / 38` received 108 with 14 bad. The late start did not repeat. The source generated mobile sync with 30 ms bursts and gaps. Neither handset transmitted.
- **Weak signals.** In the fixed low run, `B2F6 / 26` missed a whole DMR call at −2 kHz. At the outer offsets, additional weaker calls varied across all three settings. The matrix contains one call per cell, so single misses do not establish a failure rate.

## P25 call openings

All nine strong 270-frame P25 calls at center and ±1 kHz showed late entry. Every voice frame reached the decoder. The current pair flagged eight bad frames out of 810, compared with three at `B2F6 / 26` and two at `B2F6 / 38`.

Four 540-frame center-frequency calls with 96 idle symbols (20 ms) before the header opened on time. The current pair flagged 11 bad frames before the AF 6 calls and nine after. Both AF 6 pairs had zero bad frames in one call each. Duration and lead-in changed together. A late flag can indicate that reception began after the header even when all voice frames arrived.

The local openSPOT3 P25 echo returned partial voice on the first attempt. Neither receiver decoded voice on the second. Both DMR hotspots connected to the private server, but no Pi-Star return was confirmed. The hotspot checks do not establish a fix for the reported dropouts.

## Measurement conditions

- The DM-36 had RF section B and codec 020. The reference DM-32UV had RF section A and firmware `9ffe1586`. Each used its own antenna.
- A HackRF One generated known P25 C4FM and DMR speech at 446.075 MHz. Offsets were relative to the nominal center. These were over-the-air measurements on one DM-36.
- AF means FD6818 register `0x48`. Gain means bits 23–16 of modem `RF_MODE`. Both words were read back before and after each matrix call. AFC stayed off at `0x6691`. Settings in tables are hexadecimal.
- The DM-36 indicated −67 to −55 dBm on the strong pass, with a median of −58 dBm. A control shifted about 10 dB during the first weak pass. All 180 weak calls were repeated at a fixed lower source level, indicating −79 to −78 dBm. The tables use this repeat. The readings do not measure absolute sensitivity.
- Bad frames come from changes in `p25.voice_bad` and `voice.rx_bad`. Missing frames equal expected frames minus the change in `p25.voice` or `voice.rx_in`. A completely missed call counts as 108 missing frames. Concealment can overlap the losses and is excluded from the sum.

## Per-call counts

Each cell shows **bad + missing frames out of 108**. The extra control calls and longer confirmation calls are separate.

### P25 · strong

| AF / gain | −2 kHz | −1 kHz | Center | +1 kHz | +2 kHz |
| --- | ---: | ---: | ---: | ---: | ---: |
| B2F6 / 26 | 2 + 0 | 1 + 0 | 1 + 0 | 2 + 0 | 1 + 0 |
| B2F6 / 38 | 1 + 0 | 1 + 0 | 1 + 0 | 1 + 0 | 1 + 0 |
| B2F6 / 4C | 3 + 0 | 1 + 0 | 1 + 0 | 1 + 0 | 1 + 0 |
| B2F7 / 26 | 4 + 0 | 2 + 0 | 1 + 0 | 2 + 0 | 2 + 0 |
| B2F7 / 38 | 4 + 0 | 1 + 0 | 2 + 0 | 2 + 0 | 1 + 0 |
| B2F7 / 4C | 4 + 0 | 1 + 0 | 1 + 0 | 1 + 0 | 1 + 0 |
| B2F8 / 26 | 7 + 0 | 4 + 0 | 2 + 0 | 2 + 0 | 2 + 0 |
| B2F8 / 38 | 7 + 0 | 4 + 0 | 3 + 0 | 3 + 0 | 3 + 0 |
| B2F8 / 4C | 3 + 9 | 3 + 0 | 2 + 0 | 2 + 0 | 1 + 0 |
| B2F9 / 26 | 14 + 0 | 8 + 0 | 5 + 0 | 2 + 0 | 4 + 0 |
| B2F9 / 38 | 11 + 0 | 8 + 0 | 5 + 0 | 3 + 0 | 8 + 0 |
| B2F9 / 4C | 9 + 0 | 5 + 0 | 2 + 0 | 1 + 0 | 1 + 0 |
| B2FA / 26 | 21 + 0 | 18 + 0 | 13 + 0 | 9 + 0 | 8 + 0 |
| B2FA / 38 | 19 + 0 | 17 + 0 | 13 + 0 | 10 + 0 | 7 + 0 |
| B2FA / 4C | 16 + 0 | 14 + 0 | 6 + 0 | 5 + 0 | 6 + 0 |
| B2FB / 26 | 22 + 0 | 22 + 0 | 17 + 0 | 16 + 0 | 13 + 0 |
| B2FB / 38 | 46 + 0 | 39 + 0 | 18 + 0 | 17 + 0 | 16 + 0 |
| B2FB / 4C | 16 + 0 | 17 + 0 | 12 + 0 | 13 + 0 | 10 + 0 |

### P25 · weak repeat

| AF / gain | −2 kHz | −1 kHz | Center | +1 kHz | +2 kHz |
| --- | ---: | ---: | ---: | ---: | ---: |
| B2F6 / 26 | 0 + 108 | 1 + 0 | 1 + 0 | 4 + 0 | 13 + 0 |
| B2F6 / 38 | 11 + 45 | 3 + 0 | 2 + 0 | 4 + 0 | 8 + 0 |
| B2F6 / 4C | 5 + 45 | 3 + 9 | 3 + 9 | 4 + 0 | 6 + 0 |
| B2F7 / 26 | 0 + 99 | 2 + 0 | 3 + 0 | 3 + 9 | 14 + 0 |
| B2F7 / 38 | 13 + 72 | 4 + 54 | 3 + 0 | 3 + 0 | 12 + 0 |
| B2F7 / 4C | 9 + 72 | 2 + 18 | 3 + 9 | 2 + 0 | 8 + 0 |
| B2F8 / 26 | 10 + 72 | 3 + 36 | 6 + 0 | 6 + 0 | 15 + 0 |
| B2F8 / 38 | 29 + 54 | 7 + 0 | 5 + 0 | 9 + 0 | 12 + 0 |
| B2F8 / 4C | 16 + 63 | 5 + 9 | 4 + 0 | 9 + 0 | 6 + 9 |
| B2F9 / 26 | 13 + 90 | 24 + 9 | 7 + 0 | 10 + 0 | 14 + 0 |
| B2F9 / 38 | 8 + 90 | 13 + 0 | 9 + 0 | 9 + 0 | 12 + 0 |
| B2F9 / 4C | 9 + 63 | 4 + 9 | 2 + 18 | 11 + 0 | 10 + 0 |
| B2FA / 26 | 0 + 108 | 8 + 27 | 12 + 9 | 12 + 0 | 20 + 0 |
| B2FA / 38 | 0 + 108 | 10 + 54 | 7 + 0 | 14 + 0 | 23 + 0 |
| B2FA / 4C | 0 + 108 | 12 + 0 | 9 + 27 | 13 + 0 | 32 + 0 |
| B2FB / 26 | 0 + 108 | 27 + 18 | 19 + 0 | 23 + 0 | 22 + 0 |
| B2FB / 38 | 8 + 90 | 18 + 72 | 14 + 0 | 23 + 0 | 26 + 0 |
| B2FB / 4C | 0 + 108 | 11 + 27 | 45 + 0 | 13 + 0 | 14 + 0 |

### DMR · strong

| AF / gain | −2 kHz | −1 kHz | Center | +1 kHz | +2 kHz |
| --- | ---: | ---: | ---: | ---: | ---: |
| B2F6 / 26 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 |
| B2F6 / 38 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 |
| B2F6 / 4C | 8 + 3 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2F7 / 26 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 |
| B2F7 / 38 | 0 + 3 | 1 + 3 | 1 + 0 | 0 + 0 | 0 + 3 |
| B2F7 / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2F8 / 26 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 |
| B2F8 / 38 | 0 + 6 | 0 + 6 | 0 + 0 | 0 + 0 | 0 + 108 |
| B2F8 / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2F9 / 26 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 |
| B2F9 / 38 | 1 + 6 | 0 + 6 | 0 + 99 | 0 + 108 | 0 + 108 |
| B2F9 / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2FA / 26 | 0 + 3 | 0 + 0 | 1 + 0 | 2 + 0 | 0 + 0 |
| B2FA / 38 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2FA / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2FB / 26 | 0 + 3 | 1 + 60 | 1 + 3 | 0 + 0 | 1 + 21 |
| B2FB / 38 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2FB / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |

### DMR · weak repeat

| AF / gain | −2 kHz | −1 kHz | Center | +1 kHz | +2 kHz |
| --- | ---: | ---: | ---: | ---: | ---: |
| B2F6 / 26 | 0 + 108 | 0 + 3 | 0 + 0 | 0 + 0 | 0 + 0 |
| B2F6 / 38 | 1 + 0 | 0 + 0 | 0 + 0 | 0 + 0 | 1 + 0 |
| B2F6 / 4C | 2 + 51 | 0 + 108 | 0 + 60 | 0 + 108 | 0 + 108 |
| B2F7 / 26 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 0 | 1 + 0 |
| B2F7 / 38 | 0 + 0 | 0 + 18 | 0 + 12 | 1 + 21 | 0 + 108 |
| B2F7 / 4C | 11 + 6 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2F8 / 26 | 1 + 0 | 0 + 0 | 0 + 0 | 0 + 0 | 0 + 3 |
| B2F8 / 38 | 3 + 6 | 1 + 51 | 0 + 18 | 3 + 69 | 1 + 0 |
| B2F8 / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2F9 / 26 | 2 + 0 | 0 + 0 | 0 + 0 | 0 + 9 | 0 + 15 |
| B2F9 / 38 | 4 + 3 | 2 + 42 | 1 + 36 | 0 + 69 | 1 + 48 |
| B2F9 / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2FA / 26 | 1 + 0 | 1 + 0 | 0 + 0 | 1 + 51 | 1 + 9 |
| B2FA / 38 | 8 + 24 | 0 + 108 | 2 + 57 | 0 + 105 | 0 + 108 |
| B2FA / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2FB / 26 | 0 + 0 | 0 + 3 | 1 + 0 | 1 + 54 | 0 + 51 |
| B2FB / 38 | 2 + 24 | 0 + 102 | 0 + 108 | 0 + 108 | 0 + 108 |
| B2FB / 4C | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 | 0 + 108 |
