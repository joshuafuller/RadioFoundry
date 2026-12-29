// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Copyright (c) 2026 Joshua Fuller
// Bounded property at the call-selection boundary. No codec, driver or RF model.
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include <assert.h>
#define CONFIG_DMR_TRUNK 0
#define CONFIG_SFR 0
#define DMR_RX_TRACE 0
#define MODEM_CACH_TICKS 0
#define TR_WHAT(x) ((void)0)
enum { DMR_BURST_VOICE=1, DMR_SYNC_NONE=0, DMR_SYNC_BS=1, DMR_SYNC_TS1, DMR_SYNC_TS2, DMR_SYNC_MS };
enum { TX_NONE, RXC_PLAY };
typedef struct { unsigned kind,voice_index,sync,cc,ts; bool crc_ok; uint8_t lc[9]; } dmr_burst_t;
static struct {
 struct {
   unsigned fade_ms,ts; bool sfr_user,rmo;
   struct { bool any_cc,both_ts; } listen;
 } cfg;
 struct { unsigned rx_cc; } view;
 unsigned tx,rx,call_ts,pi_pending_ts,le_ts,le_last_index;
 uint32_t now,slots_ms,tx_end_ms,term_ms,pi_pending_ms,last_call_end_ms,le_last_ms,le_burst_slot;
 bool slots_seen,pi_pending,tx_end_seen,rx_cut,call_end_seen,term_seen,rx_cc_known,rx_left;
 bool le_active,le_pair,le_held,rx_presumed,have_index;
 uint8_t call_lc[9],term_lc[9];
 dmr_burst_t le_burst;
} s;
static struct { unsigned rx_term_dropped; } stats;
static int emitted;
static uint8_t selected[9];
static void le_reset(void) { s.le_active=s.le_pair=s.le_held=false; }
static void rx_lc(const uint8_t *lc,const dmr_burst_t *b,bool late,uint32_t now) {
 assert(late); ++emitted; memcpy(selected,lc,9);
}
static void rx_play(const dmr_burst_t *b,uint32_t n,uint32_t slot) { assert(0); }
static bool dmr_lc_is_voice(const uint8_t *lc) { assert(0); return false; } // both bursts lack LC
#include "selection.inc"
static unsigned choose(void) { unsigned value; __CPROVER_havoc_object(&value); return value; }
static bool flag(void) { return choose()!=0; }
int main(void) {
 const uint32_t previous=choose(), current=choose(), elapsed_a=choose(), base=choose();
 __CPROVER_assume(previous>0 && previous<0xffffff && current>0 && current<0xffffff);
 __CPROVER_assume(elapsed_a<=3000);
 bool terminated=flag();
 s.call_end_seen=s.rx_cut=s.rx_cc_known=true;
 s.call_ts=s.cfg.ts=s.view.rx_cc=1;
 s.call_lc[3]=previous>>16; s.call_lc[4]=previous>>8; s.call_lc[5]=previous;
 s.call_lc[7]=3; s.call_lc[8]=233;
 memcpy(s.term_lc,s.call_lc,9); s.term_seen=terminated;
 s.term_ms=s.last_call_end_ms=base;
 dmr_burst_t b={.kind=DMR_BURST_VOICE,.crc_ok=true,.cc=1,.ts=1,.sync=DMR_SYNC_MS};
 s.now=base+elapsed_a;
 rx_late_entry(&b,false,s.now,10);
 assert(!emitted);
 b.voice_index=1; b.sync=DMR_SYNC_NONE;
 s.now+=VOICE_PERIOD_MS;
 rx_late_entry(&b,false,s.now,12);
 // No term and B within the resume window selects the prior call, otherwise no call.
 assert(emitted==(!terminated && elapsed_a+VOICE_PERIOD_MS<DMR_CALL_RESUME_MS));
 if (emitted) {
  uint32_t dst=((uint32_t)selected[3]<<16)|((uint32_t)selected[4]<<8)|selected[5];
  assert(s.rx_presumed && dst==previous);
  assert(!(current==101 && previous!=96 && dst==96));
  assert(!(current==216 && previous!=200 && dst==200));
 }
#ifdef WITNESS
 __CPROVER_assume(previous==96 && current==101 && !terminated && elapsed_a==1100);
 __CPROVER_assert(!emitted || selected[5]==current, "previous group 96 is selected before current group 101 is known");
#endif
}
