// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include "pa_gate.h"
#include "radio/apc_ramp.h"

unsigned nondet_unsigned(void);
bool nondet_bool(void);

static bool valid(pa_gate_state_t g)
{
    if (g.ph > PA_TAIL || g.ramp > 40) return false;
    if (g.ph == PA_IDLE || g.ph == PA_TAIL) return g.ramp == 0;
    if (g.ph == PA_UP) return g.ramp == 40;
    if (g.ph == PA_RAMP_UP || g.ph == PA_RAMP_DOWN)
        return g.ramp > 0 && g.ramp < 40;
    return true;
}

// A one-step inductive proof: valid covers every arm state and is closed under
// either event, including repeats, interrupted ramps, and a late timer.
void proof_transition(void)
{
    pa_gate_state_t g = { nondet_unsigned(), nondet_unsigned() };
    __CPROVER_assume(valid(g));
    pa_gate_state_t before = g;
    bool keyed = nondet_bool(), level = nondet_bool(), timer = nondet_bool();
    pa_step_t s = timer ? pa_gate_timer(&g, keyed) : pa_gate_edge(&g, keyed, level);
    assert(valid(g));
    assert(s.act <= PA_GATE_OFF);
    if (!keyed) {
        assert(g.ph == PA_IDLE && g.ramp == 0);
        assert(s.act == PA_GATE_OFF && s.timer_us == 0);
    }
    if (s.act == PA_GATE_RAMP) {
        assert(keyed && s.ramp > 0 && s.ramp < 40);
        assert(s.timer_us == 25);
    }
    if (s.act == PA_GATE_ON) assert(keyed && g.ph == PA_UP && g.ramp == 40);
    if (s.act == PA_GATE_DOWN) assert(g.ramp == 0 && s.timer_us == 800);
    if (keyed && !timer && level &&
        (before.ph == PA_UP || before.ph == PA_RAMP_UP || before.ph == PA_RISING)) {
        assert(g.ph == before.ph && g.ramp == before.ramp);
        assert(s.act == PA_GATE_NONE && s.timer_us == 0);
    }
    if (keyed && !timer && !level &&
        (before.ph == PA_UP || before.ph == PA_RAMP_UP)) {
        assert(g.ph == PA_FALLING && g.ramp == before.ramp);
        assert(s.act == PA_GATE_NONE && s.timer_us == 4500);
    }
    if (keyed && timer &&
        (before.ph == PA_RISING || before.ph == PA_RAMP_UP)) {
        assert(g.ramp == (before.ramp < 40 ? before.ramp + 1 : 40));
    }
    if (keyed && timer &&
        (before.ph == PA_FALLING || before.ph == PA_RAMP_DOWN)) {
        assert(g.ramp == (before.ramp > 1 ? before.ramp - 1 : 0));
    }
    assert(pa_gate_can_key(level) == !level);
    unsigned edges = nondet_unsigned();
    unsigned done = pa_gate_edges_done(edges, g.ph, level);
    assert(done <= edges);
    assert(done == edges || (edges != 0 && done == edges - 1));
    if (!level && (g.ph == PA_FALLING || g.ph == PA_RAMP_DOWN || g.ph == PA_TAIL))
        assert(done == (edges == 0 ? 0 : edges - 1));
    else assert(done == edges);
}

// Physical 12-bit DAC domain, every adjacent step, including both endpoints.
void proof_ramp(void)
{
    unsigned target = nondet_unsigned(), i = nondet_unsigned();
    __CPROVER_assume(target <= 4095 && i < 40);
    unsigned a = apc_ramp_level(target, i, 40);
    unsigned b = apc_ramp_level(target, i + 1, 40);
    assert(a <= b && b <= target);
    assert(apc_ramp_level(target, 0, 40) == 0);
    assert(apc_ramp_level(target, 40, 40) == target);
}
