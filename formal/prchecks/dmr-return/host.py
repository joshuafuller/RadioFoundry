# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Copyright (c) 2026 Joshua Fuller
"""Vary the existing receiver test's chip reports. All builds use the same host fixture."""

import sys
from pathlib import Path

src = Path("fixture.c").read_text()


def replace(old, new):
    global src
    assert src.count(old) == 1, old
    src = src.replace(old, new)


# For the reported case, vary only the returned byte after the radio has read the header.
replace(
    "static bool fake_transfer(",
    """static unsigned mask, group = 9, burst, first_group, last_group, last_source;
static bool transient, late_flag, damaged_call, alternate;

static bool fake_transfer(""",
)
readbyte = "rx[i] = rd[page][(uint8_t)(reg + i)];"
replace(
    readbyte,
    readbyte
    + """
            if (page == 2 && reg == 0 && len == 9 && i == 5 && (!transient || burst <= 6))
                rx[i] &= (uint8_t)~mask;
            if (page == 2 && reg == 0 && len == 9 && alternate && burst && ((burst - 1) / 6) % 2) {
                if (i == 7) rx[i] &= (uint8_t)~1u;
                if (i == 8) rx[i] &= (uint8_t)~0x80u;
            }""",
)
replace("static const uint8_t call_lc[9]", "static uint8_t call_lc[9]")
src = src.replace("cfg.talk_target.id = 9;", "cfg.talk_target.id = group;", 1)
src = src.replace("r52 = 0x20;", "r52 = 0x10;")
src = src.replace("cfg.cc = 2;", "cfg.cc = 1;", 1)
replace("rd[4][0x5F] = 0xF0;", "rd[4][0x5F] = 0xF2;")
poll = "dmr_call_poll(t_poll / 1000u);"
replace(
    poll,
    poll
    + """
                const dmr_call_view_t *view = dmr_call_view();
                if (view->state == DMR_CALL_STATE_RX && view->caller.dst) {
                    if (!first_group)
                        first_group = view->caller.dst;
                    last_group = view->caller.dst;
                    last_source = view->caller.src;
                    late_flag |= view->caller.late_entry;
                }""",
)
replace(
    "static unsigned build(const chip_t *c, unsigned start)",
    """
static unsigned pattern;
static uint8_t update[9];
static bool damage_header;

static const uint8_t *scheduled_lc(unsigned number)
{
    return pattern & (1u << ((number - 1u) / 6u)) ? update : call_lc;
}

static unsigned build(const chip_t *c, unsigned start)""",
)
replace(
    "memcpy(r->page2, call_lc, 9);", "memcpy(r->page2, scheduled_lc(r->burst_no), 9);"
)
replace("tap_put(r->v, call_lc);", "tap_put(r->v, scheduled_lc(r->burst_no));")
read = "memcpy(&rd[2][0], r->page2, 12);"
replace(
    read,
    read
    + """
            if (r->voice) burst = r->burst_no;
            if (damaged_call && r->r51 == 0x12) {
                rd[2][5] &= (uint8_t)~4u;
                rd[2][8] &= (uint8_t)~0x80u;
            }
            if (damage_header && (r->r51 == 0x12 || (r->voice && r->burst_no == 12)))
                rd[2][5] &= (uint8_t)~1u;""",
)
replace("int main(void)", "int upstream_suite(void)")
target = Path(sys.argv[1])
assert target.name in ("main", "candidate")
p = target / "tests/host/dmrRxChainTest.c"
p.write_text(
    src
    + "\n#define CHECK_REVISED "
    + str(int(target.name == "candidate"))
    + "\n"
    + Path("host.c").read_text()
)
