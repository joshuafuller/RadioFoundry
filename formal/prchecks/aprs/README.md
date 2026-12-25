<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 The RadioFoundry Authors -->

# APRS acknowledgment recognition

Run `formal/prchecks/run.sh aprs` from the repository root.

The harness extracts `parse_message` and `message_in` from #2179 and its
parent. CBMC checks the parser for every 0–16 byte body with a fixed valid
address envelope. The independent grammar accepts ack/rej followed by 1–5
nonseparator bytes, then end of input, whitespace only or a reply-ack brace.
It checks classification, message numbers and text spans. The parent must
fail classification. Input bytes past the supplied length remain allocated
and arbitrary. Longer bodies and exact-size allocation are outside the proof.

Native replay delivers four numbered texts starting with ack or rej. The
receiver must store them, preserve the outgoing message and ask for replies.
Duplicates must trigger replies without storing a second copy. Real ack/rej
controls, wrong numbers, wrong recipients, whitespace and reply-ack forms
exercise outgoing state changes. The parent loses the four texts. Reply
construction and queuing use observation stubs. See `proof.log` and
`before-failure.log` for the positive proof and parent counterexample.
