// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended to the archived upstream fixture, whose main is renamed and never run.
int main(void)
{
	unsigned failed_cases = 0;
	for (unsigned mask = 0; mask < 16; mask++) {
		int before = failures;
		dmr_call_config_t c = base_cfg();
		c.rmo = true;
		c.wakeup_attempts = 1;
		dmr_call_set_wake_listen(on_deaf_listen);
		setup(&c);
		sim.repeater = false;
		run_ms(100);
		deaf_listening = false;
		listen_on = listen_off = 0;
		dmr_call_key_listening();
		dlist_done = 0;
		CHECK(dlist_send());
		for (unsigned bit = 0; bit < 4; bit++) {
			bool held = (mask >> bit) & 1;
			dmr_call_ptt(held);
			dmr_call_ptt(held);
			run_ms(20);
			CHECK(dmr_call_data_busy() && dlist_done == 0);
			CHECK(src.begins == 0 && src.ends == 0);
		}
		bool held = (mask >> 3) & 1;
		for (unsigned i = 0; i < 500 && dlist_done == 0; i++)
			run_ms(10);
		CHECK(dlist_done == 1 && dlist_err == DMR_TX_ERR_NO_REPEATER);
		CHECK(!dmr_call_data_busy() && dlist_left == 2);
		CHECK(src.begins == 0 && src.ends == 0);
		// Observe the exact poll that completes the list, before any next poll.
		CHECK(held ? V()->phase == DMR_CALL_PHASE_TX_WAKEUP : V()->phase == DMR_CALL_PHASE_IDLE);
		CHECK(!held || !deaf_listening);
		unsigned failure_wakes = V()->wake_sent;
		for (unsigned i = 0; i < 500; i++) {
			dmr_call_ptt(held);
			run_ms(10);
		}
		CHECK(dlist_done == 1 && dlist_left == 2);
		CHECK(V()->wake_sent == failure_wakes);
		CHECK(src.begins == 0 && src.ends == 0);
		dmr_call_ptt(false);
		dmr_call_ptt(false);
		run_ms(100);
		CHECK(V()->phase == DMR_CALL_PHASE_IDLE && !dmr_call_data_busy());
		printf("CASE mask=%u held=%u failures=%d\n", mask, held, failures - before);
		failed_cases += failures != before;
		dmr_call_set_wake_listen(NULL);
	}
	printf("WAKE cases=16 failed_cases=%u checks=%d failures=%d\n", failed_cases, checks, failures);
	return failures != 0;
}
