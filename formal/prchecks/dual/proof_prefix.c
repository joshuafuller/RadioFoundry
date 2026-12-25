// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <assert.h>
#define RADIO_MODE_FM 0
struct {uint8_t power_count;} board;
typedef struct {bool visited;uint8_t power,squelch;} snap_t;
typedef struct {uint8_t power;uint32_t tx_hz;bool bcast;} channel_t;
typedef struct {bool am;uint8_t mode;char power[8],squelch[4];} ui_dual_pane_t;
typedef struct {char *p;size_t pos;} sbuf_t;
static bool radio_bcast_channel(const channel_t *c){return c->bcast;}
static char name[2];
static const char *ui_power_name(uint8_t p,uint32_t hz){name[0]='A'+p;name[1]=0;return name;}
static void sb_init(sbuf_t *b,char *p,size_t n){b->p=p;b->pos=0;p[0]=0;}
static void sb_str(sbuf_t *b,const char *s){for(int i=0;s[i];i++){b->p[b->pos++]=s[i];}b->p[b->pos]=0;}
static void sb_u32(sbuf_t *b,uint32_t x,int width){b->p[b->pos++]='0'+x;b->p[b->pos]=0;}
uint8_t nondet_u8(void);
bool nondet_bool(void);
