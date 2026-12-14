# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
include Makefile
parts := $(sort $(filter-out radioCoreTest.c sim/ui_sim.c sim/ui_png.c,$(RCORE) $(UIAPP)) $(CORE)/input/input_engine.c)
obj := out/proof
flags := $(UIFLAGS) -I$(ROOT)/drivers -DDMR_RX_TRACE=0 -DCONFIG_DMR_IP_GATEWAY=0 -DCONFIG_SFR=1 -DCONFIG_APRS=0 -DCONFIG_SATELLITE_TLE=1 -ffunction-sections -fdata-sections
define part
$(obj)/$(notdir $1).o: $1 $(LANG_H) $(ABOUT_H) | $(obj)
	$$(CC) $$(flags) -c $$< -o $$@
endef
$(foreach p,$(parts),$(eval $(call part,$(p))))
$(obj):
	mkdir -p $@
$(obj)/operator: operator.c radioCoreTest.c $(addprefix $(obj)/,$(addsuffix .o,$(notdir $(parts))))
	$(CC) $(flags) -Wl,--gc-sections,--wrap=gfx_text,--wrap=dmr_call_configure,--wrap=codeplug_set_channel,--wrap=codeplug_channel_name -o $@ operator.c $(filter %.o,$^) -lm
