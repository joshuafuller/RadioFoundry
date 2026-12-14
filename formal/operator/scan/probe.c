// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
static void scan_trace(const char *label) {
 printf("%s t=%u channel=%u pos=%u hz=%u tuned=%u phase=%u phase_ms=%u skip=%u reply=%u reply_s=%u dmr=%u kind=%u\n",
 label,now,sm.view.channel_number,sm.view.zone_pos,hw.rx_hz,sm.scan.tuned_ms,sm.scan.phase,sm.scan.phase_ms,sm.scan.skipped,sm.view.dmr.reply_active,sm.view.dmr.reply_s,sm.view.dmr.state,sm.scan.kind);
}
static void fixture(unsigned delay,unsigned reply) {
 setup_codeplug();
 chans[6]=chans[4]; chans[6].listen_list=0;
 chans[2].scan_skip=true;
 zones[0].count=5;
 zones[0].channels[0]=4; zones[0].channels[1]=6; zones[0].channels[2]=3; zones[0].channels[3]=2; zones[0].channels[4]=1;
 start();
 radio_settings_t s=sm.set; s.scan_delay_ms=delay; s.reply_s=reply; s.scan_priority=false;
 radio_sm_set_settings(&sm,&s,now);
 run(100);
}
static void replay(unsigned delay,unsigned reply,bool skip) {
 fixture(delay,reply);
 req(RREQ_ZONE_POS,4); req(RREQ_SCAN,RSCAN_ZONE); run(75);
 uint8_t first[9]; mk_lc(first,true,9,9995555); burst_lc(first,2,false); run(30);
 hear_call(true,9,9995555,2,1,false);
 scan_trace("held"); CHECK(sm.scan.phase==SCAN_PH_HOLD && sm.view.channel_number==4);
 uint8_t lc[9]; mk_lc(lc,true,9,9995555); burst_lc(lc,2,true);
 for(unsigned t=0;t<200 && sm.scan.phase!=SCAN_PH_RESUME;t+=5) run(5);
 scan_trace("call-ended"); CHECK(sm.scan.phase==SCAN_PH_RESUME);
 CHECK(sm.view.dmr.reply_active==(reply!=0));
 uint32_t ended=sm.scan.phase_ms;
 if (skip) { req(RREQ_SCAN,RSCAN_NUISANCE); }
 else {
  // Stop one poll before the exact delay boundary; then take its first eligible poll.
  while(sm.view.channel_number==4 && now-ended+RADIO_POLL_MS<delay) run(RADIO_POLL_MS);
  if(delay>RADIO_POLL_MS) { CHECK(sm.view.channel_number==4); scan_trace("before-delay"); }
  while(sm.view.channel_number==4 && now-ended<=delay+RADIO_POLL_MS) run(5);
 }
 scan_trace(skip?"skip-hop":"resume-hop");
 CHECK(sm.view.channel_number==6 && hw.rx_hz==chans[6].rx_hz);
 CHECK(sm.scan.phase==SCAN_PH_LISTEN);
 if(!skip) CHECK(now-ended>=delay && now-ended<delay+RADIO_POLL_MS+10);
 run(25); scan_trace("hop-view-refreshed"); CHECK(!sm.view.dmr.reply_active);
 // The successor shares RF/CC/TS/default destination but does not accept TG 9.
 // Deliver its header immediately after settling, while still in the dwell.
 run(50); burst_lc(lc,2,false); run(30);
 scan_trace("successor-unwanted");
 CHECK(sm.view.dmr.state!=RDMR_RX && sm.scan.phase!=SCAN_PH_HOLD);
 unsigned visits4=0,visits6=0,holds=0; uint16_t prev=0;
 for(unsigned t=0;t<1500;t+=5) {
  run(5); if(sm.view.channel_number!=prev) {
   if(sm.view.channel_number==4) visits4++;
   if(sm.view.channel_number==6) visits6++;
   prev=sm.view.channel_number; scan_trace("sweep");
  }
  CHECK(sm.view.channel_number!=2 && sm.view.channel_number!=3);
  holds+=sm.scan.phase==SCAN_PH_HOLD||sm.scan.phase==SCAN_PH_RESUME;
 }
 CHECK(visits6>=2 && (skip?visits4==0:visits4>=1) && holds==0);
 req(RREQ_SCAN,RSCAN_STOP); CHECK(sm.scan.kind==SCAN_OFF && sm.scan.skipped==0); scan_trace("stopped");
 req(RREQ_ZONE_POS,0); req(RREQ_SCAN,RSCAN_ZONE); run(75);
 CHECK(sm.scan.kind==SCAN_ZONE && !scan_pos_skipped(&sm.scan,0)); scan_trace("restarted");
 boot(); CHECK(sm.scan.kind==SCAN_OFF && sm.scan.skipped==0); scan_trace("boot");
}
static void edges(void) {
 fixture(30000,10); req(RREQ_SCAN,RSCAN_ZONE); req(RREQ_SCAN,RSCAN_NUISANCE);
 // Monitor holds the actual channel, with no time-based exit; releasing starts a new dwell.
 req(RREQ_MONITOR,1); run(100); CHECK(sm.scan.phase==SCAN_PH_PAUSED); uint16_t ch=sm.view.channel_number;
 run(31000); CHECK(sm.view.channel_number==ch && sm.scan.phase==SCAN_PH_PAUSED); scan_trace("paused");
 req(RREQ_MONITOR,0); run(25); CHECK(sm.scan.phase==SCAN_PH_LISTEN); scan_trace("unpaused");
 req(RREQ_SCAN,RSCAN_NUISANCE); CHECK(sm.view.channel_number==4);
 req(RREQ_SCAN,RSCAN_NUISANCE); CHECK(sm.scan.kind==SCAN_OFF);
 req(RREQ_SCAN,RSCAN_ZONE); req(RREQ_SCAN,RSCAN_NUISANCE); req(RREQ_SCAN,RSCAN_NUISANCE);
 req(RREQ_SCAN,RSCAN_NUISANCE); CHECK(sm.scan.kind==SCAN_OFF && sm.scan.skipped==0); scan_trace("exhausted");
 req(RREQ_SCAN,RSCAN_ZONE); CHECK(sm.scan.kind==SCAN_ZONE); scan_trace("exhaustion-restart");
 req(RREQ_SCAN,RSCAN_STOP);
 zones[0].count=1; boot(); req(RREQ_ZONE_POS,0); req(RREQ_SCAN,RSCAN_ZONE); CHECK(sm.scan.kind==SCAN_OFF); scan_trace("one-channel-refused");
 // Engine boundaries isolate timer ownership from receiver scheduling.
 scan_t sc={0}; scan_cfg_t c={.dwell_ms=150,.delay_ms=30000,.resume=SCAN_RESUME_CARRIER};
 scan_begin(&sc,SCAN_ZONE,&c,0); scan_poll(&sc,100,true,true,false);
 CHECK(sc.phase==SCAN_PH_HOLD); scan_poll(&sc,200,false,false,false);
 CHECK(sc.phase==SCAN_PH_RESUME);
 CHECK(scan_poll(&sc,30199,false,false,false)==SCAN_ACT_NONE);
 CHECK(scan_poll(&sc,30200,false,false,false)==SCAN_ACT_NEXT);
 scan_poll(&sc,30200,true,true,false); CHECK(sc.phase==SCAN_PH_HOLD);
 scan_tuned(&sc,30200); CHECK(sc.phase==SCAN_PH_LISTEN && !sc.heard);
 printf("engine boundary before=30199 exact=30200 resume-on-signal=hold tune-clears-history=1\n");
}
int main(void) {
 for(unsigned d=0;d<3;d++) for(unsigned r=0;r<3;r++) for(unsigned k=0;k<2;k++) {
  unsigned delay=(unsigned[]){0,2000,30000}[d],reply=(unsigned[]){0,1,10}[r];
  printf("CASE delay=%u reply=%u skip=%u\n",delay,reply,k); replay(delay,reply,k);
 }
 edges(); printf("scan checks=%d failures=%d\n",checks,failures); return failures?1:0;
}
