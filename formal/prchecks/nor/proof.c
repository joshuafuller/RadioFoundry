// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include "flash/spi_nor/spi_nor.c"
// Two fully protected parts. Ready, accepts commands, ignores all changes.
// At most one failed transfer during JEDEC ID or initial status reads.
static unsigned nth, fail, cmd;
static bool known, enabled, selected, injecting=true;
static void select_chip(bool active) {
    assert(selected!=active);
    selected=active;
    cmd=0;
}
void hal_delay_ms(uint32_t n) { assert(false); }
static bool exchange(const uint8_t *tx,uint8_t *rx,uint32_t n) {
    assert(selected);
    if(injecting && ++nth==fail) return false;
    if(cmd==0) {
        assert(tx && n>0);
        cmd=tx[0];
        if(cmd==CMD_WRITE_ENABLE) enabled=true;
        if(cmd==CMD_PAGE_PROGRAM || cmd==CMD_SECTOR_ERASE) {
            assert(enabled);
            enabled=false;
        }
    } else if(cmd==CMD_JEDEC_ID) {
        assert(rx && n==3);
        rx[0]=known?0xEF:0x20; rx[1]=0x40; rx[2]=0x14;
    } else if(cmd==CMD_STATUS1 || cmd==CMD_STATUS2) {
        assert(rx && n==1);
        rx[0]=cmd==CMD_STATUS1?(uint8_t)(0x9C | (enabled?2:0)):0x11;
    } else {
        assert((cmd==CMD_PAGE_PROGRAM || cmd==CMD_WRITE_STATUS1) && n==1 && tx);
    }
    return true;
}
extern uint32_t nondet_u(void);
static const spi_bus_t spi={.select=select_chip,.xfer=exchange};
int main(void) {
    spi_nor_t nor={.bus=&spi};
    known=(nondet_u()&1u)!=0;
    fail=nondet_u();
    __CPROVER_assume(fail<=(known?6u:4u));
    bool ok=spi_nor_probe(&nor);
    injecting=false;
    assert(!selected);
    assert(ok==(fail==0 || fail>=3));
    if(!ok) return 0;
    unsigned addr=nondet_u();
    __CPROVER_assume(addr<(1u<<20));
    uint8_t data=0x5a;
    bool programmed=spi_nor_program(&nor,addr,&data,1);
    bool erased=spi_nor_erase_sector(&nor,addr);
    assert(!selected);
#ifdef DESIRED
    __CPROVER_assert(!programmed && !erased,"ignored flash operations cannot report success");
#else
    assert(programmed==(fail>=3) && erased==(fail>=3));
    assert((nor.protect==0)==(fail>=3));
#endif
}
