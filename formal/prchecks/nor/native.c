// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include "chip.h"
int main(void) {
    for(unsigned known=0;known<=1;++known) for(unsigned fail=0;fail<=(known?6u:4u);++fail) {
        chip_create(1u<<20, known?0xEF:0x20,0x40,0x14);
        // The marker and write address are deliberately different bytes.
        chip.mem[0]=0x55;
        chip.sr1=0x9C; chip.sr2=0x11; chip.sr_locked=true;
        spi_nor_t nor={.bus=&bus};
        chip.fail_xfer_at=fail;
        bool ok=spi_nor_probe(&nor);
        unsigned consumed=chip.fail_xfer_at==0;
        chip.fail_xfer_at=0;
        printf("family=%s probe_fault=%u consumed=%u probe=%d",known?"listed":"unlisted",fail,consumed,ok);
        assert(ok==(fail==0 || fail>=3));
        if (!ok) { puts(" stopped"); continue; }
        uint8_t data=0x5a, readback[2];
        bool programmed=spi_nor_program(&nor,1,&data,1);
        bool erased=spi_nor_erase_sector(&nor,0);
        assert(spi_nor_read(&nor,0,readback,2));
        printf(" program=%d erase=%d readback=%02X%02X\n",programmed,erased,readback[0],readback[1]);
        assert(readback[0]==0x55 && readback[1]==0xff && chip_protected());
#ifdef PR
        assert(consumed && programmed==(fail>=3) && erased==(fail>=3));
#else
        assert(programmed && erased);
#endif
    }
    free(chip.mem);
}
