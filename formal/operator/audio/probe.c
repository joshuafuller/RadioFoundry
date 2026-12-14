// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Synthetic operator actions and RF events; no device or recorded audio input.
static const unsigned pct[17]={0,6,13,19,25,31,38,44,50,56,63,69,75,81,88,94,100};
static void audio_fixture(bool digital,bool modem) {
 fake_radio.volume=r_volume; fake_power.volume=p_volume; vol_knob=-1;
 if(modem) board.caps|=CAP_MODEM_VOICE; else board.caps&=~CAP_MODEM_VOICE;
 prepare(false,digital);
 setting(UI_SET_TONE_VOLUME,0); wait_ms(200);
 aud.feed=true;
}
static void trace_audio(const char *label) {
 tick(); draw();
 printf("%s ch=%u sql=%u uiSql=%u volume=%d uiVol=%d applied=%d source=%u rx=%d dmr=%u speaker=%d pcm=%d monitor=%d filter=%d scan=%u display=%s\n",
 label,sm.view.channel_number,sm.view.squelch,ui_view()->squelch,sm.view.volume,ui_view()->volume,
 vol_last,sm.view.volume_src,sm.view.state==RS_RX,sm.view.dmr.state,hw.audio,aud.pcm,
 sm.view.monitor,applied.listen.hear_all,sm.view.scan,rendered);
 CHECK(ui_view()->squelch==sm.view.squelch && ui_view()->volume==sm.view.volume);
 CHECK(sm.view.volume==vol_last);
 if(!strcmp(screen.screen,"home") && sm.view.ch.mode==RADIO_MODE_FM) {
  char label[12]; snprintf(label,sizeof label,"[SQ%u]",sm.view.squelch);
  CHECK(strstr(rendered,label));
 }
}
// Match the input task: post raw monitor edges before notifying the UI.
static void monitor_edge(bool down) {
 req(RREQ_MONITOR,down?1:0);
 logical(ACT_MONITOR,down?GESTURE_DOWN:GESTURE_UP);
}
static void volumes(void) {
 audio_fixture(false,false);
 for(unsigned s=0;s<=16;s++) {
  setting(UI_SET_VOLUME,s); wait_ms(100);
  logical(ACT_VOLUME,GESTURE_PRESS);
  char label[20]; if(s) snprintf(label,sizeof label,"[%u]",s); else strcpy(label,"[Muted]");
  CHECK(!strcmp(screen.screen,"volume") && strstr(rendered,label));
  CHECK(vol_last==(int)pct[s] && sm.view.volume_src==RVOL_SOFT);
  trace_audio("preference-volume");
  logical(ACT_BACK,GESTURE_PRESS);
 }
 setting(UI_SET_VOLUME,8); wait_ms(100);
 logical(ACT_VOLUME,GESTURE_PRESS); logical(ACT_NAV_UP,GESTURE_PRESS);
 CHECK(ui_svc_setting_get(UI_SET_VOLUME)==9 && vol_last==56);
 trace_audio("volume-key-up"); logical(ACT_BACK,GESTURE_PRESS);
 vol_knob=20; boot(); run(100); display_init();
 CHECK(vol_last==20 && sm.view.volume_src==RVOL_KNOB);
 req(RREQ_VOLUME_OVERRIDE,3); wait_ms(100);
 CHECK(vol_last==19 && sm.view.volume_src==RVOL_OVERRIDE);
 vol_knob=90; wait_ms(100); CHECK(vol_last==19);
 trace_audio("knob-override");
 req(RREQ_ZONE_POS,1); wait_ms(100); CHECK(vol_last==19);
 req(RREQ_VOLUME_OVERRIDE,-1); wait_ms(100); CHECK(vol_last==90);
 req(RREQ_VOLUME_HOLD,1); vol_knob=30; wait_ms(100);
 CHECK(vol_last==90 && sm.view.volume_knob==30 && sm.view.volume_src==RVOL_HOLD);
 trace_audio("knob-held");
 req(RREQ_VOLUME_HOLD,0); wait_ms(100); CHECK(vol_last==30);
 vol_knob=31; wait_ms(100); CHECK(vol_last==30);
 vol_knob=0; wait_ms(100); CHECK(vol_last==0);
 trace_audio("knob-muted");
 vol_knob=100; wait_ms(100); CHECK(vol_last==100);
}
static void squelch_routes(void) {
 audio_fixture(false,false);
 setting(UI_SET_SQUELCH,5); wait_ms(100); CHECK(sm.view.squelch==5);
 logical(ACT_QUICK,GESTURE_PRESS); logical(ACT_DIGIT_2,GESTURE_PRESS);
 for(unsigned i=0;i<4;i++) logical(ACT_NAV_DOWN,GESTURE_PRESS);
 CHECK(sm.view.squelch==1 && sm.temp_squelch && sm.base_squelch==5);
 trace_audio("quick-channel-level-one");
 logical(ACT_BACK,GESTURE_PRESS);
 CHECK(sm.view.squelch==1 && sm.temp_squelch);
 rx_signal(60,true); run(RADIO_POLL_MS); CHECK(sm.view.state==RS_RX && hw.audio);
 trace_audio("quick-home-displayed-level-one");
 // Return through a different channel: a Quick level is temporary at this pin.
 req(RREQ_ZONE_POS,1); wait_ms(100); CHECK(sm.view.squelch==5 && !hw.audio);
 req(RREQ_ZONE_POS,0); wait_ms(100); CHECK(sm.view.squelch==5);
 trace_audio("channel-restores-default");
 for(unsigned sql=1;sql<=9;sql++) {
  setting(UI_SET_SQUELCH,sql); wait_ms(100);
  unsigned thr=67-3*sql; CHECK(radio_squelch_open_below(sql)==thr);
  rx_signal(120,true); wait_ms(100);
  rx_signal(thr,true); run(RADIO_POLL_MS); CHECK(sm.view.state==RS_IDLE && !hw.audio);
  rx_signal(thr-1,true); run(RADIO_POLL_MS); CHECK(sm.view.state==RS_RX && hw.audio);
  trace_audio("threshold-minus-one-open");
  setting(UI_SET_VOLUME,0); wait_ms(100);
  // Mute changes gain, not reception or the FM routing gate.
  CHECK(vol_last==0 && sm.view.state==RS_RX && hw.audio);
  trace_audio("muted-open-route"); setting(UI_SET_VOLUME,8); wait_ms(100);
  rx_signal(thr+RADIO_SQL_HYST_DB-1,true); run(100); CHECK(sm.view.state==RS_RX && hw.audio);
  rx_signal(thr+RADIO_SQL_HYST_DB,true); hw.st.rssi_dbm=-130;
  run(RADIO_POLL_MS); CHECK(sm.view.state==RS_RX);
  run(RADIO_POLL_MS); CHECK(sm.view.state==RS_IDLE && !hw.audio);
  trace_audio("close-boundary-two-polls");
 }
 rx_signal(120,true); wait_ms(100);
 monitor_edge(true); CHECK(sm.view.monitor && hw.audio && sm.view.state==RS_IDLE);
 trace_audio("fm-monitor-held"); monitor_edge(false); CHECK(!hw.audio);
 req(RREQ_SQUELCH,-20); wait_ms(100); CHECK(sm.view.squelch==0 && hw.audio);
 trace_audio("squelch-zero"); req(RREQ_ZONE_POS,1); wait_ms(100); CHECK(!hw.audio);
 req(RREQ_ZONE_POS,0); req(RREQ_SCAN,RSCAN_ZONE); run(25);
 CHECK(sm.view.scan==SCAN_ZONE && !hw.audio);
 unsigned previous=sm.view.channel_number,hops=0;
 for(unsigned t=0;t<1000;t+=25) { run(25); CHECK(!hw.audio); if(previous!=sm.view.channel_number) {hops++;previous=sm.view.channel_number;} }
 CHECK(hops>0); trace_audio("idle-scan-routes-closed");
 req(RREQ_SCAN,RSCAN_STOP); CHECK(sm.view.scan==SCAN_OFF && !hw.audio);
}
static void end_audio_call(unsigned group) {
 uint8_t lc[9]; mk_lc(lc,true,group,9991234); burst_lc(lc,2,true); wait_ms(500);
}
static void digital_routes(bool modem) {
 audio_fixture(true,modem);
 hear_call(true,201,9991234,2,2,false); trace_audio("wanted-dmr");
 CHECK(sm.view.dmr.state==RDMR_RX && hw.audio==modem);
 CHECK(modem || aud.pcm);
 end_audio_call(201); CHECK(sm.view.dmr.state==RDMR_IDLE && !hw.audio && !aud.pcm);
 hear_call(true,888,9991234,2,2,false); trace_audio("unrelated-dmr");
 CHECK(sm.view.dmr.state==RDMR_RX_OTHER && !hw.audio && !aud.pcm);
 end_audio_call(888);
 monitor_edge(true); monitor_edge(false);
 CHECK(sm.view.dmr.hear_all && applied.listen.hear_all);
 hear_call(true,888,9991234,2,2,false); trace_audio("digital-monitor-unrelated");
 CHECK(sm.view.dmr.state==RDMR_RX && hw.audio==modem && (modem || aud.pcm));
 setting(UI_SET_VOLUME,0); wait_ms(100); CHECK(vol_last==0);
 trace_audio("digital-muted"); end_audio_call(888);
 req(RREQ_ZONE_POS,0); wait_ms(100); CHECK(!hw.audio && !aud.pcm);
 req(RREQ_ZONE_POS,3); wait_ms(100);
 CHECK(!sm.view.dmr.hear_all && !applied.listen.hear_all && !hw.audio && !aud.pcm);
 trace_audio("digital-revisit-idle");
}
int main(void) {
 volumes(); squelch_routes(); digital_routes(false); digital_routes(true);
 printf("audio checks=%d failures=%d\n",checks,failures); return failures?1:0;
}
