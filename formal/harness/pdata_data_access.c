// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Formal-only access to the packet builder's private IPv4 identification counter.
#include "dmr/dmrData.c"

void formalPdataSetIpId(uint16_t id)
{
	ipIdentification = id;
}
