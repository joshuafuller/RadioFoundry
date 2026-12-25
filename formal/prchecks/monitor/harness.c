// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include "modes.inc"
#define CONFIG_P25 1
#define CONFIG_NXDN 1
#define CONFIG_YSF 1
#define CONFIG_SCAN 1
typedef struct { struct { uint8_t mode; } ch; bool monitor, vfo; uint8_t vfo_index; uint16_t channel_number; } radio_view_t;
typedef struct {
    radio_view_t view;
    bool monitor_latch, dmon_press, dmr_running, monitor_vfo;
    uint16_t monitor_ch;
    bool dual, carries, hear;
    uint8_t selected;
    unsigned retunes, sets, configs, outs, changes;
} radio_sm_t;
typedef struct { int arg; } radio_req_t;
static bool dual_running(radio_sm_t *s) { return s->dual; }
static void dual_to_selected(radio_sm_t *s, uint32_t now) { (void)now; s->view.ch.mode = s->selected; s->retunes++; }
static bool scan_carries_hear_all(radio_sm_t *s) { return s->carries; }
static bool hear_all_on(radio_sm_t *s) { return s->hear; }
// Record the request into the DMR subsystem, without modeling the subsystem.
static void set_hear_all_latch(radio_sm_t *s, bool on) { s->hear = on; s->sets++; }
static void dmr_configure(radio_sm_t *s) { s->configs++; }
static void outputs(radio_sm_t *s) { s->outs++; }
static void changed(radio_sm_t *s) { s->changes++; }
enum { QT_MONITOR, QT_HEAR_ALL };
static radio_view_t *view;
static struct { bool hear_all; } ui_st;
static bool service_ok, monitor_arg, hear_arg;
static unsigned monitor_calls, hear_calls, unavailable, toasts;
static bool ui_svc_monitor(bool on) { monitor_arg = on; monitor_calls++; return service_ok; }
static bool ui_svc_hear_all(bool on) { hear_arg = on; hear_calls++; return service_ok; }
static void quick_unavailable(uint8_t kind) { (void)kind; unavailable++; }
static const char *dmon_text(bool on) { return on ? "on" : "off"; }
static void ui_toast(const char *s) { (void)s; toasts++; }
#include "production.inc"

// Independent case table for a single serialized request. Dependencies above are
// observations only; the table checks production branch ordering and mutations.
static radio_sm_t expected(radio_sm_t s, unsigned arg)
{
    bool latch = arg == 3;
    unsigned edge = latch ? 1 : arg;
    if (arg == 1) s.monitor_latch = false;
    if (CONFIG_DUAL_WATCH && edge == 1 && s.dual) {
        s.view.ch.mode = s.selected;
        s.retunes++;
    }
    unsigned mode = s.view.ch.mode;
    if (latch && mode >= RADIO_MODE_P25) return s;
    if (CONFIG_DMR) {
        if (edge == 1) s.dmon_press = mode == RADIO_MODE_DMR && !s.view.monitor;
        if (s.dmon_press) {
            if (edge != 1) {
                s.dmon_press = false;
                if (edge == 0 && (mode == RADIO_MODE_DMR || s.carries)) { s.hear = !s.hear; s.sets++; }
            }
            return s;
        }
        if (mode == RADIO_MODE_DMR && !s.view.monitor) {
            if (edge == 0) { s.hear = !s.hear; s.sets++; }
            return s;
        }
    }
    bool on = edge == 1;
    if (s.view.monitor != on) {
        s.view.monitor = on;
        s.monitor_latch = latch;
        s.monitor_ch = s.view.vfo ? s.view.vfo_index : s.view.channel_number;
        s.monitor_vfo = s.view.vfo;
        if (CONFIG_DMR && s.dmr_running) s.configs++;
        s.outs++; s.changes++;
    }
    return s;
}
static void equal(radio_sm_t a, radio_sm_t b)
{
    assert(a.view.ch.mode == b.view.ch.mode);
    assert(a.view.monitor == b.view.monitor);
    assert(a.monitor_latch == b.monitor_latch);
    assert(a.dmon_press == b.dmon_press);
    assert(a.monitor_ch == b.monitor_ch);
    assert(a.monitor_vfo == b.monitor_vfo);
    assert(a.hear == b.hear);
    assert(a.retunes == b.retunes && a.sets == b.sets);
    assert(a.configs == b.configs && a.outs == b.outs && a.changes == b.changes);
}
static void check_case(unsigned mode, unsigned selected, unsigned arg, unsigned bits)
{
    radio_sm_t s = {0};
    s.view.ch.mode = mode;
    s.selected = selected;
    s.view.monitor = bits & 1;
    s.monitor_latch = bits & 2;
    s.dmon_press = bits & 4;
    s.dmr_running = bits & 8;
    s.dual = bits & 16;
    s.carries = bits & 32;
    s.hear = bits & 64;
    s.view.vfo = bits & 128;
    s.view.vfo_index = 1;
    s.view.channel_number = 37;
    radio_sm_t want = expected(s, arg);
    radio_req_t req = {(int)arg};
    monitor_request(&s, &req, 12345);
    equal(s, want);
    // The presentation predicate remains FM-only even for stale monitor bits.
    radio_view_t v = {0};
    v.ch.mode = mode;
    v.monitor = bits & 1;
    assert(squelch_held_open(&v) == (v.monitor && mode == RADIO_MODE_FM));
    view = &v;
    ui_st.hear_all = bits & 2;
    bool old_hear = ui_st.hear_all;
    service_ok = bits & 4;
    monitor_calls = hear_calls = unavailable = toasts = 0;
    ui_monitor_toggle();
    if (CONFIG_DMR && mode == RADIO_MODE_DMR) {
        assert(hear_calls == 1 && monitor_calls == 0);
        assert(hear_arg == !old_hear);
        assert(ui_st.hear_all == (service_ok ? !old_hear : old_hear));
        assert(toasts == (unsigned)service_ok && unavailable == (unsigned)!service_ok);
    } else if (mode == RADIO_MODE_FM) {
        assert(monitor_calls == 1 && hear_calls == 0);
        assert(monitor_arg == !v.monitor);
        assert(unavailable == (unsigned)!service_ok);
    } else {
        assert(monitor_calls == 0 && hear_calls == 0 && unavailable == 1);
    }
    // Serialized quiet-channel replay: raw down/up, then latch. No scan or
    // hardware is needed to establish the monitor state offered to those layers.
    radio_sm_t quiet = {0};
    quiet.view.ch.mode = mode;
    radio_req_t down = {1}, up = {0}, latch = {3};
    monitor_request(&quiet, &down, 0);
    assert(quiet.view.monitor == !(CONFIG_DMR && mode == RADIO_MODE_DMR));
    assert(squelch_held_open(&quiet.view) == (mode == RADIO_MODE_FM));
    monitor_request(&quiet, &up, 1);
    assert(!quiet.view.monitor && !quiet.monitor_latch);
    assert(quiet.sets == (unsigned)(CONFIG_DMR && mode == RADIO_MODE_DMR));
    monitor_request(&quiet, &latch, 2);
    if (mode >= RADIO_MODE_P25) assert(!quiet.view.monitor && !quiet.monitor_latch);
    if (mode == RADIO_MODE_FM) assert(quiet.view.monitor && quiet.monitor_latch);
}
#ifdef FORMAL
unsigned nondet_uint(void);
void proof(void)
{
    unsigned mode = nondet_uint(), selected = nondet_uint();
    unsigned arg = nondet_uint(), bits = nondet_uint();
    __CPROVER_assume(mode < 5 && selected < 5 && arg < 4 && bits < 256);
    check_case(mode, selected, arg, bits);
}
#else
int main(void)
{
    unsigned count = 0;
    for (unsigned m = 0; m < 5; m++)
        for (unsigned s = 0; s < 5; s++)
            for (unsigned a = 0; a < 4; a++)
                for (unsigned b = 0; b < 256; b++) {
                    check_case(m, s, a, b);
                    count++;
                }
    printf("PASS: %u differential requests and UI decisions (DMR=%d DUAL=%d)\n", count, CONFIG_DMR, CONFIG_DUAL_WATCH);
    return 0;
}
#endif
