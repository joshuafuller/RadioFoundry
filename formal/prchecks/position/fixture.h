// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include "position/position.c"
static const hal_gps_t gps_stub = {0};
const board_t board = { .caps = CAP_GPS, .gps = &gps_stub };
static settings_t nv;
settings_t *settings_begin(void) { return &nv; }
void settings_end(uint32_t now) { (void) now; }
