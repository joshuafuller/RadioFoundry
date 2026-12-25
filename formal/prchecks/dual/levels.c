// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "operator_fixture.h"
static void verify(const char *phase) {
 tick(); draw();
 int i=sm.dual_at;
 const ui_dual_pane_t *p=&ui_st.dual.pane[i];
 char sq[8]; snprintf(sq,sizeof sq,"SQ%u",sm.view.squelch);
 CHECK(!strcmp(p->power,ui_power_name(sm.view.power,sm.view.ch.tx_hz)));
 CHECK(!strcmp(p->squelch,sq));
 printf("%s selected=%u tuned=%d power=%u pane=%s squelch=%u pane=%s temp=%u render=%s\n",phase,sm.dual_sel,i,sm.view.power,p->power,sm.view.squelch,p->squelch,sm.view.temp,rendered);
}
int main(int argc,char **argv) {
 int mono=argc>1?atoi(argv[1]):0;
 prepare(mono,false);
 chans[4].mode=RADIO_MODE_FM; chans[4].power=2;
 zones[0].channels[1]=4; zones[0].count=2;
 req(RREQ_ZONE,1); req(RREQ_ZONE,0); wait_ms(200);
 button(K_STAR,80); button(K_0+7,80);
 CHECK(ui_st.dual.on);
 for(int k=0;k<12;k++) {wait_ms(50);verify("start");}
 for(int side=0;side<2;side++) {
  ui_dual_select(side); tick();
  req(RREQ_POWER,1); req(RREQ_SQUELCH,side+1); verify("temporary");
  for(int k=0;k<20;k++){wait_ms(50);verify("hop");}
 }
 ui_dual_select(1);tick();
 CHECK(ui_svc_save_channel());storage_job_poll();wait_ms(200);verify("saved");
 CHECK(chans[4].power==0);
 ui_dual_select(0);tick(); req(RREQ_CLEAR_TEMP,0);verify("cleared");
 for(int k=0;k<20;k++){wait_ms(50);verify("post-save-hop");}
 printf("checks=%d failures=%d\n",checks,failures);
 return failures!=0;
}
