// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// The GPIO and timer registers below are the only hardware substitutions.
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include "pa_gate.h"
#include "radio/apc_ramp.h"

static uint32_t cr1, sr, arr, egr, now_us, dac;
static bool pe6, pd0, exti_enabled;
#define BURST_LINE 1u
#define BURST_TIMER 2u
#define MCU_TIM_CR1(x) cr1
#define MCU_TIM_SR(x) sr
#define MCU_TIM_ARR(x) arr
#define MCU_TIM_EGR(x) egr
#define MCU_TIM_CR1_CEN 1u
#define MCU_TIM_EGR_UG 1u
#define PIN_TX_ENABLE 6u
#define PIN_DMR_TX_BURST 0u
#define __disable_irq() ((void)0)
#define __enable_irq() ((void)0)
#define __DSB() ((void)0)
static void mcu_dac0_put(uint16_t word) { dac = word; }
static void mcu_pin_write(unsigned pin, bool level) { (void)pin; pe6 = level; }
static bool mcu_pin_read(unsigned pin) { (void)pin; return pd0; }
static void mcu_exti_clear(unsigned line) { (void)line; }
static void mcu_exti_enable(unsigned line) { (void)line; exti_enabled = true; }
static void mcu_exti_disable(unsigned line) { (void)line; exti_enabled = false; }
static uint32_t hal_micros(void) { return now_us; }
#include "board_glue.inc"

static unsigned deadline;
static void sync_timer(void)
{
    deadline = cr1 & 1u ? now_us + arr + 1 : 0;
}
// Record whether hardware timer writes happened, using EGR reset before the ISR.
static void input(bool high)
{
    unsigned saved = deadline;
    egr = 0;
    pd0 = high;
    MCU_EXTI0_HANDLER();
    if (!(cr1 & 1u)) deadline = 0;
    else if (egr) sync_timer();
    else deadline = saved;
}
static void advance(unsigned until)
{
    for (unsigned n = 0; deadline && deadline <= until; n++) {
        assert(n < 100);
        now_us = deadline;
        deadline = 0;
        cr1 &= ~1u; // one-pulse hardware clears CEN at expiry
        MCU_TIM2_HANDLER();
        sync_timer();
    }
    now_us = until;
}
static void reset(unsigned target)
{
    burst_disarm();
    deadline = now_us = 0;
    pd0 = false;
    assert(pa_gate_can_key(pd0));
    burst_arm(target);
    assert(burst_gate.ph == PA_IDLE && burst_gate.ramp == 0);
    assert(!pe6 && dac == 0 && !(cr1 & 1u) && exti_enabled);
}
static void check_off(void)
{
    assert(!pe6 && dac == 0 && !(cr1 & 1u));
}
static void normal(unsigned target)
{
    reset(target);
    input(true);
    assert(deadline == 5750 && !pe6 && dac == 0);
    advance(5749); assert(!pe6 && dac == 0);
    advance(5750); assert(pe6 && burst_gate.ramp == 1);
    unsigned last = dac;
    for (unsigned t = 5775; t <= 6725; t += 25) {
        advance(t); assert(dac >= last && dac <= target); last = dac;
    }
    assert(dac == target && pe6 && deadline == 0);
    advance(7000); assert(dac == target);
    advance(30000); input(false);
    assert(deadline == 34500);
    advance(34499); assert(dac == target && pe6);
    last = dac;
    for (unsigned t = 34500; t <= 35475; t += 25) {
        advance(t); assert(dac <= last && pe6); last = dac;
    }
    assert(dac == 0 && burst_gate.ph == PA_TAIL && deadline == 36275);
    advance(36274); assert(pe6);
    advance(36275); check_off();
    assert(burst_gate.ph == PA_IDLE);
}
static void interruptions(void)
{
    // Every microsecond around every phase, including all scheduled boundaries.
    for (unsigned t = 0; t <= 36276; t++) {
        reset(4095); input(true);
        if (t >= 30000) { advance(30000); input(false); }
        advance(t);
        burst_disarm(); deadline = 0; check_off();
        // A pending edge or timer after release cannot rekey the PA.
        pd0 = true; MCU_EXTI0_HANDLER(); check_off();
        MCU_TIM2_HANDLER(); check_off();
        pd0 = false; MCU_EXTI0_HANDLER(); check_off();
        // Re-arm starts a fresh delay and ramp, with no remembered step.
        burst_arm(2048); check_off(); input(true);
        assert(deadline == now_us + 5750 && burst_gate.ramp == 0);
        advance(now_us + 6725); assert(dac == 2048 && pe6);
    }
    // Early falling edges and rekey during each delay, ramp step, and tail.
    for (unsigned t = 0; t <= 6275; t++) {
        reset(4095); input(true); advance(30000); input(false);
        advance(30000 + t);
        unsigned held = dac;
        input(true);
        assert(dac == held);
        advance(30000 + t + 7000);
        assert(dac == 4095 && pe6);
        input(false); advance(now_us + 6275); check_off();
    }
    for (unsigned t = 0; t < 5750; t++) {
        reset(4095); input(true); advance(t); input(false);
        check_off(); advance(20000); check_off();
    }
    reset(4095); input(true); advance(5800);
    unsigned due = deadline, held = dac;
    input(true); assert(deadline == due && dac == held);
    advance(30000); input(false); advance(31000);
    due = deadline; input(false); assert(deadline == due);
}
int main(void)
{
    assert(!pa_gate_can_key(true));
    for (unsigned target = 0; target <= 4095; target++) normal(target);
    interruptions();
    puts("PASS: all 4096 DAC targets, normal timing, release at every us, rearm, interrupted rekey, repeated edges");
    puts("TIMING: full drive at 6725 us; zero at fall+5475 us; PE6 off at fall+6275 us (ideal timer)");
    return 0;
}
