// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Copyright (c) 2026 Joshua Fuller
// Logical prefix only. Each chip-select starts with the same first 72 reply bits, arbitrary even if erroneous.
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include "hrc.h"
typedef struct { hrc_t *dev; } hrc6000_dmr_t;
enum { CS=1, CLK, MOSI, MISO };
typedef struct { int port, cs, clk, mosi, miso; } hrc_ports_cfg_t;
typedef unsigned UBaseType_t;
#define portSET_INTERRUPT_MASK_FROM_ISR() 0u
#define portCLEAR_INTERRUPT_MASK_FROM_ISR(x) ((void)(x))
static void hrc_port_bus_delay(void) {}
static uint8_t wire[12];
static unsigned sample, transfers;
static bool selected,high,mosi;
static void hrc_port_pin_set(int port, int pin, bool value) {
    if(pin==CS) {
        if(!value) {
            __CPROVER_assert(!selected && high, "one select at idle clock");
            sample=0;
        } else {
            __CPROVER_assert(selected && high && sample==(transfers==0 ? 112u:88u),"complete 12 or 9 byte transfer");
            transfers++;
        }
        selected=!value;
    }
    else if(pin==MOSI) mosi=value;
    else if(pin==CLK) high=value;
}
static bool hrc_port_pin_get(int port, int pin) {
    unsigned i=sample++, k=i/8;
    uint8_t b=0x80u>>(i%8);
    unsigned expected=k==0?0x82u:(k==1?0u:0xffu);
    __CPROVER_assert(pin==MISO && !high && selected && i<112,"sample inside frame");
    __CPROVER_assert(mosi==((expected&b)!=0),"same page 2 command and dummy byte, including all shared clocks");
    return i>=16 && ((wire[k-2]&b)!=0);
}
#include "common.inc"
int main(void) {
    hrc_ports_cfg_t pins={0,CS,CLK,MOSI,MISO};
    const hrc_bus_t bus={.transfer=cfg_transfer,.ctx=&pins};
    const hrc_chip_t chip={.cfg_page=4};
    hrc_t dev={.bus=&bus,.chip=&chip};
    hrc6000_dmr_t e={.dev=&dev};
    __CPROVER_havoc_object(&wire);
    uint8_t head[12],page[9];
    bool h=hrc_read_burst(&dev,HRC_PAGE_DATA,0,head,12);
    bool f=p2_read(&e,0,page,9);
    __CPROVER_assert(h && f && transfers==3,"one header plus the settled voice-page pair");
    for(unsigned j=0;j<9;j++) {
        __CPROVER_assert(head[j]==wire[j] && head[j]==page[j],"the raw identities are equal for identical sampled prefixes");
    }
}
