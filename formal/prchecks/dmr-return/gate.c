// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Copyright (c) 2026 Joshua Fuller
#include <stdbool.h>
#include <stdint.h>
// Defined bodies keep the check independent of how CBMC treats a missing library function.
static int8_t any_slot(void)
{
    int8_t value;
    __CPROVER_havoc_object(&value);
    return value;
}
static bool any_flag(void)
{
    uint8_t value;
    __CPROVER_havoc_object(&value);
    return value != 0;
}
int main(void) {
    // Allow even inconsistent histories. Predicates common to both builds have the same inputs.
    int8_t ts=any_slot(), header=any_slot();
    bool stable=any_flag(), pending=any_flag(), crc=any_flag(), mine=any_flag();
    bool two=any_flag(), open=any_flag(), moved=any_flag(), counted=any_flag();
    bool different_capture=any_flag(), different_active=any_flag();
    #include "gate.inc"
    __CPROVER_assert(!before || after,"no original admission is lost");
    __CPROVER_assert(before == after || (crc && mine && !counted && stable && !pending),
        "a change requires a good F and a settled result after capture");
    __CPROVER_assert(before == after || ((ts==1 || ts==2) && ts==header && open && !moved && !two),
        "a change requires the open unmoved header slot and no other live slot");
    __CPROVER_assert(before == after || (!different_capture && different_active),
        "only a return to the header that differs from the active identity");
    __CPROVER_assert((after && !before) == (stable && crc && mine && !pending && !counted &&
        ts>=1 && ts<=2 && ts==header && open && !two && !moved && !different_capture && different_active),
        "all and only these new admissions");
}
