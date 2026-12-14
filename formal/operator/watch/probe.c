// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
static void watch_state(const char *tag) {
 tick(); draw(); show(tag);
 printf("WATCH %s now=%u sel=%u tuned=%u rx=%u uiSel=%u uiRx=%u target=%u power=%u uiTarget=%u uiPower=%u storedA=%u storedB=%u writes=%d\n",
 tag,now,sm.dual_sel,sm.dual_at,sm.view.state==RS_RX,ui_st.dual.sel,ui_st.dual.rx,
 sm.view.dmr.target_id,sm.view.power,ui_view()->dmr.target_id,ui_view()->power,chans[1].contact,chans[4].contact,cp_writes);
}
static void watch_tx(const char *tag) {
 unsigned first=sim.air_count;
 req(RREQ_PTT,1); logical(ACT_PTT,GESTURE_DOWN); wait_ms(500);
 CHECK(sm.view.state==RS_TX && sim.air_count>first);
 dmr_lc_t lc={0}; if(sim.air_count>first) air_lc(first,&lc);
 printf("AIR %s ch=%u hz=%u dst=%u private=%d power=%u sel=%u\n",tag,sm.view.channel_number,hw.tx_hz,lc.dst,lc.flco==DMR_FLCO_UNIT_VOICE,hw.tx_power,sm.dual_sel);
 CHECK(lc.dst==sm.view.dmr.call.dst);
 req(RREQ_PTT,0); logical(ACT_PTT,GESTURE_UP); wait_ms(700);
}
int main(int argc,char **argv) {
 if(argc!=5)return 2;
 int mono=atoi(argv[1]),tb=atoi(argv[2]),rx=atoi(argv[3]),op=atoi(argv[4]);
 prepare(mono,true);
 chans[1]=chans[4]; chans[1].rx_hz=chans[1].tx_hz=439500000; strcpy(chans[1].name,"DMR A");
 req(RREQ_ZONE_POS,0); wait_ms(100);
 setting(UI_SET_UPDOWN_HOME,2); setting(UI_SET_DUAL_TALK_BACK,tb);
 CHECK(ui_svc_dual(two,1)); wait_ms(200); await_side(1); tick(); await_side(0); tick();
 CHECK(sm.dual_sel==1 && ui_st.dual.sel==1);
 if(rx){hear_call(true,201,9991234,2,1,false); tick(); CHECK(sm.view.state==RS_RX && sm.dual_at==0);}
 printf("CASE mono=%d talkback=%d receiving=%d operation=%d\n",mono,tb,rx,op);
 watch_state("before");
 if(op==2){button(K_STAR,80); button(K_0+1,80); button(K_RED,80);}
 else {button(K_UP,80); if(op==1)button(K_DOWN,80);}
 watch_state("edited");
 wait_ms(2200); watch_state("call-ended");
 watch_tx("first");
 wait_ms(11000); watch_state("expired");
 watch_tx("after-window");
 CHECK(chans[1].contact==1 && chans[4].contact==1 && cp_writes==0);
 CHECK(settings_flush()); reboot(); watch_state("restart");
 printf("RESULT checks=%d failures=%d\n",checks,failures);
 return failures!=0;
}
