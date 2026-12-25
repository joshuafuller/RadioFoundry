// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include "input/plugptt/plug_ptt.c"
#define shared_ptt_pressed previous_pressed
#define shared_ptt_stuck previous_stuck
#include "before.c"
#undef shared_ptt_pressed
#undef shared_ptt_stuck
#include "after.c"

// Compare every common field explicitly, independent of layout and padding.
static bool same(const shared_ptt_t *a,const shared_ptt_t *b) {
#define EQ(x) (a->x==b->x)
    return EQ(arm.start_ms) && EQ(arm.high_ms) && EQ(arm.started) && EQ(arm.settled)
        && EQ(arm.high) && EQ(arm.armed) && EQ(ignored) && EQ(low_ms) && EQ(high_rx_ms)
        && EQ(high_tx_ms) && EQ(stuck_ms) && EQ(flagged) && EQ(state) && EQ(noise_releases)
        && EQ(high_rx_seen) && EQ(high_tx_seen) && EQ(after_send) && EQ(stuck_timing);
#undef EQ
}
static bool step(shared_ptt_t *before,shared_ptt_t *after,bool low,shared_ptt_line_t line,uint32_t now) {
    shared_ptt_t pre=*after;
    bool held=pre.state==SHARED_PTT_PRESSED;
    bool recent=line.rx_seen && (uint32_t)(now-line.rx_ms)<50u;
    bool old=previous_pressed(before,low,&line,now);
    bool hit=shared_ptt_pressed(after,low,&line,now);
    assert(old==hit && same(before,after));
    assert(previous_stuck(before,now)==shared_ptt_stuck(after,now));
    assert(!hit || (low && !recent && (!line.keyed || held)));
    if(!low) assert(after->state==SHARED_PTT_UP && !after->stuck_timing);
    if(low && pre.state==SHARED_PTT_NOISE) assert(!hit && after->state==SHARED_PTT_NOISE);
    bool release=held && low && line.keyed && recent;
    if(release) assert(!hit && after->state==SHARED_PTT_NOISE);
#if CONFIG_DIAG
    unsigned want=pre.data_releases;
    if (release && want<255) ++want;
    assert(after->data_releases==want);
#endif
    return hit;
}
#ifdef SYMBOLIC
extern shared_ptt_t nondet_state(void);
extern shared_ptt_line_t nondet_line(void);
extern uint32_t nondet_u(void);
#define BIT() ((nondet_u() & 1u)!=0)
int main(void) {
    shared_ptt_t z={0}, w={0};
    assert(same(&z,&w) && w.state==SHARED_PTT_UP);
#if CONFIG_DIAG
    assert(w.data_releases==0);
#endif
    shared_ptt_t a=nondet_state();
    a.arm.high=BIT(); a.arm.armed=BIT(); a.arm.settled=BIT(); a.arm.started=BIT();
    a.high_rx_seen=BIT(); a.high_tx_seen=BIT(); a.stuck_timing=BIT(); a.after_send=BIT();
    __CPROVER_assume(a.state<=SHARED_PTT_NOISE);
    shared_ptt_t b=a;
#if CONFIG_DIAG
    b.data_releases=nondet_u();
#endif
    shared_ptt_line_t line=nondet_line();
    line.keyed=BIT(); line.rx_seen=BIT(); line.tx_seen=BIT();
    step(&a,&b,BIT(),line,nondet_u());
    assert(b.state<=SHARED_PTT_NOISE);
    uint32_t later=nondet_u();
    assert(previous_stuck(&a,later)==shared_ptt_stuck(&b,later));
}
#else
#include <stdio.h>
int main(void) {
    shared_ptt_t a={0}, b={0};
    shared_ptt_line_t line={0};
    uint32_t t=UINT32_MAX-375u;
#define SCAN(LOW,OFFSET) step(&a,&b,(LOW),line,t+(OFFSET))
    assert(!SCAN(false,0));
    assert(!SCAN(false,250));
    assert(!SCAN(false,350));
    t+=351;
    for(unsigned i=1;i<=257;i++,t+=200u) {
        assert(!SCAN(true,0));
        assert(!SCAN(true,19));
        assert(SCAN(true,20));
        line.keyed=true;
        line.rx_seen=line.tx_seen=true;
        line.rx_ms=line.tx_ms=t+27;
        assert(!SCAN(true,27));
        assert(!SCAN(true,78));
        line.keyed=false;
        assert(!SCAN(true,99));
        assert(!SCAN(false,100));
#if CONFIG_DIAG
        assert(b.data_releases==(i<255?i:255));
#endif
    }
    assert(SCAN(true,0)==false && SCAN(true,20));
    line.keyed=true;
    ++line.flagged;
    assert(!SCAN(true,70));
    assert(b.noise_releases==1);
    printf("diag=%u, 257 data releases through wrap, high clears latch, separate noise release passed\n",CONFIG_DIAG);
}
#endif
