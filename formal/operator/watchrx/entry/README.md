<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Which channel received the encrypted group call?

[Issue #1866](https://github.com/RadioFoundry/RadioFoundry/issues/1866) compares
two handsets. These checks vary one simulated receiver. The first set checks
which memory was tuned. The second checks late entry. The third follows the
screen and the next simulated PTT even when the decoder got no frames.

## Run

Use the [operator prerequisites](../../README.md#reproduce). From the root of this proofs checkout run

```sh
git fetch --no-tags https://github.com/RadioFoundry/RadioFoundry.git \
  8f7eabcccb6a5781485450b6b233072cdc2c7e7b \
  59fa5a156ec6c90590c719e1ed4d9cff326d6f4b
formal/operator/watchrx/entry/run.sh
```

Each SHA gets 600 phase cases, 13 timing cases, ten receive and reply cases,
three reset controls and a summary. A successful run reproduces observations,
including discrepancies marked WITNESS. When a fix changes an observation,
inspect the trace before updating the comparison.

The fixture combines [the original channel setup](../README.md), the register
model approach of tests/host/hrc7000RxChainTest.c and the real HR_C7000 C
driver. The radio host supplies the slot clock and receiver tuning. Register
events supply the driver's deframed inputs. Neither chip acquisition nor RF
quality is simulated. Voice parameters encode their position in a two-superframe
call. The decoder callback checks every recovered frame in sequence. There is
no speech, hardware or over-the-air transmission. The 240 by 320 host display
uses the stock operator fixture's key map. Captures contain text drawing calls.

## Read a log

The seven filename fields are mode, pair, call pattern, start offset in ms,
reply window in seconds, injected delay in ms and next PTT action.
The numbers in the tables are arguments for the entry executable.
For one row, use `bash formal/operator/watchrx/entry/compile.sh /absolute/path/to/tree`
with a private, disposable archive of the requested SHA and run
`tree/tests/host/out/proof/entry 0 0 6 0 10 0 1`.
The compile script writes the generated operator.c in that temporary tree.

### Tuned side

B is selected, TX contact 201, monitored group 9, monitor off. The incoming
PI names key ID 7. Single Watch (0) stays on B. Dual Watch (1) starts its
cycle on B, then A. Timing is swept every 5 ms through one 300 ms cycle.
The [selected channel key](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/core/radio/radio_aes.c#L33-L69)
is loaded on tune. Both example IDs exist in one synthetic system.
See [#1086](https://github.com/RadioFoundry/RadioFoundry/issues/1086) for a proposal to change that policy.

| Pair | B | A | Example files to compare |
|---|---|---|---|
| 0 | ID 7 | Other frequency | 1-0-0-175-10-0-0 and 1-0-0-180-10-0-0 |
| 1 | ID 7 | Same frequency, ID 7 | 0-1-0-180-10-0-0 and 1-1-0-180-10-0-0 |
| 2 | ID 7 | Same frequency, ID 8 | 1-2-0-0-10-0-0 and 1-2-0-180-10-0-0 |
| 3 | ID 8 | Same frequency, ID 7 | 0-3-0-180-10-0-0 and 1-3-0-180-10-0-0 |
| 4 | ID 7 | Same frequency, ID 7, group excluded on A | 1-4-0-180-10-0-0 |

The split-frequency case gates input by the actual host tuning. With no
opening LC delivered, the first voice report is modeled at F with embedded
LC. These are deterministic schedules. Their counts are not field rates.

### Pending privacy header

In Single Watch the receiver stays on B. Omit the three voice LC headers.
Deliver the PI at time zero. The [call stack waits for a pair](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/core/dmr/call/dmr_call.c#L999-L1056)
and [tests the age of the pending PI](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/core/dmr/call/dmr_call.c#L721-L731)
at confirmation. The [390 ms cutoff](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/core/dmr/call/dmr_call.h#L43)
is an implementation choice. Pattern 2 starts at E with LC at 300 ms.
Delay the following F event by 0 to 60 ms in 5 ms steps. Compare
0-0-2-0-10-25-0 and 0-0-2-0-10-30-0. Pattern 3 starts at F with LC, then
A at 420 ms without an injected delay. Pattern 4 sends earlier voice as
well, with LC first at F. Patterns 7 and 8 start at next A and initial A.
These schedules do not establish which interrupts a given chip will emit.

### Display and replies

For 0-0-6-0-10-0-1 the PI names ID 8. The loaded channel key is ID 7.
Compare pattern 0 (matching), 1 (PI omitted), 5 (channel key absent) and
9 (group excluded). Compare actions 1 (immediate), 2 (cancel), 3 (expiry)
and a zero window. Action 0 skips PTT. In pattern 5 the transmission is
refused. A zero header there means no emitted header.

The [user guide](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/docs/user/09-dmr.md#L295-L298)
promises an encrypted-call warning without the key. The
[reply rule](https://github.com/RadioFoundry/RadioFoundry/blob/8f7eabcccb6a5781485450b6b233072cdc2c7e7b/docs/spec/dmr-voice.md#L60-L65)
says the radio played the call. The model interprets that as delivery of at
least one voice frame. It tests this interpretation separately from actual
firmware behavior. In C, passing the address filter sets RXC_PLAY before
the crypt hook can reject every voice burst.

Lean derives the tuned-channel and timing predictions and a proposed reply
rule. TLC checks a bounded trace from header through voice, end and expiry,
then detects three mutations involving key choice, warning and reply.
The C runs check observations independently. Neither model proves a property
of the compiled firmware or establishes the cause on the reporter's devices.
