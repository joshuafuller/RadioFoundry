# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
include $(dir $(lastword $(MAKEFILE_LIST)))../host.mk
flags += -Werror
$(obj)/attempts: attempts.c $(SVC) $(CRC16) | $(obj)
	$(CC) $(CFLAGS) -Werror -o $@ attempts.c $(filter-out dmrDataServiceTest.c,$(SVC)) -lm $(CRC16)
