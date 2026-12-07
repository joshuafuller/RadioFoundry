// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Formal-only access to the packet service's private on-air builders.
#include "dmr/dmrDataService.c"

// The formal rows stop at the data-service decision; these product consumers are deliberately inert.
void dmr_emergency_heard(uint8_t kind, uint32_t src, uint32_t dst, bool group, uint32_t nowMs)
{
	(void)kind; (void)src; (void)dst; (void)group; (void)nowMs;
}

void dmrDataServiceZoneShareRx(uint32_t src, bool group, const uint8_t *payload, int length)
{
	(void)src; (void)group; (void)payload; (void)length;
}

bool lrrpDecodeRequest(const uint8_t *payload, int length, lrrpRequest_t *request)
{
	(void)payload; (void)length; (void)request;
	return false;
}

static bool formalGroupMember;

static bool formalInRxGroup(uint32_t group, void *ctx)
{
	(void)group;
	(void)ctx;
	return formalGroupMember;
}

static void formalPdataReset(uint32_t ownId, uint32_t talkGroup, bool canTx)
{
	memset(&env, 0, sizeof(env));
	env.inRxGroup = formalInRxGroup;
	memset(&channel, 0, sizeof(channel));
	channel.ownId = ownId;
	channel.talkGroup = talkGroup;
	channel.canTransmit = canTx;
	memset(&stats, 0, sizeof(stats));
	memset(&lastEvent, 0, sizeof(lastEvent));
	memset(txBursts, 0, sizeof(txBursts));
	txBurstCount = 0;
	txPending = false;
	txRunning = false;
	txIsReply = false;
	replyReadIdx = 0;
	replyWriteIdx = 0;
	formalGroupMember = false;
#if DMR_DATA_UDP_API
	memset(&udpReq, 0, sizeof(udpReq));
#endif
}

void formalPdataTerminator(uint32_t dst, uint32_t src, bool firstTry, uint8_t ns, dmrBurst_t *out)
{
	terminatorLC(dst, src, firstTry, ns, out);
}

bool formalPdataForUs(uint32_t ownId, uint32_t talkGroup, uint32_t src, uint32_t dst, bool group, bool member)
{
	formalPdataReset(ownId, talkGroup, true);
	formalGroupMember = member;
	dmrDataPacket_t packet = {.src = src, .dst = dst, .group = group};
	return isForUs(&packet);
}

int formalPdataServiceShort(bool group, uint32_t dst, uint32_t src, const uint8_t *data, int length, dmrBurst_t *out)
{
	formalPdataReset(src, 0, true);
	int result = dmrDataServiceSendShortData(group, dst, src, data, length, 0);
	if (result > 0)
	{
		memcpy(out, txBursts, (size_t)txBurstCount * sizeof(*out));
	}
	return (result << 8) | (txBurstCount & 0xFF);
}

int formalPdataServiceBursts(const dmrBurst_t *in, int count, dmrBurst_t *out)
{
	formalPdataReset(1, 0, true);
	bool result = dmrDataServiceSendBursts(in, count);
	if (result)
	{
		memcpy(out, txBursts, (size_t)txBurstCount * sizeof(*out));
	}
	return ((result ? 1 : 0) << 8) | (txBurstCount & 0xFF);
}

int formalPdataReply(uint32_t ownId, uint32_t talkGroup, uint32_t src, uint32_t dst, bool group,
					 bool responseRequested, dmrDataRxResult_t result, uint8_t *response, uint32_t *replyDst)
{
	formalPdataReset(ownId, talkGroup, true);
	dmrDataRxPacket = (dmrDataPacket_t){.src = src, .dst = dst, .group = group,
		.responseRequested = responseRequested, .sap = DMR_SAP_IP, .sendSeq = 3};
	rxResult(result, false);
	if (replyReadIdx == replyWriteIdx)
	{
		return 0;
	}
	*response = replyQueue[replyReadIdx].response;
	*replyDst = replyQueue[replyReadIdx].dst;
	return 1;
}

int formalPdataQueueReply(void)
{
	formalPdataReset(1, 0, true);
	txBursts[0] = (dmrBurst_t){.dataType = DMR_TYPE_DATA_HEADER, .length = 12};
	queueReply(1);
	return (txPending ? 4 : 0) | (txIsReply ? 2 : 0) | (txKind == TXK_REPLY ? 1 : 0);
}

int formalPdataServiceUdp(bool group, uint32_t dst, uint32_t src, uint16_t srcPort, uint16_t dstPort,
					  const uint8_t *payload, int length, dmrDataPacket_t *packet, dmrDataUDP_t *udp)
{
	formalPdataReset(src, 0, true);
	dmrDataSetUdpCompression(DMR_UDPC_OFF);
	if (!dmrDataServiceSendUDP(group, dst, srcPort, dstPort, payload, length))
	{
		return 0;
	}
	dmrDataRxReset();
	for (int i = 0; i < txBurstCount; i++)
	{
		if (dmrDataRxBurst(&txBursts[i]) == DMR_DATA_RX_PACKET)
		{
			*packet = dmrDataRxPacket;
			return dmrDataGetUDP(packet, udp) ? txBurstCount : 0;
		}
	}
	return 0;
}

void formalPdataUdpStates(uint8_t out[5])
{
#if DMR_DATA_UDP_API
	formalPdataReset(1, 0, true);
	udpReq.state = DMR_REQ_QUEUED;
	udpReq.dst = 2;
	udpReq.length = 1;
	udpReq.data[0] = 0xAA;
	udpTick();
	out[0] = udpReq.state;
	udpTxDone(true);
	out[1] = udpReq.state;

	formalPdataReset(1, 0, false);
	udpReq.state = DMR_REQ_QUEUED;
	udpReq.dst = 2;
	udpReq.length = 1;
	udpTick();
	now = UDP_WAIT_MS;
	udpTick();
	out[2] = udpReq.state;

	formalPdataReset(1, 0, true);
	udpReq.state = DMR_REQ_SENDING;
	txKind = TXK_UDP;
	txGiveUp();
	out[3] = udpReq.state;

	formalPdataReset(1, 0, true);
	udpReq.state = DMR_REQ_SENDING;
	udpTxDone(false);
	out[4] = udpReq.state;
#else
	memset(out, 0, 5);
#endif
}

int formalPdataEmergencyTx(uint32_t ownId, uint32_t dst, bool group, uint8_t fid, uint8_t tries)
{
	formalPdataReset(ownId, 0, true);
	bool accepted = dmrDataServiceEmergencyAlarm(dst, group, fid, tries);
	return (accepted ? 0x100 : 0) | (emg.active ? 0x80 : 0) | (emg.group ? 0x40 : 0) | emg.tries;
}

int formalPdataEmergencyRx(uint32_t ownId, uint32_t talkGroup, uint32_t target, uint32_t source, bool group,
					  bool member, uint8_t fid, uint32_t *eventSource)
{
	formalPdataReset(ownId, talkGroup, true);
	formalGroupMember = member;
	uint8_t csbk[10] = {0};
	dmrDataBuildEmergencyAlarm(target, source, group, fid, csbk);
	handleEmergencyAlarm(csbk);
	*eventSource = lastEvent.id;
	return (int)(stats.emergencyAlarmsHeard * 2 + stats.emergencyAlarmsReceived);
}
