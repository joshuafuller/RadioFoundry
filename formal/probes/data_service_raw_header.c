// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build: cc -std=c11 -O1 -ffunction-sections -fdata-sections -Icore -Ihal -Iinclude -I. -Wl,--gc-sections -o build/formal/data_service_raw_header formal/probes/data_service_raw_header.c core/dmr/dmrData.c
// Run: build/formal/data_service_raw_header; exit 1 reproduces the U_HEAD used for raw short data.
#include <stdint.h>
#include <stdio.h>

#include "../harness/pdata_service_access.c"

int main(void)
{
	uint8_t data[] = {0xAA, 0xBB, 0xCC};
	dmrBurst_t bursts[DMR_DATA_MAX_BURSTS] = {0};
	int result = formalPdataServiceShort(false, 0x010203, 0x040506, data, sizeof(data), bursts);
	uint8_t dpf = bursts[0].payload[0] & 0x0F;

	printf("queued=%u bursts=%u dpf=%u expected=%u\n", result >> 8, result & 0xFF, dpf, DMR_DPF_RAW_SHORT);
	return ((result >> 8) == 1) && (dpf == DMR_DPF_RAW_SHORT) ? 0 : 1;
}
