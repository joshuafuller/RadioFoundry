// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build from the repository root (the nonzero exit is the demonstrated failure):
// mkdir -p build/formal && cc -std=c11 -O1 -ffunction-sections -fdata-sections -DDMR_RX_TRACE=0 -Icore -Ihal -I. \
//   -Wl,--gc-sections -o build/formal/call_all_ids formal/probes/call_all_ids.c && build/formal/call_all_ids

#include <stdio.h>
#include <string.h>

#include "dmr/call/dmr_call.c"

static bool accepted(uint8_t flco, uint32_t dst)
{
	dmr_lc_t lc = { .flco = flco, .src = 1234, .dst = dst };

	return rx_accept(&lc, 0);
}

int main(void)
{
	memset(&s, 0, sizeof s);
	s.cfg.own_id = 9997041;
	s.cfg.talk_target.id = 91;
	bool group_partitioned = accepted(DMR_FLCO_GROUP_VOICE, 0xFFFFF0u);
	bool group_unpartitioned = accepted(DMR_FLCO_GROUP_VOICE, 0xFFFFFFu);
	bool unit_partitioned = accepted(DMR_FLCO_UNIT_VOICE, 0xFFFFF0u);
	bool unit_unpartitioned = accepted(DMR_FLCO_UNIT_VOICE, 0xFFFFFFu);

	printf("group_fffff0=%u group_ffffff=%u unit_fffff0=%u unit_ffffff=%u\n",
	       group_partitioned, group_unpartitioned, unit_partitioned, unit_unpartitioned);
	return group_partitioned && group_unpartitioned && unit_partitioned && unit_unpartitioned ? 0 : 1;
}
