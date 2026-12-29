// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Copyright (c) 2026 Joshua Fuller
// Two valid group LCs, identical except the service option. One continuous, already admitted call.
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#define DMR_LC_BYTES 9
#define DMR_SVC_EMERGENCY 0x80
#define RXC_NONE 0
typedef struct { uint8_t lc[9]; } dmr_burst_t;
typedef struct { bool emergency; } caller_t;
static struct {
    struct { caller_t caller; } view;
    bool emg_wait, dirty, rx_presumed, have_index;
    uint8_t call_lc[9], rx;
} s;
static struct { uint32_t rx_emergency_calls; } stats;
static bool dmr_lc_is_voice(const uint8_t *lc) { return lc[0]==0; }
#include "indication.inc"
static uint32_t simulate(uint16_t bits, bool updated, int8_t ts) {
    memset(&s,0,sizeof(s));
    stats.rx_emergency_calls=0;
    dmr_burst_t b={{0,0,0,0,0,100,0,3,233}};
    memcpy(s.call_lc,b.lc,9);
    s.rx=1;
    int8_t header=ts;
    bool open=true,two=false,moved=false,pending=false,stable=true,crc=true,mine=true,counted=false;
    for(unsigned i=0;i<16;i++) {
        bool option=(bits & (1u<<i))!=0;
        b.lc[2]=option ? DMR_SVC_EMERGENCY : 0;
        bool different_capture=option, different_active=(s.call_lc[2]!=b.lc[2]);
        #include "gate.inc"
        if(updated ? after : before) voice_only(&b,i);
    }
    return stats.rx_emergency_calls;
}
int main(void) {
    uint16_t stream;
    uint8_t slot;
    __CPROVER_havoc_object(&stream);
    __CPROVER_havoc_object(&slot);
    int8_t ts=(slot&1u)+1;
    uint32_t hits=simulate(stream,true,ts);
    bool adjacent=(stream & (stream>>1))!=0;
    __CPROVER_assert((hits!=0)==adjacent,"over 16 updates the proposed rule confirms iff a pair is adjacent");
    __CPROVER_assert(simulate(0x28,false,ts)==1,"main confirms separated 4 then 6");
    __CPROVER_assert(simulate(0x28,true,ts)==0,"the proposed rule discards the separated pair");
    __CPROVER_assert(simulate(0x18,true,ts)==1,"the proposed rule confirms adjacent 4 then 5");
}
