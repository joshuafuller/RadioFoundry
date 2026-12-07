// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Build from the repository root:
// cc -std=gnu99 -Wall -Wextra -Wno-unused-parameter -Icore -Idrivers -Itests/host/out/gen '-D__attribute__(x)=' -o build/formal/t3_stun_pending_access formal/probes/t3_stun_pending_access.c core/dmr/trunk/t3_ms.c core/dmr/trunk/t3_pdu.c core/dmr/trunk/t3_sys.c core/dmr/trunk/t3_plan.c core/dmr/call/dmr_lc.c core/dmr/fec/dmrCach.c core/dmr/fec/dmrFec.c core/dmr/fec/dmrSoftComb.c core/fec/rx_seen.c && build/formal/t3_stun_pending_access

#include <stdio.h>
#include <string.h>

#include "dmr/trunk/t3_ms.h"

#define OWN 2345678u
#define PEER 4321u
#define CC 1u
#define TSCC_LCN 154u
#define RX(lcn) (450000000u + ((uint32_t)(lcn) - 1u) * 12500u)

static uint32_t now = 1000;
static t3_aloha_t aloha;
static unsigned stun_acks;
static unsigned status_requests;

static void poll_all(t3_ms_t *ms)
{
	t3_act_t a;
	while (t3_ms_poll(ms, now, &a)) {
		if (a.type != T3_ACT_SEND || a.udt) {
			continue;
		}
		t3_csbk_t p;
		if (!t3_csbk_parse(a.burst, &p)) {
			continue;
		}
		stun_acks += p.op == T3_OP_C_ACKU && p.u.ack.dst == T3_ID_STUNI;
		status_requests += p.op == T3_OP_C_RAND && p.u.rand.kind == T3_SK_STATUS;
	}
}

static void receive(t3_ms_t *ms, const t3_csbk_t *p)
{
	uint8_t burst[T3_CSBK_BYTES];
	(void)t3_csbk_build(p, T3_CRC_MASK_CSBK, burst);
	t3_ms_rx(ms, now, 1, T3_DT_CSBK, CC, burst);
	poll_all(ms);
}

static void frame(t3_ms_t *ms)
{
	now += 30;
	t3_ms_slot(ms, now, 1, true, false);
	poll_all(ms);
	t3_csbk_t a = { .lb = true, .op = T3_OP_C_ALOHA, .u.aloha = aloha };
	receive(ms, &a);
	now += 30;
	t3_ms_slot(ms, now, 2, true, false);
	poll_all(ms);
}

int main(void)
{
	t3_syscode_t sys = { T3_MODEL_LARGE, 12, 5, T3_PAR_AB };
	t3_cfg_t cfg;
	memset(&cfg, 0, sizeof(cfg));
	cfg.own_id = OWN;
	cfg.auth = (t3_auth_t){ .model = T3_MODEL_LARGE, .net = 12, .category = T3_PAR_A };
	cfg.dmrla = 3;
	cfg.plan.fixed = (t3_fixed_plan_t){ 455000000u, 1, 3, false, 5000000u };
	cfg.ctrl[0] = (t3_chan_t){ .lcn = TSCC_LCN, .rx_hz = RX(TSCC_LCN),
		.tx_hz = RX(TSCC_LCN) + 5000000u, .cc = T3_CC_ANY };
	cfg.nctrl = 1;
	cfg.opts = T3_OPT_STUN;
	cfg.seed = 12345;
	aloha = (t3_aloha_t){ .syscode = t3_syscode_join(&sys), .nrand_wait = 6, .backoff = 1, .version = 2 };

	t3_ms_t ms;
	t3_ms_start(&ms, &cfg, now);
	poll_all(&ms);
	for (unsigned i = 0; i < 3; i++) {
		frame(&ms);
	}
	if (ms.state != T3_CAMPED || !t3_ms_status(&ms, now, PEER, false, 7)) {
		puts("SETUP failed");
		return 2;
	}

	t3_csbk_t stun = { .lb = true, .op = T3_OP_C_AHOY };
	stun.u.ahoy.kind = T3_SK_SUPPLEMENTARY;
	stun.u.ahoy.dst = OWN;
	stun.u.ahoy.src = T3_ID_STUNI;
	receive(&ms, &stun);
	for (unsigned i = 0; i < 20 && status_requests == 0; i++) {
		frame(&ms);
	}

	printf("PROBE stun-pending-access: stunned=%u stun_ack=%u user_status_after_stun=%u\n",
	       ms.stunned, stun_acks, status_requests);
	if (ms.stunned && stun_acks == 1 && status_requests != 0) {
		puts("FAIL: stunned MS transmitted a pending user service request");
		return 1;
	}
	return 0;
}
