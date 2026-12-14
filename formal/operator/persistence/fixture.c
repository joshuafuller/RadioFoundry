// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "operator.c"
#include "input/keyassign.h"

static void lifecycle(int vfo,int edit,int boundary,int saved,int active)
{
 prepare(false,true);
 if(vfo) { req(RREQ_VFO_COPY,0); wait_ms(100); }
 CHECK(sm.view.vfo==vfo && sm.view.ch.mode==RADIO_MODE_DMR);
 setting(UI_SET_HEAR_ALL_DEFAULT,!edit);
 CHECK(settings_flush());
 setting(UI_SET_HEAR_ALL_DEFAULT,edit);
 settings_stats_t before,after;
 settings_get_stats(&before);
 uint32_t changed=now;
 settings_poll(changed+SETTINGS_SAVE_DELAY_MS-1);
 settings_get_stats(&after);
 CHECK(after.seq==before.seq);
 if(boundary==1) CHECK(settings_flush());
 if(boundary==2) settings_poll(changed+SETTINGS_SAVE_DELAY_MS);
 CHECK(storage_init()); CHECK(settings_init()==SETTINGS_LOADED);
 settings_t st; settings_read(&st);
 CHECK(!!(st.ui_flags&SETTINGS_UI_HEAR_ALL)==saved);
 boot(); run(100); display_init(); wait_ms(100);
 CHECK(sm.view.vfo==vfo && sm.view.ch.mode==RADIO_MODE_DMR);
 CHECK(ui_svc_setting_get(UI_SET_HEAR_ALL_DEFAULT)==saved);
 CHECK(applied.listen.hear_all==active);
 CHECK(sm.view.dmr.hear_all_latch==active);
 // An unrelated group, outside the talk target and the RX group list.
 CHECK(applied.talk_target.id!=3100);
 hear_call(true,3100,9997777,sm.view.ch.color_code,1,false);
 CHECK(sm.view.dmr.call.dst==3100);
 CHECK(sm.view.dmr.state==(active?RDMR_RX:RDMR_RX_OTHER));
 printf("vfo=%d edit=%d boundary=%d stored=%d ui=%d applied=%d unrelatedState=%d\n",
  vfo,edit,boundary,saved,ui_svc_setting_get(UI_SET_HEAR_ALL_DEFAULT),applied.listen.hear_all,sm.view.dmr.state);
 run(600);
 // Manual monitor overrides the VFO exclusion and a disabled preference.
 req(RREQ_DMR_HEAR_ALL,1); run(100);
 hear_call(true,3100,9997777,sm.view.ch.color_code,1,false);
 CHECK(applied.listen.hear_all && sm.view.dmr.state==RDMR_RX);
 CHECK(ui_svc_setting_get(UI_SET_HEAR_ALL_DEFAULT)==saved);
}
static void keys(const char *phase,const char *path)
{
 prepare(false,true);
 board.keymap=keymap; board.keymap_len=LEN(keymap);
 board.side_keys=side_keys; board.side_key_count=LEN(side_keys);
 board.home_keys=home_keys; board.home_key_count=LEN(home_keys);
 if(!strcmp(phase,"keyread")) {
  FILE *f=fopen(path,"rb"); CHECK(f!=NULL);
  if(!f) return;
  CHECK(fread(cp_quick,sizeof(cp_quick),1,f)==1); fclose(f); cp_serial++;
 }
 ui_svc_keys_poll();
 if(!strcmp(phase,"keywrite")) {
  CHECK(ui_svc_setting_set(UI_SET_KEY_FIRST,KEYFN_MONITOR_TOGGLE));
  CHECK(ui_svc_setting_get(UI_SET_KEY_FIRST)==KEYFN_MONITOR_TOGGLE);
  CHECK(got_keymap[1].short_action==ACT_MONITOR_TOGGLE);
  CHECK(cp_quick[0]==0);
  CHECK(!ui_svc_setting_set(UI_SET_KEY_FIRST,KEYFN_COUNT));
  CHECK(ui_svc_setting_get(UI_SET_KEY_FIRST)==KEYFN_MONITOR_TOGGLE);
  ui_svc_keys_poll(); storage_job_poll(); ui_svc_keys_poll();
  CHECK(cp_quick[0]==KEYASSIGN_MARKER && cp_quick[1]==KEYFN_MONITOR_TOGGLE);
  FILE *f=fopen(path,"wb"); CHECK(f!=NULL);
  if(f) { CHECK(fwrite(cp_quick,sizeof(cp_quick),1,f)==1); fclose(f); }
 } else {
  CHECK(cp_quick[1]==KEYFN_MONITOR_TOGGLE);
  CHECK(ui_svc_setting_get(UI_SET_KEY_FIRST)==KEYFN_MONITOR_TOGGLE);
  CHECK(got_keymap[1].short_action==ACT_MONITOR_TOGGLE);
  logical(got_keymap[1].short_action,GESTURE_PRESS);
  CHECK(sm.view.dmr.hear_all_latch && applied.listen.hear_all);
  hear_call(true,3100,9997777,2,1,false);
  CHECK(sm.view.dmr.state==RDMR_RX);
  // Invalid stored values fall back to the board's Monitor action on fresh reload.
  cp_quick[1]=255; cp_serial++; ui_svc_keys_poll();
  CHECK(ui_svc_setting_get(UI_SET_KEY_FIRST)==KEYFN_DEFAULT);
  CHECK(got_keymap[1].short_action==ACT_MONITOR && got_keymap[1].raw_edges);
 }
 printf("%s persisted=%u ui=%d appliedAction=%u\n",phase,cp_quick[1],ui_svc_setting_get(UI_SET_KEY_FIRST),got_keymap[1].short_action);
}
int main(int argc,char **argv)
{
 if(argc==6) lifecycle(atoi(argv[1]),atoi(argv[2]),atoi(argv[3]),atoi(argv[4]),atoi(argv[5]));
 else if(argc==3) keys(argv[1],argv[2]); else return 2;
 printf("checks=%d failures=%d\n",checks,failures);
 return failures!=0;
}
