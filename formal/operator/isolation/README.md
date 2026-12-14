<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Isolating loss of a newer private target

Run `bash formal/operator/isolation/run.sh` from the proofs checkout. This extends the
[deferred save](../README.md#deferred-save) comparison using the same source revision and fixtures.
The script logs eight combinations and checks that the queued write always commits once to B.
Only the normal path with clear and notification both enabled is an unmodified behavior observation.
Other combinations use test doubles to isolate two possible causes.

Queue a permanent TG 9 on B, then select a temporary private contact 9991234 on B or on A.
Complete the save with and without forwarding the target-clear request. Independently expose or hide
the change notification from the fake codeplug. The write itself happens in every case.

| Clear delivered | Reload notification | Next call on B | Next call on A |
|---|---|---|---|
| No | No or yes | Private 9991234 | Private 9991234 |
| Yes | No | Group 201 | Group 201 |
| Yes | Yes | Group 9 | Group 201 |

The temporary choice disappears before the next radio tick when the clear is delivered. Reload alone
preserved it in both schedules. This identifies a cause in the host fixture. Suppressing every clear would
also leave unrelated temporary state behind. A fix needs to distinguish the edit that the job completed
from a subsequent operator choice. This experiment uses synchronous requests and synthetic contacts.
