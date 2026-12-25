<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# A failed read can finish an incomplete sector rewrite

The same failure reproduces before #2189, on main and on #2252. It predates both changes.
The sector rewrite path is used by codeplug writes and TFTP import. This result covers the
OJNL sector journal on SPI NOR. The OJN2 patch path and NAND replacement have separate logic.

1. Interrupt a rewrite of sector 0x40000 during target erase. The header is committed
   and the staged copy is byte-for-byte intact.
2. On the next boot, fail one SPI data transfer while reading that copy. In
   core/storage/storage.c, replay reaches the done-byte write when flash_crc returns false.
   Storage reports ready, although the target is partly erased.
3. Boot cleanly. The done byte prevents a retry. The good copy is still present.

In the native host chip model, all 37 single power cuts left old or new data after recovery.
All 17 target erase/program cut points crossed with all 16 staged read chunks left mixed
data through the second boot when that one extra transfer failed. These are constructed
cases, with no estimate of how often the two faults coincide on hardware.

Run `formal/prchecks/run.sh storage` from the checkout. The runner compiles the pinned
SPI driver, storage and settings with the same PR host chip model at each revision.
It compares the extracted replay function, layout and byte helpers across all three.
CBMC proves the failure classification in proof.c and rejects the desired recovery
property. The model starts with an intact committed header, valid staged data and torn
target. It abstracts CRC and sector I/O, allowing no fault or a single header read,
staged read, target read, copy or marker failure followed by a fault-free boot.
The native runs exercise real CRC and page operations. See native.log, classification.log
and counterexample.log. The command requires this specific counterexample to succeed.
