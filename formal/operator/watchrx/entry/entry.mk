# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
include $(dir $(lastword $(MAKEFILE_LIST)))../../host.mk
flags += -DSCAN_SETTLE_MS=45 -DRADIO_SCAN_DWELL_MS=75
driver := $(HRC7)/hrc7000_dmr.c $(HRC7)/hrc7000.c $(HRC7)/hrc7000_cach.c
$(obj)/entry: operator.c radioCoreTest.c $(driver) $(addprefix $(obj)/,$(addsuffix .o,$(notdir $(parts))))
	$(CC) $(flags) -Wl,--gc-sections,--wrap=gfx_text,--wrap=dmr_call_configure,--wrap=codeplug_set_channel,--wrap=codeplug_channel_name -o $@ operator.c $(driver) $(filter %.o,$^) -lm
