// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// This translation unit includes the archived production implementation unchanged.
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "dmr/dmrData.c"

static void reset(bool cleared)
{
    memset(&cnf, 0, sizeof(cnf));
    memset(&dmrDataRxPacket, 0, sizeof(dmrDataRxPacket));
    dmrDataRxReset();
    dmrDataSetClearedBitsRepair(cleared);
}

static int build(dmrBurst_t *b, bool cleared, bool first, uint64_t mask)
{
    uint8_t data[20];
    for (unsigned i = 0; i < sizeof(data); ++i) data[i] = (uint8_t)(i + 1);
    int n = dmrDataBuildConfirmed(DMR_SAP_IP, 1, 2, data, sizeof(data),
        DMR_TYPE_RATE_1_2, 3, first, mask, 0, b, DMR_DATA_MAX_BURSTS);
    if (cleared) for (int i = 1; i < n; ++i) {
        b[i].payload[0] &= 0xfe;
        b[i].payload[1] = 0;
    }
    return n;
}

static void run(bool cleared, bool retry, bool duplicate, bool expectPacket)
{
    dmrBurst_t b[DMR_DATA_MAX_BURSTS], initial[DMR_DATA_MAX_BURSTS];
    reset(cleared);
    assert(build(initial, cleared, true, 0) == 4);
    if (retry) {
        assert(dmrDataRxBurst(&initial[0]) == DMR_DATA_RX_NONE);
        assert(dmrDataRxBurst(&initial[1]) == DMR_DATA_RX_NONE);
        assert(dmrDataRxConfirmedEnd() == DMR_DATA_RX_RETRY);
        assert(build(b, cleared, false, 6) == 3);
    } else memcpy(b, initial, sizeof(b));
    assert(dmrDataRxBurst(&b[0]) == DMR_DATA_RX_NONE);
    dmrDataRxResult_t result = DMR_DATA_RX_NONE;
    if (retry && duplicate) result = dmrDataRxBurst(&initial[1]);
    for (int i = 1; i < (retry ? 3 : 4); ++i) {
        result = dmrDataRxBurst(&b[i]);
        if (!retry && duplicate && i == 1) result = dmrDataRxBurst(&b[i]);
    }
    bool packet = result == DMR_DATA_RX_PACKET;
    if (packet) {
        assert(dmrDataRxPacket.length == 20);
        for (unsigned i = 0; i < 20; ++i) assert(dmrDataRxPacket.data[i] == i + 1);
    }
    printf("mode=%s phase=%s duplicate=%d received=%u good=%llu active=%d final=%d packet=%d\n",
        cleared ? "cleared" : "crc9", retry ? "retry" : "first", duplicate,
        rxBlocksReceived, (unsigned long long)cnf.good, dmrDataRxConfirmedActive(), result, packet);
    assert(packet == expectPacket);
    if (!packet) { assert(cnf.good == 3); assert(!dmrDataRxConfirmedActive()); }
}

int main(int argc, char **argv)
{
    bool dedup = argc > 1 && !strcmp(argv[1], "dedup");
    // Old CRC-clearing behavior cannot recover even the control; compare its native CRC-9 path.
    bool old = argc > 1 && !strcmp(argv[1], "old");
    for (int cleared = 0; cleared <= !old; ++cleared)
        for (int retry = 0; retry < 2; ++retry)
            for (int duplicate = 0; duplicate < 2; ++duplicate)
                run(cleared, retry, duplicate, !duplicate || dedup);
    return 0;
}
