// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "xband.h"
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#define CONFIG_CROSSBAND 1
#define XB_ID_OFF 0
#define RS_IDLE 0
#define RS_RX 1
#define RS_TX 2
#define RADIO_MODE_FM 1
#define TONE_NONE 0
#define RADIO_XBAND_OFF 0
#define RADIO_XBAND_TONES 2
#define RADIO_XBAND_MODES 3
#define XBAND_SPLIT_HZ 300000000u
#define XBAND_ATTACK_MS 150u
#define XBAND_HANG_MS 300u
#define XBAND_SETTLE_MS 300u
#define XBAND_ATTACK_WEAK_MS 1000u
#define XBAND_HANG_WEAK_MS 1200u
#define XBAND_GUARD_MS 1500u
#define XBAND_CLEAR_MS 2000u
#define XBAND_TOT_S 180u
#define XBAND_STRONG_DB 8

typedef int radio_dual_ref_t;
typedef struct { bool up,tuned,sense,active; int noise; } rx2_status_t;
typedef struct {
    xband_t xb;
    bool xb_keyed,ptt,rx2_on,hotspot,rx2_toned;
    unsigned xb_on,xb_id,dual_sel,dual_at,rx2_hz;
    radio_dual_ref_t dual[2];
    int xb_cwid[2];
    struct {
        int state,squelch,noise;
        unsigned tot_s;
        bool monitor,am,bcast;
        unsigned xband_count,xband_ids;
        struct { int mode; uint32_t rx_hz,tx_hz; struct { int type; } rx_tone; } ch;
    } view;
} radio_sm_t;
static bool allow=true, relay_on, watch=true, key_allowed=true;
static rx2_status_t status_value={true,true,false,false,0};
static unsigned unkeys,ends;
static bool relay(bool on) { if(on && !allow)return false;relay_on=on;return true; }
static void status(rx2_status_t *s) { *s=status_value; }
static struct { struct { bool (*relay)(bool);void (*status)(rx2_status_t*); } *rx2; } board;
static bool dual_running(const radio_sm_t *sm) { (void)sm;return watch; }
static void ptt_release(radio_sm_t *sm,bool roger,uint32_t now)
{ (void)roger;(void)now;sm->ptt=false;sm->view.state=RS_IDLE;unkeys++; }
static void fm_tx_end(radio_sm_t *sm,bool keyed,uint32_t now)
{ (void)keyed;(void)now;sm->view.state=RS_IDLE;ends++; }
static void ptt_down(radio_sm_t *sm,uint32_t now)
{ (void)now;sm->ptt=true;sm->view.state=key_allowed?RS_TX:RS_IDLE; }
static void dual_start(radio_sm_t *sm,const radio_dual_ref_t refs[2],uint8_t selected,uint32_t now)
{ (void)refs;(void)now;sm->dual_at=sm->dual_sel=selected; }
static void xband_publish(radio_sm_t *sm) { (void)sm; }
static void xband_id_end(radio_sm_t *sm,bool sent,uint32_t now) { (void)sent;(void)now;sm->xb_id=XB_ID_OFF; }
static bool xband_id_service(radio_sm_t *sm,const bool heard[2],uint32_t now)
{ (void)sm;(void)heard;(void)now;return false; }
static unsigned radio_squelch_open_below(int q) { (void)q;return 50; }
#include "sm_extract.inc"
static radio_sm_t fresh(void)
{
    radio_sm_t sm={0};
    sm.rx2_on=true;sm.xb_on=1;sm.rx2_hz=145000000u;
    sm.view.ch.mode=RADIO_MODE_FM;sm.view.ch.rx_hz=sm.view.ch.tx_hz=435000000u;
    sm.view.tot_s=1;
    return sm;
}
static void service_key(radio_sm_t *sm,uint32_t b)
{
    sm->view.state=RS_IDLE;status_value.active=true;
    xband_service(sm,b);xband_service(sm,b+300u);xband_service(sm,b+450u);
    assert(sm->xb_keyed && sm->ptt && relay_on && sm->view.state==RS_TX && sm->xb.src==1);
}
int main(void)
{
    static __typeof__(*board.rx2) hooks={relay,status};board.rx2=&hooks;
    uint32_t b=UINT32_MAX-900u;
    radio_sm_t sm=fresh();service_key(&sm,b);
    xband_service(&sm,b+1450u);
    assert(!sm.xb_keyed && !sm.ptt && !relay_on && sm.xb.ch[1].locked);
    sm=fresh();service_key(&sm,b);
    xband_request(&sm,RADIO_XBAND_OFF,b+451u);
    assert(sm.xb.state==XBAND_OFF && !sm.xb_on && !sm.ptt && !relay_on);
    sm=fresh();service_key(&sm,b);sm.view.state=RS_IDLE;
    xband_service(&sm,b+460u);
    assert(!sm.xb_keyed && !sm.ptt && !relay_on && sm.xb.last_end==XBAND_END_REFUSED && sm.xb.ch[1].locked);
    sm=fresh();service_key(&sm,b);watch=false;
    xband_service(&sm,b+460u);
    assert(!sm.xb_on && !sm.xb_keyed && !relay_on && !sm.ptt);watch=true;
    sm=fresh();key_allowed=false;status_value.active=true;
    xband_service(&sm,b);xband_service(&sm,b+300u);xband_service(&sm,b+450u);
    assert(!sm.xb_keyed && !sm.ptt && !relay_on && sm.xb.ch[1].locked);key_allowed=true;
    sm=fresh();sm.ptt=true;sm.view.state=RS_TX;
    xband_service(&sm,b);assert(sm.xb.state==XBAND_OFF && sm.ptt);
    printf("actual service/key/unkey/request replay: timeout, off, external TX loss, watch loss, refusal, operator PTT PASS (unkeys=%u)\n",unkeys);
    return 0;
}
