// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// One conventional VFO permit, one valid edit and a later drain.
// The key sink records the requested frequency. The native replay checks the
// board request and real state machine with the simulated modem.
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <assert.h>

typedef struct { uint32_t rx_hz, tx_hz; } channel_t;
typedef struct {
	struct { channel_t ch; bool vfo; int state; } view;
	channel_t vfo_ch;
	bool hotspot, ptt;
	uint32_t air_permit_ms, air_permit_hz;
} radio_sm_t;
enum { RS_IDLE, RS_TX, RS_TX_DENIED, BEEP_TX_PERMIT_SHORT };
typedef struct { int32_t arg; } radio_req_t;
typedef struct { bool (*running)(void); bool (*no_tx)(void); } radio_air_ops_t;
static bool yes(void) { return true; }
static const radio_air_ops_t ops = { yes, NULL };
static const radio_air_ops_t *air_ops(radio_sm_t *sm) { return &ops; }
static bool board_in_band(uint32_t hz, bool tx) { return hz >= 430000000u && hz <= 460000000u; }
static bool permit_before_key(radio_sm_t *sm) { return true; }
static bool permit_busy(void) { return false; }
static void permit_play(radio_sm_t *sm, int tone) {}
static void air_unkeyed(radio_sm_t *sm) {}
static void changed(radio_sm_t *sm) {}
static uint32_t requested;
static void air_key(radio_sm_t *sm, uint32_t now, uint32_t hz) { requested = hz; sm->view.state = RS_TX; }
#include "permit.h"
extern uint32_t nondet_uint(void);
extern bool nondet_bool(void);

int main(void)
{
	radio_sm_t s = {0};
	radio_sm_t *sm = &s;
	uint32_t initial = nondet_uint(), edited = nondet_uint();
	__CPROVER_assume(board_in_band(initial, true) && board_in_band(edited, true));
	bool held = nondet_bool();
	sm->view.vfo = sm->ptt = true;
	sm->view.ch.tx_hz = sm->vfo_ch.tx_hz = initial;
	air_talk(sm, 100, initial);
	assert(!requested && sm->air_permit_ms == 100);
	radio_req_t edit = { (int32_t)edited };
	#include "busy.h"
#ifdef INTERLOCK
	busy = busy || sm->air_permit_ms != 0;
#endif
	vfo_tx_request(sm, &edit, busy);
	sm->ptt = held;
	air_permit_tick(sm, 200);
	assert(requested == (held ? initial : 0u));
	__CPROVER_assert(!requested || sm->view.ch.tx_hz == requested, "key request agrees with current TX selection");
}
