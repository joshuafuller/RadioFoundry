<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# Bounded menu reachability and escape

Run `bash formal/operator/escape/run.sh` from the repository root. No radio is used.
The script prints its temporary results directory and leaves all logs there.

The independent Lean control checks 6,576 combinations of depth, row count,
focus, typed filter length and unavailable status. It proves the model's Home,
unavailable selection and filter-before-pop rules. A deliberate mutation retains
menu depth on long Back; that run must fail. This is an abstract intent model,
not a refinement proof of C.

The host replay compiles production C archived from
`2eab66fd09136876a81320e99cf3f962f223ba16` using the shared operator fixture and
host makefile. Each BFS path runs in a fresh fork of a pristine initialized
DMR fixture. Paths consist only of logical user events through `ui_app_key`:
Down, OK, Context, Quick and digit 1. It never pushes a screen directly or
assigns a focus. Graphics run at 160x120 color and 128x64 monochrome.

Each replay checks stack and list focus bounds. Separate forked continuations
check long Back returns Home and short Back remains bounded. Ordinary lists
without a custom key handler, typed filter or banner must pop one level;
when the last event entered that list, Back must restore its parent's focus.
Custom editors, filtered lists and discard prompts are logged separately as
`BACK-CONSUMED` or `BACK-CONFIRM`. Every dimmed row encountered is selected and
its screen, row, label, result and toast are logged as `DIM`. Dim is advisory:
Tools > Position can open GPS status despite being dimmed without a fix.
The replay therefore does not equate the presentation flag with an inert row.

## Rules and inventory

Rules derive from the pinned `docs/user/05-keys-and-navigation.md`, sections
“The five rules”, “Moving around” and “Find”: Back pops one level, restores
selection, deletes filter text first; long Back goes Home; dim rows remain
focusable and explain availability. These document statements motivate the
model. Concrete C checks are deliberately qualified by the active UI context.
The pin's `core/ui/ui_app.c` also puts key lock, hotspot and incoming-call
handling ahead of global long Back. Those exceptional contexts are outside
this idle, unlocked replay. Dirty editor Back can open a discard confirmation.

Each layout log contains `STATE` records with screen name, argument, row,
count, depth and the shortest retained path. Path digits index
`0=Down, 1=OK, 2=Context, 3=Quick, 4=digit 1`. The trailing `REACHED` and
`OMITTED` lines enumerate every compiled screen by name, including screens
requiring absent receive data, hardware services or feature configurations.
The final `PASS` line reports explored states, replay count, dim rows,
maximum depth and branches cut by bounds. This generated inventory is the
coverage record; an omitted screen is never claimed tested.

The search is bounded to 4,096 replay paths of at most 96 events per layout.
Visited states merge on screen, argument, focus, row count, depth, filter,
channel and lock status. Different stack histories, settings or editor text can
therefore merge. This is systematic bounded exploration, not exhaustive state
coverage or a proof that every screen is within three presses of Home.
Only one filter digit is an exploration action; repeated typing is bounded by
state merging. Physical keymaps, timing, long OK, transmission, asynchronous
incoming calls/emergencies, persistent storage, every feature matrix, display
pixels and hardware usability are not established here. The host fixture
supplies synthetic codeplug and service state; the shared real-C replay is
mandatory in addition to the model control and mutation.
