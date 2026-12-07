// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build from the repository root:
// cc -std=c11 -O1 -ffunction-sections -fdata-sections -Icore -Ihal -Iinclude -I. -Wl,--gc-sections \
//   -o build/formal/response_rate34 formal/probes/response_rate34.c core/dmr/dmrData.c \
//   core/dmr/call/dmr_lc.c && build/formal/response_rate34

#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "dmr/dmrData.h"
#include "dmr/call/dmr_lc.h"

int main(void)
{
	dmrBurst_t pdu[2] = {0};
	uint8_t flags[14];
	memset(flags, 0xff, sizeof flags);

	dmrDataBuildResponse(DMR_SAP_IP, 0x010203, 0x040506, DMR_RESPONSE_SACK(0), NULL, pdu);
	pdu[0].payload[8] = 1;
	uint16_t hcrc = dmr_crc_ccitt(pdu[0].payload, 10) ^ 0xcccc;
	pdu[0].payload[10] = (uint8_t)(hcrc >> 8);
	pdu[0].payload[11] = (uint8_t)hcrc;

	pdu[1].dataType = DMR_TYPE_RATE_3_4;
	pdu[1].length = 18;
	memcpy(pdu[1].payload, flags, sizeof flags);
	uint32_t crc = dmrDataCRC32(flags, sizeof flags);
	pdu[1].payload[14] = (uint8_t)crc;
	pdu[1].payload[15] = (uint8_t)(crc >> 8);
	pdu[1].payload[16] = (uint8_t)(crc >> 16);
	pdu[1].payload[17] = (uint8_t)(crc >> 24);

	dmrDataRxReset();
	dmrDataRxResult_t header = dmrDataRxBurst(&pdu[0]);
	dmrDataRxResult_t block = dmrDataRxBurst(&pdu[1]);
	printf("header=%u block=%u length=%u dataType=%u\n", header, block,
	       dmrDataRxPacket.length, dmrDataRxPacket.dataType);
	return block == DMR_DATA_RX_ERROR ? 0 : 1;
}
