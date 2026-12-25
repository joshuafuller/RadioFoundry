// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "xband.h"
#include <assert.h>
#include <stdint.h>
#ifndef __CPROVER__
#include <stdio.h>
#endif

static xband_cfg_t config(void)
{
    return (xband_cfg_t){.attack_ms=150, .hang_ms=300, .attack_weak_ms=1000,
        .hang_weak_ms=1200, .settle_ms=300, .guard_ms=1500, .clear_ms=2000, .tot_ms=1000};
}

#ifdef __CPROVER__
extern uint32_t nondet_u32(void);
extern unsigned nondet_uint(void);
extern _Bool nondet_bool(void);

void proof_timeout(void)
{
    xband_t x;
    xband_cfg_t cfg=config();
    uint32_t base=nondet_u32();
    cfg.tot_ms=nondet_u32();
    __CPROVER_assume(cfg.tot_ms>0 && cfg.tot_ms<=180000);
    bool h[2]={true,false}, s[2]={true,false};
    assert(xband_start(&x,&cfg,base));
    assert(xband_step(&x,h,s,base+300u)==XBAND_NONE);
    assert(xband_step(&x,h,s,base+450u)==XBAND_KEY);
    uint32_t key=x.key_ms;
    __CPROVER_assert(xband_step(&x,h,s,key+cfg.tot_ms)==XBAND_UNKEY,
        "timeout unkeys at its exact deadline, including clock wrap and settling");
    assert(!xband_keyed(&x));
    assert(x.last_end==XBAND_END_TIMEOUT && x.ch[0].locked && x.ch[1].guarded);
}

void proof_events(void)
{
    xband_t x;
    xband_cfg_t cfg=config();
    uint32_t now=nondet_u32();
    cfg.tot_ms=nondet_u32();
    __CPROVER_assume(cfg.tot_ms>0 && cfg.tot_ms<=180000);
    assert(xband_start(&x,&cfg,now));
    for(unsigned i=0;i<8;i++) {
        uint32_t dt=nondet_u32();
        __CPROVER_assume(dt<=2000);
        now+=dt;
        bool h[2]={nondet_bool(),nondet_bool()};
        bool s[2]={nondet_bool(),nondet_bool()};
        unsigned event=nondet_uint();
        __CPROVER_assume(event<4);
        xband_t before=x;
        if(event==0) {
            xband_act_t a=xband_step(&x,h,s,now);
            if(before.state==XBAND_OFF) assert(a==XBAND_NONE && x.state==XBAND_OFF);
            if(xband_keyed(&before)) {
                assert(a!=XBAND_KEY);
                assert(x.src==before.src);
                if(now-before.key_ms>=cfg.tot_ms) {
                    assert(a==XBAND_UNKEY && x.last_end==XBAND_END_TIMEOUT);
                    assert(x.ch[before.src].locked);
                }
            }
            if(a==XBAND_KEY) {
                assert(before.state==XBAND_IDLE && xband_keyed(&x) && x.src<2);
                assert(h[x.src] && !before.ch[x.src].locked);
                assert(!before.ch[x.src].guarded || now-before.ch[x.src].guard_from>=cfg.guard_ms);
                assert(!before.settling || now-before.settle_from>=cfg.settle_ms);
            }
            if(a==XBAND_UNKEY) assert(xband_keyed(&before) && !xband_keyed(&x));
        } else if(event==1) {
            xband_act_t a=xband_stop(&x);
            assert(x.state==XBAND_OFF && (a==XBAND_UNKEY)==xband_keyed(&before));
        } else if(event==2) {
            xband_refused(&x,now);
            if(xband_keyed(&before)) {
                assert(x.state==XBAND_IDLE && x.last_end==XBAND_END_REFUSED);
                assert(x.ch[before.src].locked);
            } else assert(x.state==before.state);
        } else {
            uint8_t dst=(uint8_t)nondet_uint();
            xband_sent(&x,dst,now);
            assert(x.state==before.state);
            if(before.state==XBAND_IDLE) assert(x.ch[dst&1u].guarded && x.settling);
        }
        assert(x.src<2 && x.state<=XBAND_HANG);
    }
}
#else
static xband_act_t poll(xband_t *x, uint32_t t, bool a, bool b, bool strong)
{
    bool h[2]={a,b}, s[2]={strong,strong};
    return xband_step(x,h,s,t);
}
static void key(xband_t *x, uint32_t base, unsigned src, uint32_t tot)
{
    xband_cfg_t cfg=config(); cfg.tot_ms=tot;
    assert(xband_start(x,&cfg,base));
    assert(poll(x,base+300u,src==0,src==1,true)==XBAND_NONE);
    assert(poll(x,base+449u,src==0,src==1,true)==XBAND_NONE);
    assert(poll(x,base+450u,src==0,src==1,true)==XBAND_KEY);
    assert(x->src==src);
}
static void replay(uint32_t b)
{
    xband_t x;
    key(&x,b,0,1000);
    assert(poll(&x,b+750u,true,true,true)==XBAND_NONE && x.src==0);
    assert(poll(&x,b+1449u,true,true,true)==XBAND_NONE);
    assert(poll(&x,b+1450u,true,true,true)==XBAND_UNKEY);
    assert(x.last_end==XBAND_END_TIMEOUT && x.ch[0].locked && x.ch[1].guarded);
    assert(poll(&x,b+1750u,true,true,true)==XBAND_NONE);
    assert(poll(&x,b+2949u,true,true,true)==XBAND_NONE);
    assert(poll(&x,b+2950u,true,true,true)==XBAND_NONE);
    assert(poll(&x,b+3100u,true,true,true)==XBAND_KEY && x.src==1);
    assert(xband_stop(&x)==XBAND_UNKEY);
    assert(poll(&x,b+6000u,true,true,true)==XBAND_NONE && x.state==XBAND_OFF);

    key(&x,b,1,10000);
    assert(poll(&x,b+750u,false,true,true)==XBAND_NONE);
    assert(poll(&x,b+800u,true,false,true)==XBAND_NONE && x.state==XBAND_HANG);
    assert(poll(&x,b+1099u,true,false,true)==XBAND_NONE);
    assert(poll(&x,b+1100u,true,false,true)==XBAND_UNKEY);
    assert(x.last_end==XBAND_END_SOURCE);
    key(&x,b,0,10000);
    xband_refused(&x,b+450u);
    assert(x.ch[0].locked && x.last_end==XBAND_END_REFUSED);
    assert(poll(&x,b+750u,false,false,true)==XBAND_NONE);
    assert(poll(&x,b+2749u,false,false,true)==XBAND_NONE && x.ch[0].locked);
    assert(poll(&x,b+2750u,false,false,true)==XBAND_NONE && !x.ch[0].locked);
    assert(poll(&x,b+2751u,true,false,true)==XBAND_NONE);
    assert(poll(&x,b+2901u,true,false,true)==XBAND_KEY);

    key(&x,b,0,10000);
    assert(poll(&x,b+750u,true,false,false)==XBAND_NONE);
    assert(poll(&x,b+850u,false,true,false)==XBAND_NONE);
    assert(poll(&x,b+2049u,false,true,false)==XBAND_NONE);
    assert(poll(&x,b+2050u,false,true,false)==XBAND_UNKEY);
    xband_cfg_t cfg=config();cfg.tot_ms=0;
    assert(!xband_start(&x,&cfg,b) && x.state==XBAND_OFF);
}
int main(void)
{
    replay(0); replay(UINT32_MAX-900u);
    puts("engine replay: timeout, release, weak hang, opposite signal, refusal, lock clear, cancellation, wrap PASS");
    return 0;
}
#endif
