// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Formal-only access to the packet service's private on-air builders.
#include "dmr/dmrDataService.c"

void formalPdataTerminator(uint32_t dst, uint32_t src, bool firstTry, uint8_t ns, dmrBurst_t *out)
{
	terminatorLC(dst, src, firstTry, ns, out);
}
