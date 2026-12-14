// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "operator.c"
int main(int argc, char **argv)
{
 int final_vfo=argc>1 ? atoi(argv[1]) : 0;
 prepare(false,false);
 // Activity starts before a burst with no polling between operator requests.
 rx_signal(0,true); wait_ms(150);
 CHECK(sm.view.state==RS_RX && hw.audio);
 req(RREQ_VFO_SET,146550000);
 req(RREQ_ZONE_POS,1);
 req(RREQ_ZONE_POS,0);
 if(final_vfo) req(RREQ_VFO,1);
 wait_ms(150);
 unsigned expected=final_vfo?146550000:146520000;
 printf("selected=%s expectedHz=%u actualVfo=%d actualChannel=%u viewHz=%u tunerHz=%u incoming=%d audio=%d\n",
 final_vfo?"VFO":"memory1",expected,sm.view.vfo,sm.view.channel_number,sm.view.ch.rx_hz,hw.rx_hz,sm.view.state==RS_RX,hw.audio);
 CHECK(sm.view.vfo==final_vfo);
 CHECK(sm.view.channel_number==(final_vfo?0:1));
 CHECK(sm.view.ch.rx_hz==expected && hw.rx_hz==expected);
 CHECK(sm.view.state==RS_RX && hw.audio);
 CHECK(ui_view()->vfo==final_vfo && ui_view()->ch.rx_hz==expected);
 show("selected-screen");
 rx_signal(200,false); wait_ms(200);
 req(RREQ_PTT,1); wait_ms(100);
 printf("expectedTxHz=%u actualTxHz=%u transmitting=%d\n",expected,hw.tx_hz,sm.view.state==RS_TX);
 CHECK(sm.view.state==RS_TX && hw.tx_hz==expected);
 req(RREQ_PTT,0);
 printf("fixture checks=%d failures=%d\n",checks,failures);
 return failures!=0;
}
