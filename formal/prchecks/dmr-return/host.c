// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Copyright (c) 2026 Joshua Fuller
// Compiled in the upstream chip model's translation unit. The driver and call stack are separate, untouched C files.
int main(void)
{
    hrc6000_attach(&dev, &bus);
    sink_verbose = false;
    result_t r;

    // With TG 9 selected, TG 96 from the other sender replaces superframes 4 and 5.
    unsigned fixed = CHECK_REVISED;
    memcpy(update, call_lc, sizeof(update));
    update[5] = 96;
    update[8]++;
    pattern = 0x18;
    run_call(&base, &r);
    printf("A B A: %u wanted frames, %u voice starts\n", sk.frames, sk.begins);
    CHECK(r.voice_events == 96 && sk.frames == (fixed ? 252 : 69) && sk.begins == (fixed ? 2 : 1));

    // The raw copy is damaged after the chip verdict. Its parity still lets the stack recover TG 9.
    // A later repeat of the same damaged byte cannot establish group 8.
    pattern = 0;
    damage_header = true;
    run_call(&base, &r);
    damage_header = false;
    printf("Correctable header: %u wanted frames\n", sk.frames);
    CHECK(r.voice_events == 96 && sk.frames == 288 && sk.begins == 1 && sk.in_order);

    // One or two service indications with zero to eleven intervening normal updates.
    unsigned separated = 0, adjacent = 0;
    for (unsigned field = 0; field < 3; field++) {
        memcpy(update, call_lc, sizeof(update));
        update[2] |= DMR_SVC_EMERGENCY;
        if (field == 1)
            update[5] = 8;
        if (field == 2)
            update[8]++;
        for (unsigned second = 2; second < 16; second++) {
            // 2 = all normal, 3 = just the fourth superframe, 4 = adjacent, 5..15 = separated.
            pattern = second == 2 ? 0 : (1u << 3) | (1u << second);
            run_call(&base, &r);
            unsigned confirmations = r.cs.rx_emergency_calls;
            CHECK(r.voice_events == 96 && r.cs.rx_calls == 1);
            CHECK(confirmations == (second == 4 || (second > 4 && !fixed)));
            if (second == 4)
                adjacent += confirmations;
            if (second > 4)
                separated += confirmations;
        }
    }
    printf("Confirmed emergency pairs: %u/33 separated, %u/3 adjacent\n", separated, adjacent);
    // Supplying a wrong byte only at the first F separates the error from failure to recover.
    pattern = 0;
    call_lc[5] = group = 100;
    call_lc[6] = 0;
    call_lc[7] = 3;
    call_lc[8] = 233;
    for (unsigned scenario = 0; scenario < 3; scenario++) {
        mask = scenario ? 4 : 0;
        transient = scenario == 2;
        burst = first_group = last_group = last_source = 0;
        late_flag = false;
        run_call(&base, &r);
        printf("TG100 case %u: %u to %u, sender %u, %u frames\n", scenario, first_group, last_group, last_source, sk.frames);
        CHECK(eng.st.rx_lc_header == 8 && r.cs.rx_calls == 1 && r.cs.rx_late_entries == 0);
        CHECK(first_group == 100 && last_source == 1001 && late_flag == (scenario != 0 && !fixed));
        CHECK(last_group == (!mask || fixed ? 100 : 96));
        CHECK(sk.frames == (!mask || fixed ? 288 : 15));
    }
    // An invalid header, followed by the wrong group in all page 2 reads and good B-E fragments.
    transient = false;
    damaged_call = true;
    run_call(&base, &r);
    printf("Damaged header, listen on 100: %u frames from burst %u\n", sk.frames, sk.first_burst);
    CHECK(r.voice_events == 96 && sk.frames == (fixed ? 255 : 0) && sk.first_burst == (fixed ? 12 : 0));
    group = 96;
    run_call(&base, &r);
    printf("Damaged header, listen on 96: %u frames\n", sk.frames);
    CHECK(r.voice_events == 96 && sk.frames == (fixed ? 0 : 273));

    // On TG200 the radio sees caller 617 on every other F. Only the second case actually changes talker.
    damaged_call = false;
    mask = 0;
    call_lc[5] = group = 200;
    alternate = true;
    run_call(&base, &r);
    printf("TG200, steady caller: %u frames, %u starts\n", sk.frames, sk.begins);
    CHECK(sk.frames == 288 && sk.begins == (fixed ? 1 : 2));
    alternate = false;
    memcpy(update, call_lc, sizeof(update));
    update[7] = 2;
    update[8] = 0x69;
    pattern = 0xaaaa;
    run_call(&base, &r);
    printf("TG200, changing caller: %u frames, %u starts\n", sk.frames, sk.begins);
    CHECK(sk.frames == 288 && sk.begins == (fixed ? 16 : 2));
    return failures != 0;
}
