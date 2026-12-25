// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <stdint.h>
#include <stdbool.h>
#include <limits.h>
#include <assert.h>
#ifndef FORMAL
#include <stdio.h>
#endif
#define UI_SET_BRIGHTNESS 1
static struct { uint8_t brightness; } ui_st;
typedef struct { uint8_t brightness; } settings_t;
static settings_t stored;
static unsigned calls;
static uint8_t lit;
static bool initialized;
static void settings_init(void) { initialized = true; }
static settings_t *settings_begin(void) { assert(initialized); return &stored; }
static void settings_end(unsigned now) { (void)now; }
static unsigned hal_millis(void) { return 0; }
#define SETTINGS_FIELD(field) (stored.field)
static void capture(uint8_t percent) { assert(initialized); calls++; lit = percent; }
static const struct { void (*set_backlight)(uint8_t); } display = { capture };
static const struct { const __typeof__(display) *display; } board = { &display };
#include "selected.inc"
static void reset(uint8_t raw) {
    stored.brightness = raw; initialized = false; calls = 0; lit = 100;
}
#ifdef FORMAL
extern uint8_t nondet_u8(void);
extern int32_t nondet_i32(void);
void proof(void) {
    uint8_t raw = nondet_u8();
    reset(raw);
    startup();
    int32_t expected = raw >= 10 && raw <= 100 ? raw : 100;
    assert(calls == 1);
    assert(lit >= 10 && lit <= 100);
    assert(lit == expected);
    assert(ui_svc_setting_get(UI_SET_BRIGHTNESS) == expected);
    apply_setting(ui_svc_setting_get(UI_SET_BRIGHTNESS));
    assert(ui_st.brightness == lit);
    assert(stored.brightness == raw);
    int32_t v = nondet_i32();
    assert(set_setting(v));
    int32_t clamped = v < 10 ? 10 : v > 100 ? 100 : v;
    assert(stored.brightness == clamped);
    assert(ui_svc_setting_get(UI_SET_BRIGHTNESS) == clamped);
    apply_setting(ui_svc_setting_get(UI_SET_BRIGHTNESS));
    assert(ui_st.brightness == clamped);
    reset(stored.brightness);
    startup();
    assert(calls == 1 && lit == clamped);
}
#else
int main(void) {
    for (unsigned raw = 0; raw < 256; raw++) {
        reset((uint8_t)raw); startup();
        int32_t menu = ui_svc_setting_get(UI_SET_BRIGHTNESS);
        apply_setting(menu);
        printf("raw,%u,%u,%u,%d,%u,%u\n", raw, calls, lit, menu, ui_st.brightness, stored.brightness);
    }
    const int32_t values[] = { INT32_MIN, -65536, -256, -1, 0, 1, 9, 10, 11, 55, 99, 100, 101, 255, 256, 65536, INT32_MAX };
    for (unsigned i = 0; i < sizeof values / sizeof values[0]; i++) {
        reset(51); initialized = true;
        assert(set_setting(values[i]));
        int32_t menu = ui_svc_setting_get(UI_SET_BRIGHTNESS);
        apply_setting(menu);
        uint8_t saved = stored.brightness;
        reset(saved); startup();
        printf("set,%d,%u,%u,%d,%u,%u\n", values[i], calls, lit, menu, ui_st.brightness, saved);
    }
    return 0;
}
#endif
