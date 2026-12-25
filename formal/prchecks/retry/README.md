<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Duplicate confirmed-data blocks

Run `formal/prchecks/run.sh retry` from the repository root.

Given serials 0, 0, 1, 2, the DMR receiver consumes all three block positions
before the last distinct block arrives. With 0 already held, receiving 0, 1, 2
on a two-block retry has the same effect. Both traces can require an extra retry.

Lean checks finite traces and a duplicate-suppression control. The native
replay checks delivered payloads and received-block masks before and after
#1692 and on the pinned main revision. It uses native CRC-9 on all three and
the cleared CRC-9 case where supported. The runner changes only a temporary
copy for the suppression control. The duplicate is injected and its incidence
on air is unknown.
