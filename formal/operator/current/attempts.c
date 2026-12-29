// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
#include <stdlib.h>
#define main original_data_main
#include "dmrDataServiceTest.c"
#undef main

int main(int argc, char **argv)
{
	if (argc != 4)
		return 2;
	const dmr_emergency_settings_t setup = { .mode = DMR_EMERGENCY_MODE_ALARM, .alarm_tries = 3 };
	const dmr_emergency_channel_t link = { .can_transmit = true, .talk_id = 91 };
	dmrDataServiceInit(&fakeEnv);
	reset();
	dmr_emergency_init(&setup);
	CHECK(dmr_emergency_start());
	dmr_emergency_tick(millis, &link);
	CHECK(dmr_emergency_state() == DMR_EMERGENCY_ALARM);
	for (int i = 1; i <= 3; i++) {
		channelClear = atoi(argv[i]) != 0;
		CHECK(dmrDataServiceEmergencyAlarmBusy());
		runMainTask(i == 1 ? 10 : DMR_DATA_EMERGENCY_GAP_MS);
		if (!channelClear) {
			CHECK(dmrDataServiceIsBusy());
			runMainTask(START_TIMEOUT_MS + 10);
		}
		CHECK(!dmrDataServiceIsBusy());
		printf("try=%d clear=%d ms=%u sent=%d\n", i, channelClear, millis, sentCount);
	}
	dmr_emergency_tick(millis, &link);
	CHECK(dmr_emergency_state() == DMR_EMERGENCY_ACTIVE);
	printf("RESULT %d %d %d\n", countCsbk(DMR_CSBKO_EMERGENCY_ALARM, 91),
	       events[DMR_DATA_EV_EMERGENCY_SENT], events[DMR_DATA_EV_EMERGENCY_FAILED]);
	// A new alarm must be independent of all failures from the previous one.
	dmr_emergency_cancel();
	dmr_emergency_tick(millis, &link);
	channelClear = true;
	reset();
	CHECK(dmr_emergency_start());
	dmr_emergency_tick(millis, &link);
	runMainTask(3 * DMR_DATA_EMERGENCY_GAP_MS);
	CHECK(countCsbk(DMR_CSBKO_EMERGENCY_ALARM, 91) == 3);
	CHECK(events[DMR_DATA_EV_EMERGENCY_SENT] == 1 && events[DMR_DATA_EV_EMERGENCY_FAILED] == 0);
	printf("failures=%d\n", failures);
	return failures != 0;
}
