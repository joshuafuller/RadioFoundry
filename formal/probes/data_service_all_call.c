// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build: cc -std=c11 -O1 -ffunction-sections -fdata-sections -Icore -Ihal -Iinclude -I. -Wl,--gc-sections -o build/formal/data_service_all_call formal/probes/data_service_all_call.c
// Run: build/formal/data_service_all_call; exit 1 reproduces the rejected non-partitioned all-call.
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

#include "../harness/pdata_service_access.c"

int main(void)
{
	bool accepted = formalPdataForUs(0x010203, 9, 0x040506, 0xFFFFFF, true, false);

	printf("group=1 dst=ffffff accepted=%u expected=1\n", accepted);
	return accepted ? 0 : 1;
}
