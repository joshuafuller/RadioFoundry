// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include "input/input_engine.h"
#define ui_svc_ram_get test_ram_get
#define ui_svc_ram_set test_ram_set
#define codeplug_listen_list fixture_list
#define main radio_suite_main
#define ui_notify test_notify
// The standalone test in PR 1844 supplies a stub. Always link the real UI here.
#define ui_view test_fixture_view
#include "radioCoreTest.c"
#undef ui_view
#undef codeplug_listen_list
#undef main
#undef ui_svc_ram_get
#undef ui_svc_ram_set
#undef ui_notify
#include "ui/ui_app.h"
#include "ui/ui_nav.h"
#include "ui/ui_screens.h"
#include <stdlib.h>
// List 1 puts both stored groups before the private contact.
bool codeplug_listen_list(uint16_t index,listen_list_t *out)
{
 if (!fixture_list(index,out)) return false;
 if (index==1) { out->contacts[1]=3; out->contacts[2]=2; }
 return true;
}
static char rendered[2048];
int __real_gfx_text(const font_t *,int,int,const char *,color_t);
int __wrap_gfx_text(const font_t *f,int x,int y,const char *s,color_t c)
{
	if (s && *s) snprintf(rendered+strlen(rendered),sizeof rendered-strlen(rendered),"[%s]",s);
	return __real_gfx_text(f,x,y,s,c);
}
#include "hostlink/hostlink.h"
#include "dmr/call/dmr_call.h"
static dmr_call_config_t applied;
void __real_dmr_call_configure(const dmr_call_config_t *);
void __wrap_dmr_call_configure(const dmr_call_config_t *p)
{
	applied=*p;
	__real_dmr_call_configure(p);
}
void gfx_fit_trace(const char *src, const char *out) {}
void gfx_draw_trace(gfx_trace_kind_t kind, int x, int y, int w, int h, const int clip[4], const char *s) {}
void ui_crit_enter(void) {}
void ui_crit_exit(void) {}
uint32_t input_raw_keys(void) { return 0; }
int32_t input_encoder_total(void) { return 0; }
hostlink_mode_t hostlink_mode(void) { return HOSTLINK_IDLE; }
void hostlink_hotspot_exit(void) {}
bool hostlink_request_usb_network(bool network) { return false; }
bool hostlink_network_mode(void) { return false; }
uint16_t codeplug_free_channel(void) { return 3; }
bool codeplug_channel_used(uint16_t n) { return n>=1 && n<=NCH && used[n]; }
bool codeplug_channel_names_each(codeplug_name_fn fn, void *ctx, bool names)
{
	for (int n=1;n<=NCH;n++) if (!fn(n,used[n]?(names?chans[n].name:""):NULL,ctx)) break;
	return true;
}
bool codeplug_zone_name(uint16_t index,char out[CODEPLUG_NAME_LEN+1])
{
	zone_t z;
	if (!codeplug_zone(index,&z)) return false;
	memcpy(out,z.name,CODEPLUG_NAME_LEN+1);
	return true;
}
// Synchronous equivalents of the radio task posts in core/radio/radio_task.c.
void radio_req_channel_step(int8_t dir) { req(RREQ_CH_STEP,dir); }
void radio_req_vfo(bool on) { req(RREQ_VFO,on); }
void radio_req_vfo_step(int8_t dir) { req(RREQ_VFO_STEP,dir); }
void radio_req_vfo_set(uint32_t hz) { req(RREQ_VFO_SET,(int32_t)hz); }
void radio_req_vfo_tx(uint32_t hz) { req(RREQ_VFO_TX,(int32_t)hz); }
void radio_req_power(int8_t dir) { req(RREQ_POWER,dir); }
void radio_req_squelch(int8_t dir) { req(RREQ_SQUELCH,dir); }
void radio_req_bandwidth(radio_bw_t bw) { req(RREQ_BANDWIDTH,bw); }
void radio_req_tone(uint8_t which,subtone_t signal) { req(RREQ_TONE,radio_tone_arg(which,signal)); }
void radio_req_split(uint8_t split) { req(RREQ_SPLIT,split); }
void radio_req_reply_cancel(void) { req(RREQ_REPLY_CANCEL,0); }
enum { K_GREEN, K_RED, K_UP, K_DOWN, K_LEFT, K_RIGHT, K_STAR, K_HASH, K_0, K_9 = K_0 + 9, K_SK1, K_SK2, K_SK3,
       K_FN1, K_FN2, K_PTT, K_P1, K_P2 };

static const keymap_entry_t map_k[] = {	// DM-1701 (7.1)
	{ K_GREEN, ACT_SELECT, ACT_SELECT, false, false, 0 }, { K_RED, ACT_BACK, ACT_BACK, false, false, 0 },
	{ K_UP, ACT_NAV_UP, ACT_NAV_UP, false, true, 0 }, { K_DOWN, ACT_NAV_DOWN, ACT_NAV_DOWN, false, true, 0 },
	{ K_STAR, ACT_QUICK, ACT_QUICK, false, false, 0 }, { K_HASH, ACT_CONTEXT, ACT_CONTEXT, false, false, 0 },
	{ K_0, ACT_DIGIT_0, ACT_DIGIT_0, false, false, 0 }, { K_0 + 1, ACT_DIGIT_1, ACT_DIGIT_1, false, false, 0 },
	{ K_0 + 2, ACT_DIGIT_2, ACT_DIGIT_2, false, false, 0 }, { K_0 + 3, ACT_DIGIT_3, ACT_DIGIT_3, false, false, 0 },
	{ K_0 + 4, ACT_DIGIT_4, ACT_DIGIT_4, false, false, 0 }, { K_0 + 5, ACT_DIGIT_5, ACT_DIGIT_5, false, false, 0 },
	{ K_0 + 6, ACT_DIGIT_6, ACT_DIGIT_6, false, false, 0 }, { K_0 + 7, ACT_DIGIT_7, ACT_DIGIT_7, false, false, 0 },
	{ K_0 + 8, ACT_DIGIT_8, ACT_DIGIT_8, false, false, 0 }, { K_0 + 9, ACT_DIGIT_9, ACT_DIGIT_9, false, false, 0 },
	{ K_SK1, ACT_MONITOR, ACT_MONITOR, true, false, 0 }, { K_SK2, ACT_AB, ACT_USER_2, false, false, 0 },
	{ K_SK3, ACT_USER_3, ACT_EMERGENCY, false, false, 0 }, { K_FN1, ACT_USER_1, ACT_USER_1, false, false, 0 },
	{ K_FN2, ACT_USER_4, ACT_USER_4, false, false, 0 }, { K_PTT, ACT_PTT, ACT_PTT, true, false, 0 },
};
static const keymap_entry_t map_m[] = {	// GD-77 (7.3)
	{ K_GREEN, ACT_SELECT, ACT_SELECT, false, false, 0 }, { K_RED, ACT_BACK, ACT_BACK, false, false, 0 },
	{ K_UP, ACT_NAV_UP, ACT_NAV_UP, false, true, 0 }, { K_DOWN, ACT_NAV_DOWN, ACT_NAV_DOWN, false, true, 0 },
	{ K_LEFT, ACT_NAV_LEFT, ACT_NAV_LEFT, false, true, 0 }, { K_RIGHT, ACT_NAV_RIGHT, ACT_NAV_RIGHT, false, true, 0 },
	{ K_STAR, ACT_QUICK, ACT_QUICK, false, false, 0 }, { K_HASH, ACT_CONTEXT, ACT_CONTEXT, false, false, 0 },
	{ K_0, ACT_DIGIT_0, ACT_DIGIT_0, false, false, 0 }, { K_0 + 1, ACT_DIGIT_1, ACT_DIGIT_1, false, false, 0 },
	{ K_0 + 2, ACT_DIGIT_2, ACT_DIGIT_2, false, false, 0 }, { K_0 + 3, ACT_DIGIT_3, ACT_DIGIT_3, false, false, 0 },
	{ K_0 + 4, ACT_DIGIT_4, ACT_DIGIT_4, false, false, 0 }, { K_0 + 5, ACT_DIGIT_5, ACT_DIGIT_5, false, false, 0 },
	{ K_0 + 6, ACT_DIGIT_6, ACT_DIGIT_6, false, false, 0 }, { K_0 + 7, ACT_DIGIT_7, ACT_DIGIT_7, false, false, 0 },
	{ K_0 + 8, ACT_DIGIT_8, ACT_DIGIT_8, false, false, 0 }, { K_0 + 9, ACT_DIGIT_9, ACT_DIGIT_9, false, false, 0 },
	{ K_SK1, ACT_MONITOR, ACT_MONITOR, true, false, 0 }, { K_SK2, ACT_AB, ACT_USER_2, false, false, 0 },
	{ K_SK3, ACT_USER_3, ACT_USER_3, false, false, 0 }, { K_PTT, ACT_PTT, ACT_PTT, true, false, 0 },
};
#define LEN(x) (sizeof(x)/sizeof((x)[0]))
static hal_display_t lcd = {.width=160,.height=120,.bpp=16};
static radio_view_t snapshot;
static input_engine_t engine;
static ui_app_status_t screen;
static int presses, holds, repeats, written, at_hold, selected_hold;
bool __real_codeplug_set_channel(uint16_t number,const channel_t *ch);
bool __wrap_codeplug_set_channel(uint16_t number,const channel_t *ch)
{
	written=number;
	return __real_codeplug_set_channel(number,ch);
}
// The stock radio fixture links an empty name reader for a tag-copy test. Read actual fixture names here.
bool __wrap_codeplug_channel_name(uint16_t number,char out[CODEPLUG_NAME_LEN+1])
{
	channel_t c;
	if (!codeplug_channel(number,&c)) return false;
	memcpy(out,c.name,CODEPLUG_NAME_LEN+1);
	return true;
}
static void draw(void)
{
	rendered[0]=0;
	ui_app_draw();
	ui_app_status(&screen);
}
static void tick(void)
{
	radio_get_view(&snapshot);
	radio_view_for_screen(&snapshot);
	ui_app_tick(&snapshot,now);
}
static void wait_ms(unsigned ms)
{
	for (unsigned t=0;t<ms;t+=10) {
		run(10);
		if (now%50==0) tick();
	}
	tick();
	draw();
}
static void show(const char *when)
{
	printf("%s screen=%s depth=%d focus=%u label='%s' toast='%s' display=%s\n",when,screen.screen,
		screen.depth,screen.focus,ui_app_focus_label(),screen.toast,rendered);
}
static void logical(uint8_t a,uint8_t g)
{
	input_event_t ev={a,g,0};
	radio_get_view(&snapshot);
	radio_view_for_screen(&snapshot);
	ui_app_set_view(&snapshot);
	ui_app_key(&ev);
	wait_ms(100);
}
static void received(const input_event_t *e,void *ctx)
{
	presses+=e->gesture==GESTURE_PRESS;
	holds+=e->gesture==GESTURE_LONG;
	repeats+=e->gesture==GESTURE_REPEAT;
	radio_get_view(&snapshot);
	radio_view_for_screen(&snapshot);
	ui_app_set_view(&snapshot);
	if (e->gesture==GESTURE_LONG && e->action==ACT_SELECT) {
		at_hold=sm.view.channel_number;
		selected_hold=ui_view()->channel_number;
	}
	ui_app_key(e);
}
static void button(int bit,int ms)
{
	for (int i=0;i<ms+100;i+=INPUT_SCAN_MS) {
		run(INPUT_SCAN_MS);
		input_engine_step(&engine,i<ms?1u<<bit:0,0,now,received,NULL);
		if (now%50==0) tick();
	}
	tick();
	draw();
}
static void setting(uint8_t id,int v)
{
	CHECK(ui_svc_setting_set(id,v));
	ui_apply_setting(id,v);
	ui_svc_apply(id,v);
}
static void display_init(void)
{
	CHECK(gfx_init(&lcd));
	ui_layout_init();
	ui_app_init();
	input_engine_init(&engine,board.keymap,board.keymap_len,now);
	input_engine_set_timing(&engine,600,120);
	input_engine_step(&engine,0,0,now,received,NULL);
	wait_ms(200);
}
static void prepare(bool m,bool dmr)
{
	board.display=&lcd;
	board.keymap=m?map_m:map_k;
	board.keymap_len=m?LEN(map_m):LEN(map_k);
	if (m) { lcd.width=128; lcd.height=64; lcd.bpp=1; }
	board.side_key_count=board.home_key_count=0;
	setup_codeplug();
	codec_present=true;
	sim_flash_create(0x40000u,&reset_map);
	CHECK(storage_init());
	start();
	if (dmr) req(RREQ_ZONE_POS,3);
	run(100);
	display_init();
}
static void timeout_case(bool fm,int initial,int target,int override,bool reload)
{
	prepare(false,!fm);
	int n=fm?1:4;
	if (initial!=180 || override) {
		chans[n].tot_s=override;
		setting(UI_SET_TOT_S,initial);
		req(RREQ_ZONE_POS,1);
		req(RREQ_ZONE_POS,n-1);
		wait_ms(200);
	}
	int before=fm?sm.view.tot_s:applied.tot_s;
	setting(UI_SET_TOT_S,target);
	wait_ms(200);
	if (reload) {
		req(RREQ_ZONE_POS,1);
		req(RREQ_ZONE_POS,n-1);
		wait_ms(200);
	}
	int expected=override?override:target;
	int cfg=fm?sm.view.tot_s:applied.tot_s;
	printf("mode=%s initial=%d channelOverride=%d reload=%d selected=%d view=%u applied=%d expected=%d\n",
		fm?"FM":"DMR",before,override,reload,ui_svc_setting_get(UI_SET_TOT_S),sm.view.tot_s,cfg,expected);
	CHECK(sm.view.channel_number==n && ui_svc_setting_get(UI_SET_TOT_S)==target);
	req(RREQ_PTT,1);
	run(500);
	CHECK(sm.view.state==RS_TX);
	int elapsed=500;
	for (;elapsed<182000 && sm.view.state==RS_TX;elapsed+=50) run(50);
	printf("PTT elapsed_ms=%d stillTx=%d timeout=%d\n",elapsed,sm.view.state==RS_TX,
		sm.view.state==RS_TX_DENIED && sm.view.tx_deny==TXDENY_TIMEOUT);
	req(RREQ_PTT,0);
	run(600);
}
// Each character drives a gesture, a fixture event or a checkpoint. Every scenario starts in a new process.
static void reboot(void)
{
	CHECK(settings_flush());
	CHECK(storage_init());
	CHECK(settings_init()==SETTINGS_LOADED);
	boot();
	run(150);
	display_init();
}
static void checkpoint(int step)
{
	// Replace non-ASCII glyphs from the embedded font in the diagnostic transcript.
	for (unsigned char *p=(unsigned char *)rendered;*p;p++) if (*p>=128) *p='~';
	printf("step=%d ",step);
	show("view");
	printf("STATE played=%d other=%d ",sm.view.dmr.state==RDMR_RX,sm.view.dmr.state==RDMR_RX_OTHER);
	printf("writeCh=%d tunedHold=%d uiHold=%d contact1=%d power1=%d power4=%d ",written,
		at_hold,selected_hold,chans[1].contact,chans[1].power,chans[4].power);
	printf("ch=%d pos=%d zone=%d vfo=%d hz=%u tx=%d rx=%d power=%d uiPower=%d txPower=%d "
		"tg=%u private=%d manual=%d saved=%d writes=%d dst=%u on=%d sel=%d at=%d uisel=%d "
		"a=%d b=%d bvfo=%d bHz=%u rxSide=%d talkback=%d "
		"def=%d latch=%d monitor=%d filter=%d bright=%d backlight=%d voice=%d tot=%d applied=%d "
		"press=%d hold=%d repeat=%d\n",
		sm.view.channel_number,sm.view.zone_pos,sm.view.zone_index,sm.view.vfo,sm.view.ch.rx_hz,
		sm.view.state==RS_TX,sm.view.state==RS_RX,sm.view.power,ui_view()->power,hw.tx_power,
		sm.view.dmr.target_id,sm.view.dmr.target_private,sm.view.dmr.target_manual,chans[4].contact,cp_writes,
		sm.view.dmr.call.dst,sm.view.scan==SCAN_DUAL,sm.dual_sel,sm.dual_at,ui_st.dual.sel,
		ui_st.dual.pane[0].number,ui_st.dual.pane[1].number,ui_st.dual.pane[1].vfo,
		ui_st.dual.pane[1].rx_hz,ui_st.dual.rx,ui_st.dual.talk_back,
		ui_svc_setting_get(UI_SET_HEAR_ALL_DEFAULT),sm.view.dmr.hear_all_latch,
		sm.view.dmr.hear_all,applied.listen.hear_all,
		ui_svc_setting_get(UI_SET_BRIGHTNESS),ui_app_brightness(),ui_svc_setting_get(UI_SET_VOICE_PROMPTS),
		ui_svc_setting_get(UI_SET_TOT_S),applied.tot_s,presses,holds,repeats);
}
static void scenario(bool m,bool dmr,const char *s)
{
	prepare(m,dmr);
	int step=0;
	for (;*s;s++) {
		switch (*s) {
		case '.': checkpoint(++step); break;
		case 'o': button(K_GREEN,80); break;
		case 'O': button(K_GREEN,800); break;
		case 'j': button(K_GREEN,10); break;
		case 'k': button(K_GREEN,20); break;
		case 'e': button(K_GREEN,600); break;
		case 'E': button(K_GREEN,610); break;
		case 'u': button(K_UP,80); break;
		case 'U': button(K_UP,880); break;
		case 'd': button(K_DOWN,80); break;
		case 'b': button(K_RED,80); break;
		case 'B': button(K_RED,800); break;
		case '#': button(K_HASH,80); break;
		case 'H': button(K_HASH,820); break;
		case '*': button(K_STAR,80); break;
		case '0' ... '9': button(K_0+*s-'0',80); break;
		case 'T': setting(UI_SET_UPDOWN_HOME,2); wait_ms(100); break;
		case 'A': button(K_SK2,80); break;
		case 'V': logical(ACT_VFO_TOGGLE,GESTURE_PRESS); break;
		case '+': logical(ACT_ZONE_UP,GESTURE_PRESS); break;
		case '-': logical(ACT_ZONE_DOWN,GESTURE_PRESS); break;
		case '=': logical(ACT_HOME_ZONE,GESTURE_PRESS); break;
		case 'm': setting(UI_SET_HEAR_ALL_DEFAULT,1); wait_ms(200); break;
		case 'X': req(RREQ_ZONE_POS,0); wait_ms(200); break;
		case 'Y': req(RREQ_ZONE_POS,3); wait_ms(200); break;
		case 'r': reboot(); break;
		case 's': storage_job_poll(); wait_ms(200); break;
		case 'w': wait_ms(2500); break;
		case 'P': req(RREQ_PTT,1); logical(ACT_PTT,GESTURE_DOWN); wait_ms(400); break;
		case 'p': req(RREQ_PTT,0); logical(ACT_PTT,GESTURE_UP); wait_ms(700); break;
		case 'C': hear_call(true,201,9991234,2,1,false); tick(); draw(); break;
		case 'J': hear_call(true,888,9991234,2,1,false); tick(); draw(); break;
		case 'Z': {
			// A occupies the first row of Local. B is initially in Two.
			zones[0].channels[0]=4; zones[0].channels[1]=1; zones[0].count=2;
			req(RREQ_ZONE,1); req(RREQ_ZONE,0); wait_ms(200);
			const ui_dual_ref_t pair[2]={{false,0,0},{false,1,0}};
			CHECK(ui_svc_dual(pair,1)); wait_ms(900); break;
		}
		case 'I': {
			// Two neighboring DMR positions for * 7 then A/B, with no service shortcut.
			chans[1]=chans[4];
			chans[1].rx_hz=chans[1].tx_hz=439500000;
			strcpy(chans[1].name,"DMR A");
			zones[0].channels[1]=4; zones[0].count=2;
			req(RREQ_ZONE,1); req(RREQ_ZONE,0); wait_ms(200); break;
		}
		case 'D': {
			// Two DMR channels with different frequencies, each initially on TG 201.
			chans[1]=chans[4];
			chans[1].rx_hz=chans[1].tx_hz=439500000;
			strcpy(chans[1].name,"DMR A");
			const ui_dual_ref_t pair[2]={{false,0,0},{false,0,3}};
			CHECK(ui_svc_dual(pair,1)); wait_ms(600); break;
		}
		case 't': wait_ms(50); break;
		case 'f': {
			const ui_dual_ref_t pair[2]={{false,0,0},{false,0,3}};
			CHECK(ui_svc_dual(pair,1)); wait_ms(600); break;
		}
		case 'F': {
			// A is FM, B is DMR. Stop the receiver on A with an FM signal.
			const ui_dual_ref_t pair[2]={{false,0,0},{false,0,3}};
			CHECK(ui_svc_dual(pair,1)); wait_ms(600);
			for (int i=0;i<400 && sm.dual_at!=0;i++) run(5);
			rx_signal(0,true); wait_ms(300); break;
		}
		default: fprintf(stderr,"Unknown gesture %c\n",*s); exit(2);
		}
	}
}
// Two DMR memories, each with TG 201 and fixture power 2. Drive the real request handlers.
static const ui_dual_ref_t two[2] = { { false, 0, 0 }, { false, 0, 3 } };

static void pair_init(void)
{
	prepare(false, true);
	chans[1] = chans[4];
	chans[1].rx_hz = chans[1].tx_hz = 439500000;
	strcpy(chans[1].name, "DMR A");
	req(RREQ_ZONE_POS, 0);
	run(100);
	CHECK(sm.view.channel_number == 1 && sm.view.dmr.target_id == 201);
}

static void await_side(int side)
{
	for (int i = 0; i < 500 && sm.dual_at != side; ++i)
		run(5);
	CHECK(sm.view.scan == SCAN_DUAL && sm.dual_at == side);
	CHECK(sm.view.channel_number == (side ? 4 : 1));
}

static void probe_call(void)
{
	req(RREQ_PTT, 1);
	run(500);
	CHECK(sm.view.state == RS_TX);
	printf("txCh=%d dst=%u txPower=%d\n", sm.view.channel_number, sm.view.dmr.call.dst, hw.tx_power);
	req(RREQ_PTT, 0);
	run(700);
}

static void end_watch(int side, int debug, int mon)
{
	pair_init();
	if (mon)
		req(RREQ_DMR_HEAR_ALL, 1);
	CHECK(ui_svc_dual(two, 1));
	await_side(1);
	CHECK(!sm.view.dmr.hear_all && sm.view.power == 2);
	if (!mon) {
		req(RREQ_POWER, 1);
		CHECK(ui_svc_talk_to(9, false, UI_TALK_TEMPORARY));
		CHECK(sm.view.dmr.target_id == 9 && sm.view.power == 0);
	}
	// Visit both sides before accepting the stop to exercise save and restore on a hop.
	await_side(0);
	CHECK(sm.view.dmr.hear_all == mon);
	await_side(side);
	CHECK(sm.dual_sel == 1);
	printf("selected=%d tuned=%d link=%d monitorA=%d\n", sm.dual_sel, sm.dual_at, debug, mon);
	if (debug)
		req(RREQ_SCAN, RSCAN_STOP);
	else
		CHECK(ui_svc_dual(NULL, 0));
	run(250);
	CHECK(sm.view.scan == SCAN_OFF && sm.view.channel_number == 4);
	printf("onB=%d target=%u manual=%d power=%d latch=%d hearing=%d filter=%d writes=%d\n",
	       sm.view.channel_number, sm.view.dmr.target_id, sm.view.dmr.target_manual, sm.view.power,
	       sm.view.dmr.hear_all_latch, sm.view.dmr.hear_all, applied.listen.hear_all, cp_writes);
	if (mon) {
		hear_call(true, 888, 9991234, 2, 1, false);
		printf("played=%d other=%d callerTG=%u\n", sm.view.dmr.state == RDMR_RX,
		       sm.view.dmr.state == RDMR_RX_OTHER, sm.view.dmr.call.dst);
	} else {
		probe_call();
		req(RREQ_ZONE_POS, 0);
		run(150);
		req(RREQ_ZONE_POS, 3);
		run(150);
		printf("revisit=%u restoredPower=%d\n", sm.view.dmr.target_id, sm.view.power);
	}
}

// Force an ordering at the boundary between the UI request and the storage worker.
static void deferred_target(int cross, int late)
{
	pair_init();
	if (cross) {
		CHECK(ui_svc_dual(two, 1));
		await_side(1);
	} else {
		req(RREQ_ZONE_POS, 3);
		run(150);
	}
	CHECK(sm.view.channel_number == 4);
	CHECK(ui_svc_talk_to(9, false, UI_TALK_PERMANENT));
	CHECK(cp_writes == 0 && sm.view.dmr.target_id == 9);
	if (!late) {
		storage_job_poll();
		run(200);
	}
	if (cross) {
		CHECK(ui_svc_dual(two, 0));
		await_side(0);
	}
	CHECK(ui_svc_talk_to(888, false, UI_TALK_TEMPORARY));
	CHECK(sm.view.dmr.target_id == 888);
	printf("queued=4 active=%d newer=%u beforeWrites=%d\n", sm.view.channel_number,
	       sm.view.dmr.target_id, cp_writes);
	if (late) {
		storage_job_poll();
		run(200);
	}
	printf("writeCh=%d contactA=%u contactB=%u writes=%d\n",
	       written, chans[1].contact, chans[4].contact, cp_writes);
	probe_call();
}

int main(int argc,char **argv)
{
	if (argc == 5 && !strcmp(argv[1], "stop"))
		end_watch(atoi(argv[2]), atoi(argv[3]), atoi(argv[4]));
	else if (argc == 4 && !strcmp(argv[1], "queued"))
		deferred_target(atoi(argv[2]), atoi(argv[3]));
	else if (argc==7 && !strcmp(argv[1],"timeout"))
		timeout_case(atoi(argv[2]),atoi(argv[3]),atoi(argv[4]),atoi(argv[5]),atoi(argv[6]));
	else if (argc==4) scenario(argv[1][0]=='M',argv[2][0]=='D',argv[3]);
	else return 2;
	printf("fixture checks=%d failures=%d\n",checks,failures);
	return failures!=0;
}
