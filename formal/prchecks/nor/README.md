<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# SPI NOR can report success after an unreadable status

PR #2252 improves the normal case. On the locked chip fixture, main reports success
on a program and erase that changed nothing. The PR correctly refuses both after
a clean probe. One transient failure reading the initial status during probe
leaves protect at zero. The PR then accepts both operations again. The chip
model ignores them and readback stays 55 FF. This is a remaining gap in the
driver's return value. An upper layer that verifies the data can detect it.

Run `formal/prchecks/run.sh nor` from the checkout. See native.log for direct
driver calls on main 6296bfea3 and #2252 at 18ae26113, each compiled with the
PR host chip model. For unlisted parts main does not request the status, so
those nominal fault positions show consumed=0. The fault is disarmed before I/O.

CBMC checks the complete PR driver with a simplified always-ready SPI device,
fixed read-only state, one-byte program at any address on a 1 MiB chip and a
sector erase. Both listed and unlisted IDs are covered. The fault is absent
or hits one of the two ID transfers or the first status command/data transfers
(four for listed, two for unlisted). ID failures stop the probe. The initial
status failures pass the probe and both operations report success. See
proven.log for the classification and counterexample.log for the rejected
write-result contract. There is no hardware test or evidence of end-to-end
settings loss in this suite.
