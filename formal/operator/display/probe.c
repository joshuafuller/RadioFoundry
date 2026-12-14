// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Synthetic host boundary: the RTOS supplies idle and dispatch ordering; the
// extracted UI functions and linked settings/UI/battery predicates are real.
static unsigned displayed, display_writes, key_light;
static void capture_light(uint8_t p) { displayed=p; ++display_writes; }
static void capture_keys(bool p) { key_light=p; }
uint8_t radio_backlight_pct(uint8_t b,uint32_t idle)
{
 radio_settings_t rs;
 radio_get_settings(&rs);
 return batt_backlight_pct(b,rs.backlight_dim_s,rs.backlight_off_s,idle,sm.view.battery);
}
static unsigned expect_light(unsigned b,int mode,unsigned idle,unsigned low)
{
 unsigned dim=mode<0?-mode:mode, off=mode>0?mode*4:0;
 unsigned p=off && idle>=off*1000?0:dim && idle>=dim*1000?(b/5<5?5:b/5):b;
 return low && p>30?30:p;
}
static void frame(unsigned idle,bool activity)
{
 fixture_idle=idle;
 if (activity) radio_active_ms=now;
 ui_app_tick(&snapshot,now);
 if (ui_app_take_wake()) radio_active_ms=now;
 set_backlight(backlight_target(now));
}
int main(void)
{
 prepare(false,false);
 lcd.set_backlight=capture_light;
 lcd.set_key_light=capture_keys;
 const int raw[]={-1,0,3,10,20,30,50,100,101,250};
 const int modes[]={0,5,-10,30};
 const unsigned edges[]={0,1,4999,5000,5001,9999,10000,10001,19999,20000,20001,29999,30000,30001,119999,120000,120001};
 for (unsigned r=0;r<LEN(raw);r++) {
  int b=raw[r]<10?10:raw[r]>100?100:raw[r];
  CHECK(ui_svc_setting_set(UI_SET_BRIGHTNESS,raw[r]));
  CHECK(ui_svc_setting_get(UI_SET_BRIGHTNESS)==b);
  ui_apply_setting(UI_SET_BRIGHTNESS,raw[r]);
  CHECK(ui_app_brightness()==(raw[r]>=10 && raw[r]<=100?raw[r]:100));
  ui_apply_setting(UI_SET_BRIGHTNESS,b);
  for (unsigned m=0;m<LEN(modes);m++) for (int saver=0;saver<2;saver++) {
   setting(UI_SET_BACKLIGHT_S,modes[m]);
   setting(UI_SET_BATTERY_SAVER,saver);
   for (int low=0;low<3;low++) for (unsigned e=0;e<LEN(edges);e++) {
    fixture_idle=edges[e];
    radio_active_ms=now-edges[e];
    sm.view.battery=low;
    set_backlight(backlight_target(now));
    CHECK(displayed==expect_light(b,modes[m],edges[e],low));
    CHECK(key_light==(displayed!=0 && displayed>=(unsigned)b));
    CHECK(ui_app_brightness()==b && ui_svc_setting_get(UI_SET_BRIGHTNESS)==b);
    // A key at each side of dim/off restores light without changing the request.
    set_backlight(backlight_wake());
    CHECK(displayed==(unsigned)(low && b>30?30:b));
    CHECK(ui_svc_setting_get(UI_SET_BRIGHTNESS)==b);
   }
  }
 }
 // Invalid stored data is interpreted safely instead of being displayed raw.
 settings_t *st=settings_begin(); st->brightness=3; settings_end(now);
 CHECK(ui_svc_setting_get(UI_SET_BRIGHTNESS)==100);
 ui_app_init(); CHECK(ui_app_brightness()==100);
 setting(UI_SET_BRIGHTNESS,50);
 setting(UI_SET_BACKLIGHT_S,5);
 setting(UI_SET_AUTO_LOCK_S,0);
 sm.view.battery=BATT_OK;
 snapshot=sm.view; snapshot.state=RS_IDLE;
 ui_app_set_view(&snapshot);
 backlight_now=0; displayed=0; fixture_idle=0;
 task_key((input_event_t){ACT_SELECT,GESTURE_PRESS,0});
 CHECK(displayed==50); ui_app_status(&screen); CHECK(screen.depth==0);
 task_key((input_event_t){ACT_SELECT,GESTURE_PRESS,0});
 ui_app_status(&screen); CHECK(screen.depth>0);
 ui_app_init(); ui_app_set_view(&snapshot);
 CHECK(ui_app_key_while_dark(&(input_event_t){ACT_PTT,GESTURE_DOWN,0}));
 CHECK(ui_app_key_while_dark(&(input_event_t){ACT_MONITOR,GESTURE_DOWN,0}));
 CHECK(ui_app_key_while_dark(&(input_event_t){ACT_EMERGENCY,GESTURE_LONG,0}));
 // Temporary debug wake brightness never changes requested or persisted level.
 ui_brightness_override(80); sm.view.battery=BATT_LOW;
 set_backlight(backlight_wake()); CHECK(displayed==30 && !key_light);
 CHECK(ui_app_brightness()==50 && ui_svc_setting_get(UI_SET_BRIGHTNESS)==50);
 ui_brightness_override(0); sm.view.battery=BATT_OK;
 set_backlight(backlight_wake()); CHECK(displayed==50);
 // Receive refreshes only the illumination clock. Auto-lock remains key-based.
 for (int saver=0;saver<2;saver++) for (int tx=0;tx<2;tx++) {
  setting(UI_SET_BATTERY_SAVER,saver);
  setting(UI_SET_AUTO_LOCK_S,30);
  ui_app_init(); snapshot=sm.view; snapshot.state=tx?RS_TX:RS_IDLE;
  ui_app_set_view(&snapshot); ui_app_tick(&snapshot,now); ui_app_take_wake();
  unsigned base=now;
  now=base+29999; radio_active_ms=base;
  frame(29999,false); CHECK(displayed==0 && !ui_st.locked);
  snapshot.state=tx?RS_TX:RS_RX; snapshot.ch.mode=RADIO_MODE_FM; snapshot.bcast=false;
  CHECK(radio_view_wakes(&snapshot));
  now=base+30000; frame(30000,radio_view_wakes(&snapshot));
  CHECK(displayed==50 && ui_st.locked==!tx);
  snapshot.state=RS_IDLE;
  now=base+34999; frame(34999,false); CHECK(displayed==50);
  now=base+35000; frame(35000,false); CHECK(displayed==10);
  now=base+50000; frame(50000,false); CHECK(displayed==0);
 }
 // Clean save + actual settings/boot/UI restart restores the request, not dim/off.
 setting(UI_SET_BRIGHTNESS,40); setting(UI_SET_BACKLIGHT_S,-10);
 setting(UI_SET_BATTERY_SAVER,1); setting(UI_SET_AUTO_LOCK_S,30);
 backlight_now=0; displayed=0;
 reboot(); brightness_override=0; backlight_now=255; key_light_now=255;
 sm.view.battery=BATT_OK; fixture_idle=0; radio_active_ms=now;
 set_backlight(backlight_wake());
 CHECK(ui_svc_setting_get(UI_SET_BRIGHTNESS)==40 && ui_app_brightness()==40 && displayed==40);
 CHECK(ui_svc_setting_get(UI_SET_BACKLIGHT_S)==-10);
 CHECK(ui_svc_setting_get(UI_SET_BATTERY_SAVER)==1 && ui_st.auto_lock_s==30);
 printf("display callbacks=%u final=%u requested=%u\n",display_writes,displayed,ui_app_brightness());
 printf("fixture checks=%d failures=%d\n",checks,failures);
 return failures!=0;
}
