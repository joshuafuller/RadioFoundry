// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// OJNL committed sector. Distinct abstract checksums stand for intact and torn data.
#include <stdint.h>
#include <stdbool.h>
#include <assert.h>
#define STORAGE_SECTOR 4096u
#include "layout.h"
enum { HEADER=1, STAGED, TARGET, COPY, MARK };
enum { J0=0x19000, J1=J0+STORAGE_SECTOR, DST=0x40000, HDR_CRC=123, DATA_CRC=99 };
typedef struct { uint32_t journal_addr; } hal_flash_map_t;
static const hal_flash_map_t map={J0};
static const hal_flash_map_t *storage_map(void) { return &map; }
static struct { unsigned replays; } stats;
static uint8_t buffer[STORAGE_SECTOR];
static bool intact, done;
static unsigned fault;
extern unsigned nondet_u(void);
static bool rd(uint32_t at,uint8_t *h,unsigned len) {
    assert(at==J0 && len==P_DATA);
    if (fault==HEADER) return false;
    put32(h,J_MAGIC); put32(h+4,DST); put32(h+8,DATA_CRC); put32(h+12,HDR_CRC);
    h[J_DONE]=done?0:0xff;
    return true;
}
static bool wr(uint32_t at,const uint8_t *v,unsigned n) {
    assert(at==J0+J_DONE && *v==0 && n==1);
    if (fault==MARK) return false;
    done=true;
    return true;
}
static unsigned storage_crc32(unsigned seed,const uint8_t *h,unsigned n) {
    assert(!seed && n==12 && get32(h)==J_MAGIC); return HDR_CRC;
}
static bool target_ok(const hal_flash_map_t *m,unsigned at) { return m==&map && at==DST; }
static bool flash_crc(unsigned at,unsigned n,unsigned seed,uint32_t *v) {
    assert(n==STORAGE_SECTOR && !seed && (at==J1 || at==DST));
    if (fault==(at==J1?STAGED:TARGET)) return false;
    *v=at==J1 || intact ? DATA_CRC : 0;
    return true;
}
static bool copy_sector(unsigned dst,unsigned src) {
    assert(dst==DST && src==J1);
    intact=fault!=COPY;
    return intact;
}
static unsigned patch_len(const hal_flash_map_t *m,uint8_t *h){ assert(false); return 0; }
static bool patch_finish(const hal_flash_map_t *m,unsigned a,unsigned n,uint8_t *b){ assert(false); return false; }
#include "replay.h"
int main(void) {
    unsigned f=nondet_u();
    __CPROVER_assume(f<=MARK);
    fault=f;
    replay();
    bool prematurely_done=done && !intact;
    fault=0;
    replay();
#ifdef DESIRED
    __CPROVER_assert(!prematurely_done && intact, "replay retains recoverability across one transient fault");
#else
    assert(prematurely_done==(f==STAGED));
    assert(done && intact==(f!=STAGED));
#endif
}
