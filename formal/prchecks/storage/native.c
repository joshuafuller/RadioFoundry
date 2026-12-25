// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <assert.h>
#include "model.h"

static uint32_t fault_addr;
static int injected;
static bool flaky_read(uint32_t addr, void *buf, uint32_t len)
{
    if (!injected && len == 256 && addr == fault_addr) {
        chip.fail_xfer_at = 2;  // data phase of the J1 read
        injected++;
        bool ok = f_read(addr, buf, len);
        assert(!ok && chip.fail_xfer_at == 0);
        return ok;
    }
    return f_read(addr, buf, len);
}

static void trial(unsigned cut, int chunk)
{
    const unsigned target = 0x40000, j = map16.journal_addr, n = STORAGE_SECTOR;
    uint8_t old[STORAGE_SECTOR], next[STORAGE_SECTOR];
    fill(old, 0x11);
    fill(next, 0xC3);
    chip_create(16u << 20, 0xEF, 0x40, 0x18);
    put_calibration();
    flash.read = f_read;
    assert(boot() && storage_sector_write(target, old));
    chip.ops_left = cut;
    assert(!storage_sector_write(target, next) && chip.cut);
    injected = 0;
    fault_addr = chunk < 0 ? UINT32_MAX : j + n + 256u * chunk;
    if (chunk >= 0) {
        assert(chip.mem[j+16] == 0xff && memcmp(chip.mem+j+n, next, n) == 0);
        assert(memcmp(chip.mem+target, next, n) && memcmp(chip.mem+target, old, n));
    }
    flash.read = flaky_read;
    assert(boot() && injected == (chunk >= 0));
    flash.read = f_read;
    for (int reboot = 0; reboot <= 1; ++reboot) {
        if (reboot) assert(boot());
        bool was_old = !memcmp(chip.mem+target, old, n);
        bool is_new = !memcmp(chip.mem+target, next, n);
        if (chunk < 0) {
            assert(was_old || is_new);
            if (cut >= 20) assert(is_new);
        } else {
            assert(!was_old && !is_new && !memcmp(chip.mem+j+n, next, n));
            assert(chip.mem[j+16] == 0 && storage_ready());
            if (cut == 20 && chunk == 0)
                printf("recovery boot %d ready=1 done=0x00 J1=intact target=mixed SPI failures this boot=%d\n",
                       reboot+1, !reboot);
        }
        assert(calibration_intact() && chip.violations == 0 && chip.page_overruns == 0);
    }
}

int main(void)
{
    for (int cut = 1; cut <= 37; ++cut) trial(cut, -1);
    for (int cut = 20; cut <= 36; ++cut)
        for (int chunk = 0; chunk < 16; ++chunk) trial(cut, chunk);
    puts("power cut alone: 37/37 old or new. Extra J1 read fault: 272/272 mixed after clean reboot.");
    free(chip.mem);
}
