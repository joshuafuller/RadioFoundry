// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include <stdio.h>
#include "p25/p25_follow.c"

#ifdef FORMAL
extern unsigned nondet_uint(void);
extern unsigned short nondet_ushort(void);
#define REQUIRE(x) __CPROVER_assume(x)
#else
#define REQUIRE(x) assert(x)
#endif

/* Every transition executes repository C. Symbolic state is constrained to one
 * configured FDMA control channel and a three-entry RX group list. */
static int check(unsigned scenario, uint16_t own, uint16_t listed,
                 uint16_t patch, uint16_t other, uint32_t origin, uint32_t age)
{
    uint16_t groups[3] = {listed, listed, 0};
    p25_follow_cc_t cc = {.hz = 851000000};
    p25_follow_hooks_t hooks = {0};
    p25_follow_cfg_t cfg = {.talk_group=own, .groups=groups, .ngroups=3,
        .cc=&cc, .ncc=1, .hold_ms=1000, .unit_id=123456};
    p25_follow_t f = {0};
    f.cfg=&cfg; f.hooks=&hooks; f.good=0;
    f.view.state=P25_FOLLOW_CONTROL;
    f.supergroup=patch;
    f.hold_tg=own; f.t_hold=origin;
    uint32_t now=origin+age;
    switch (scenario) {
    case 0: return !group_wanted(&f,0,now);
    case 1: f.hold_tg=0; return group_wanted(&f,listed,now);
    case 2: f.hold_tg=0; return !group_wanted(&f,other,now);
    case 3: return group_wanted(&f,patch,now);
    case 4: return !group_wanted(&f,listed,now);
    case 5: return group_wanted(&f,listed,origin+1000);
    case 6: return group_wanted(&f,0xFFFF,now);
    case 7:
        f.hold_tg=0; f.view.tg=0xFFFF; f.view.state=P25_FOLLOW_VOICE;
        f.t_call=origin; f.t_state=origin+1; f.t_good=origin+2;
        leave(&f,LEAVE_TERM,now);
        return f.hold_tg==0;
    case 8: {
        /* A decoded wrong LC arrives after the preceding voice-unit callback.
         * The saved pre-unit state says our over already ended. */
        p25_call_t call={0};
        call.have_lc=true; call.lc.lcf=P25_LCF_GROUP; call.lc.tgid=other;
        f.hold_tg=0; f.view.tg=own; f.view.state=P25_FOLLOW_VOICE;
        f.t_call=origin; f.t_state=f.t_good=now;
#ifdef REV_PR
        f.t_unit=origin+1; f.unit_between=true;
#endif
        p25_follow_call(&f,&call,now);
        return f.view.state==P25_FOLLOW_CONTROL && f.hold_tg==own && f.t_hold==origin+1;
    }
    case 9: {
        p25_call_t call={0};
        call.have_lc=true; call.lc.lcf=P25_LCF_GROUP; call.lc.tgid=other;
        f.hold_tg=0; f.view.tg=own; f.view.state=P25_FOLLOW_VOICE;
        f.t_call=origin; f.t_state=f.t_good=now; f.left_ch=0x1001;
#ifdef REV_PR
        f.t_unit=origin; f.unit_between=false;
#endif
        p25_follow_call(&f,&call,now);
        f.tuning=false;
        f.iden[1].flags=IDEN_VALID; f.iden[1].base_hz=851000000;
        f.iden[1].spacing5=1250; f.iden[1].slots=1;
        return consider(&f,P25_OP_GRP_V_GRANT,false,0x1001,own,0,42,true,0,now+1);
    }
    case 10: cfg.flags=P25_FOLLOW_ALL_GROUPS; f.hold_tg=0;
        return group_wanted(&f,other,now);
    case 11: {
        /* Explicit alias acceptance still works for the selected group's patch. */
        p25_call_t call={0};
        call.have_lc=true; call.lc.lcf=P25_LCF_GROUP; call.lc.tgid=patch;
        f.view.state=P25_FOLLOW_VOICE; f.view.tg=own; f.regroup_opts=0x80;
        f.t_call=origin; f.t_state=f.t_good=now;
        p25_follow_call(&f,&call,now);
        return f.view.state==P25_FOLLOW_VOICE && !f.view.wrong_call;
    }
    }
    return 0;
}
int main(void)
{
#ifdef FORMAL
    unsigned scenario=nondet_uint();
    uint16_t own=nondet_ushort(), listed=nondet_ushort();
    uint16_t patch=nondet_ushort(), other=nondet_ushort();
    uint32_t origin=nondet_uint(), age=nondet_uint();
    REQUIRE(scenario<12);
    REQUIRE(own>0 && own<0xFFFF && listed>0 && listed<0xFFFF);
    REQUIRE(patch>0 && patch<0xFFFF && other>0 && other<0xFFFF);
    REQUIRE(own!=listed && own!=patch && own!=other);
    REQUIRE(listed!=patch && listed!=other && patch!=other);
    REQUIRE(age>=3 && age<=399);
    assert(check(scenario,own,listed,patch,other,origin,age));
#else
    unsigned failed=0;
    for (unsigned i=0;i<12;i++) {
        int ok=check(i,100,200,300,400,UINT32_MAX-20,30);
        printf("scenario %u %s\n",i,ok?"PASS":"FAIL");
        if(!ok) failed|=1u<<i;
    }
    printf("failure_mask=0x%03x\n",failed);
    return failed?1:0;
#endif
}
