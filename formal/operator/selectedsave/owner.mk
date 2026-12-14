# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
include $(dir $(lastword $(MAKEFILE_LIST)))../host.mk
$(obj)/owner: owner.c operator.c radioCoreTest.c $(addprefix $(obj)/,$(addsuffix .o,$(notdir $(parts))))
	sed 's/^int main(/int operator_main(/' operator.c > operator_fixture.h
	$(CC) $(flags) -Wl,--gc-sections,--wrap=gfx_text,--wrap=dmr_call_configure,--wrap=codeplug_set_channel,--wrap=codeplug_channel_name,--wrap=codeplug_channel,--wrap=ui_svc_save_talk_target,--wrap=radio_req_clear_temporary,--wrap=radio_req_dmr_target_clear -o $@ owner.c $(filter %.o,$^) -lm
