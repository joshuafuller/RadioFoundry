// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Use the unchanged input engine, UI, storage worker and radio core from the selected revision.
#include "operator_fixture.h"

static bool deny_b;
static int refused, cleared, request;
bool __real_codeplug_channel(uint16_t, channel_t *);
bool __wrap_codeplug_channel(uint16_t n, channel_t *ch)
{
	if (deny_b && n == 4) {
		refused++;
		return false;
	}
	return __real_codeplug_channel(n, ch);
}

void __real_radio_req_clear_temporary(void);
void __real_radio_req_dmr_target_clear(void);
void __wrap_radio_req_clear_temporary(void)
{
	request++;
	__real_radio_req_clear_temporary();
	cleared = sm.view.channel_number;
}
void __wrap_radio_req_dmr_target_clear(void)
{
	request++;
	__real_radio_req_dmr_target_clear();
	cleared = sm.view.channel_number;
}

static void project(int fault)
{
	radio_get_view(&snapshot);
	radio_view_for_screen(&snapshot);
	// A stale UI sample with neither pane's reference. The radio stays on A.
	if (fault == 2) {
		snapshot.zone_pos = 1;
		snapshot.channel_number = 2;
		snapshot.ch = chans[2];
	}
	deny_b = fault == 1;
	ui_app_set_view(&snapshot);
	deny_b = false;
	printf("selected=%u tuned=%u shown=%u missing=%d shownTemp=%d\n",
	       sm.dual_sel, sm.view.channel_number, ui_view()->channel_number, refused, ui_view()->temporary);
}

static void start_pair(int side)
{
	pair_init();
	wait_ms(600);
	CHECK(ui_svc_dual(two, side));
	tick();
	CHECK(ui_st.dual.on && ui_st.dual.sel == side);
	CHECK(sm.view.scan == SCAN_DUAL && sm.dual_sel == side);
}

static void select_side(int side)
{
	ui_dual_select(side);
	CHECK(sm.dual_sel == side && ui_st.dual.sel == side);
}

static void complete_job(void)
{
	storage_job_poll();
	printf("writes=%d writeCh=%d contactA=%u contactB=%u powerA=%u powerB=%u requests=%d cleared=%d "
	       "instant=%u instantPower=%d instantTarget=%u\n", cp_writes, written, chans[1].contact, chans[4].contact,
	       chans[1].power, chans[4].power, request, cleared, sm.view.channel_number, sm.view.power,
	       sm.view.dmr.target_id);
	run(100);
	printf("reloaded=%u reloadPower=%d reloadTarget=%u\n", sm.view.channel_number, sm.view.power,
	       sm.view.dmr.target_id);
	for (int i=0; i<2; ++i) {
		await_side(i);
		printf("live%d=%u power%d=%u temp%d=%u target%d=%u\n",i,sm.view.channel_number,i,sm.view.power,
		       i,sm.view.temporary,i,sm.view.dmr.target_id);
	}
}

// Post a whole channel while B is selected. Give each side a temporary power different from its stored value.
static void editor(int owner, int at, int change)
{
	start_pair(0);
	req(RREQ_POWER, 1);
	CHECK(sm.view.channel_number == 1 && sm.view.power == 0);
	select_side(1);
	req(RREQ_POWER, 1);
	CHECK(sm.view.channel_number == 4 && sm.view.power == 0);
	tick();
	await_side(at);
	project(0);
	CHECK(sm.dual_sel == 1 && ui_view()->channel_number == 4 && ui_view()->temporary);
	int num = owner ? 4 : 1;
	channel_t edit = chans[num];
	edit.power = 1;
	CHECK(ui_svc_write_channel(num, &edit, num));
	CHECK(cp_writes == 0);
	if (change == 1)
		select_side(0);
	if (change == 2)
		await_side(!at);
	printf("workerCh=%d\n", sm.view.channel_number);
	complete_job();
}

// The changed selection has its own temporary choice when the first write completes.
static void change_side(int target, int late)
{
	start_pair(1);
	await_side(1);
	req(RREQ_POWER, 1);
	project(0);
	CHECK(target ? ui_svc_talk_to(9,false,UI_TALK_PERMANENT) : ui_svc_save_channel());
	CHECK(cp_writes == 0);
	if (!late) {
		storage_job_poll();
		run(100);
	}
	select_side(0);
	if (target)
		CHECK(ui_svc_talk_to(888,false,UI_TALK_TEMPORARY));
	else
		req(RREQ_POWER,1);
	CHECK(sm.view.channel_number == 1);
	printf("newPower=%d newTarget=%u\n", sm.view.power, sm.view.dmr.target_id);
	complete_job();
}

// Start on A. Select B before it has ever been sampled. Only the UI read is allowed to fail.
static void fallback(int fault, int target)
{
	start_pair(0);
	await_side(0);
	req(RREQ_POWER, 1);
	tick();
	select_side(1);
	CHECK(sm.dual_at == 0);
	project(fault);
	CHECK(sm.dual_sel == 1 && sm.view.channel_number == 1);
	bool ok = target ? ui_svc_talk_to(9,false,UI_TALK_PERMANENT) : ui_svc_save_channel();
	printf("accepted=%d\n", ok);
	CHECK(cp_writes == 0);
	complete_job();
}

// Insert one radio time step at the UI/storage boundary. Neither the published
// view nor the state machine is edited. The normal radio schedule chooses the hop.
static int gap_ms = -1, handoffs;
bool __real_ui_svc_save_talk_target(uint32_t, bool);
bool __wrap_ui_svc_save_talk_target(uint32_t id, bool priv)
{
	if (gap_ms >= 0) {
		handoffs++;
		printf("selected=%d tuned=%d shown=%d tick=%u ", sm.dual_sel, sm.view.channel_number,
		       ui_view()->channel_number, now);
		run(gap_ms);
		printf("atSubmit=%d after=%u\n", sm.view.channel_number, now);
	}
	return __real_ui_svc_save_talk_target(id, priv);
}

static void sample(int mono, int phase_ms, int gap)
{
	scenario(mono, true, "I*7AHd");
	run(phase_ms);
	gap_ms = gap;
	button(K_GREEN, 800);
	CHECK(handoffs == 1 && selected_hold == 4 && sm.dual_sel == 1 && cp_writes == 0);
	complete_job();
}

// The same keys and delays. Only the order of the storage poll changes.
static void keys(int mono, int late)
{
	scenario(mono, true, late ? "TI*7A.HdO.Auu.s.P." : "TI*7A.HdOs.Auu.P.");
	CHECK(sm.view.state == RS_TX && sm.view.channel_number == 1 && sim.air_count > 0);
	CHECK(cp_writes == 1 && written == 4 && chans[4].contact == 3 && chans[1].contact == 1);
	dmr_lc_t start = {0}, end = {0};
	if (sim.air_count > 0)
		air_lc(0, &start);
	req(RREQ_PTT, 0);
	logical(ACT_PTT, GESTURE_UP);
	wait_ms(900);
	if (sim.air_count > 0) {
		CHECK(sim.air[sim.air_count - 1].kind == DMR_BURST_TERMINATOR_LC);
		air_lc(sim.air_count - 1, &end);
	}
	printf("first=%u unit=%u last=%u lastUnit=%u\n", start.dst, start.flco == DMR_FLCO_UNIT_VOICE,
	       end.dst, end.flco == DMR_FLCO_UNIT_VOICE);
	CHECK(start.dst == end.dst && start.flco == end.flco);
}

int main(int argc, char **argv)
{
	if (argc != 5)
		return 2;
	int a=atoi(argv[2]), b=atoi(argv[3]), c=atoi(argv[4]);
	if (!strcmp(argv[1],"editor"))
		editor(a,b,c);
	else if (!strcmp(argv[1],"switch"))
		change_side(a,b);
	else if (!strcmp(argv[1],"fallback"))
		fallback(a,b);
	else if (!strcmp(argv[1],"keys"))
		keys(a,b);
	else if (!strcmp(argv[1],"sample"))
		sample(a,b,c);
	else return 2;
	printf("fixture checks=%d failures=%d\n",checks,failures);
	return failures != 0;
}
