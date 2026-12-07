// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build from the repository root:
// cc -std=c11 -O1 -ffunction-sections -fdata-sections -Icore -Ihal -Iinclude -I. -Wl,--gc-sections -o build/formal/unconfirmed_mixed_rate formal/probes/unconfirmed_mixed_rate.c core/dmr/dmrData.c && build/formal/unconfirmed_mixed_rate
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "dmr/dmrData.h"

int main(void)
{
	uint8_t source[32] = {0};
	uint8_t data[26];
	dmrBurst_t bursts[3] = {0};

	if (dmrDataBuildPacket(DMR_DPF_UNCONFIRMED, DMR_SAP_IP, false, 1, 2, source, sizeof(source),
			DMR_TYPE_RATE_3_4, 0, bursts, 3) != 3)
	{
		return 2;
	}
	for (int i = 0; i < 26; i++)
	{
		data[i] = (uint8_t)(i + 1);
	}
	bursts[1].dataType = DMR_TYPE_RATE_1_2;
	bursts[1].length = 12;
	memcpy(bursts[1].payload, data, 12);
	memcpy(bursts[2].payload, data + 12, 14);
	uint32_t crc = dmrDataCRC32(data, sizeof(data));
	bursts[2].payload[14] = (uint8_t)crc;
	bursts[2].payload[15] = (uint8_t)(crc >> 8);
	bursts[2].payload[16] = (uint8_t)(crc >> 16);
	bursts[2].payload[17] = (uint8_t)(crc >> 24);

	dmrDataRxReset();
	dmrDataRxResult_t header = dmrDataRxBurst(&bursts[0]);
	dmrDataRxResult_t first = dmrDataRxBurst(&bursts[1]);
	dmrDataRxResult_t last = dmrDataRxBurst(&bursts[2]);
	bool accepted = header == DMR_DATA_RX_NONE && first == DMR_DATA_RX_NONE &&
		last == DMR_DATA_RX_PACKET && dmrDataRxPacket.length == 26;

	printf("header=%u first=%u last=%u length=%u rates=%u,%u\n", header, first, last,
		dmrDataRxPacket.length, bursts[1].dataType, bursts[2].dataType);
	return accepted ? 1 : 0;
}
