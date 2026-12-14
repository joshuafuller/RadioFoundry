// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Minimal host substitute for the task's FreeRTOS queue primitive. The
// pinned send/post functions and queue length follow in the generated C.
typedef unsigned TickType_t;
#define pdTRUE 1
static unsigned req_dropped, depth, peak, accepted;
static int fifo;
static void *requests = &fifo;
static int xQueueSend(void *q, const radio_req_t *r, TickType_t wait);
