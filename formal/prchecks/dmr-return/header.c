// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Copyright (c) 2026 Joshua Fuller
#include <stdint.h>
#include <string.h>
#include <stdbool.h>
#include <stdio.h>
#include <assert.h>
#include "dmr/call/dmr_lc.h"
typedef struct { uint8_t lc[9],payload[12],len; } dmr_burst_t;
#include "header.inc"
#ifdef FORMAL
int main(void) {
    dmr_burst_t b;
    __CPROVER_havoc_object(&calculated);
    __CPROVER_havoc_object(&b);
    __CPROVER_assume(dmr_lc_is_voice(b.lc));
    uint8_t choose;
    __CPROVER_havoc_object(&choose);
    uint8_t mask=choose ? 0 : DMR_RS_MASK_VOICE_HEADER;
    dmr_lc_encode_full(b.lc,mask,b.payload);
    b.len=12;
    __CPROVER_assert(header_intact(&b),"intact voice header with either supported parity representation");
    uint8_t idx,err;
    __CPROVER_havoc_object(&idx);
    __CPROVER_havoc_object(&err);
    __CPROVER_assume(idx>=9 && idx<12 && err!=0);
    b.payload[idx]^=err;
    __CPROVER_assert(!header_intact(&b),"a change of one parity byte cannot authorize reuse");
    __CPROVER_havoc_object(&b);
    __CPROVER_assert(!header_intact(&b) || (b.len==12 && dmr_lc_is_voice(b.lc)),"only complete voice headers can qualify");
}
#else
int main(void) {
    const unsigned ids[]={100,101,103,107,200,201,202,205,210,216,232,255,460551};
    unsigned n=0, good=0;
    for(unsigned i=0; i<sizeof ids/sizeof ids[0]; i++)
    for(unsigned src=1001;src<=1002;src++)
    for(int unmasked=0;unmasked<=1;unmasked++){
        uint8_t lc[9]={0,0,0,ids[i]>>16,ids[i]>>8,ids[i],0,src>>8,src};
        dmr_burst_t b={.len=12};
        memcpy(b.lc,lc,9);
        dmr_lc_encode_full(lc,unmasked?0:DMR_RS_MASK_VOICE_HEADER,b.payload);
        assert(header_intact(&b)); good++;
        for(unsigned j=0;j<12;j++)
        for(unsigned d=1;d<256;d++){
            b.payload[j]^=d;
            memcpy(b.lc,b.payload,9);
            assert(!header_intact(&b));n++;
            b.payload[j]^=d;
        }
    }
    printf("%u valid voice headers accepted, %u one-byte substitutions excluded from reuse\n",good,n);
}
#endif
