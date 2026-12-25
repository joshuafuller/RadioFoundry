<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->
# Location, persistence and satellite input

Run `formal/prchecks/run.sh position` from the checkout. Main is 6296bfea3,
including #2225. Native comparisons use 28284f419, before #1505. All three
findings below reproduce at both revisions. See native.log for examples,
proven.log for CBMC checks and counterexamples.log for the three rejected properties.

* **Satellite scan can lose a usable fix.** Start with Auto, a saved location
  without elevation, no current board GPS and a fresh computer feed with date,
  UTC and elevation. position_fix and position_report use the computer. In
  position_fix_for_satellite the fixed location wins first. The service rejects it
  for missing elevation. Selecting Computer accepts the same feed. The Auto
  priority in docs/spec/position.md section 2 conflicts with the user guide and
  the general selector. The consequence at the scan gate is independent of
  the preferred wording.
* **Save GPS position can combine two locations.** Receive GGA at one location
  with 545 m elevation, disable and re-enable GPS, then receive only an RMC
  from another location the next day. Saving records the new latitude and
  longitude with 545 m. Without that prior GGA it records unknown. The old
  elevation stays in the fix when validity flags clear. An RMC carries no
  elevation. This trace assumes a save before a fresh GGA.
* **DMR report coordinates can be outside geographic bounds.** At exactly
  either pole or the 180 degree meridian, ambiguity 1 through 4 can move a
  coordinate past the limit. At level 4 the results include 90.5 and 180.5
  degrees. This covers position_report and position_blur outputs, before
  any on-air encoding. Ambiguity zero preserves the endpoints.

CBMC calls the main position service directly. It checks the source choice
for all preferences, validity flags, altitude availability, and unsigned
ages below half the clock range with representative distinct coordinates.
The comparison of position_now and position_report uses zero ambiguity.
The endpoint proof varies both signs and every valid ambiguity. Other
checks cover arbitrary settings fields and preserved adjacent flags, and a
poll between 2^30 and 2^31 milliseconds after a common timestamp followed by
any read time. With that poll the fix and UTC stay expired. Before #1505 the
native example revives a stale host at the half-range boundary.

The symbolic restart trace supplies decoded GGA/RMC data and varies old
elevation from -500 through 9000 m. The native replay uses checksummed NMEA
with the real parser, the UTC converter and the scan condition extracted
from satellite/service.c. Settings are in memory, GPS is present, sky view
is off and calls are serialized. No orbital propagation, radio or flash
operation is exercised. The runner requires all three specific counterexamples.
