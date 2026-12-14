// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "operator.c"

static void one(int global, int noeco, int shown, int expected)
{
 prepare(false,false);
 fake_radio.rx_sleep=save_rx_sleep;
 chans[1].no_eco=noeco;
 req(RREQ_ZONE_POS,1); req(RREQ_ZONE_POS,0); run(100);
 setting(UI_SET_BATTERY_SAVER,global);
 ui_push(SCR_CHANNEL,1);
 const ui_scr_def_t *def=ui_scr[SCR_CHANNEL];
 int found=0;
 for (unsigned i=0;i<def->count();i++) {
  ui_item_t item={0}; def->item(i,&item);
  if (!strcmp(item.label,"Battery saver")) {
   printf("global=%d noEco=%d channelRow=%s expectedRuntime=%d\n",global,noeco,item.value,expected);
   CHECK(!strcmp(item.value,shown?"On":"Off")); found++;
  }
 }
 CHECK(found==1);
 save_sleeps=0; save_asleep_hw=false; save_awake_ms=now;
 save_air(13000,120,false);
 CHECK((save_sleeps>0)==expected);
 CHECK(settings_flush());
 CHECK(storage_init()); CHECK(settings_init()==SETTINGS_LOADED);
 boot(); run(150);
 radio_settings_t rs; radio_get_settings(&rs);
 CHECK((rs.rx_save!=0)==global);
 CHECK(sm.view.ch.no_eco==noeco);
 save_sleeps=0; save_asleep_hw=false; save_awake_ms=now;
 save_air(13000,120,false);
 CHECK((save_sleeps>0)==expected);
 printf("restart global=%d noEco=%d slept=%d\n",rs.rx_save!=0,sm.view.ch.no_eco,save_sleeps>0);
}
int main(int argc,char **argv)
{
 if(argc!=5) return 2;
 one(atoi(argv[1]),atoi(argv[2]),atoi(argv[3]),atoi(argv[4]));
 printf("checks=%d failures=%d\n",checks,failures);
 return failures!=0;
}
