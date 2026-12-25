// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
static void reset_case(void)
{
	q_len = 0;
	settings_sent = settings_taken = settings_published = 0;
	memset(&pending_settings, 0, sizeof pending_settings);
	memset(&shared_settings, 0, sizeof shared_settings);
	memset(&got_p25, 0, sizeof got_p25);
	memset(&got_nxdn, 0, sizeof got_nxdn);
	memset(&got_ysf, 0, sizeof got_ysf);
	privacy_arg = 0;
	ptt_value = -1;
	ptt_held = -1;
	start();
	radio_core_start();
}

static void write_value(unsigned kind, unsigned value)
{
	if (kind == 0) {
		radio_settings_t s;
		radio_get_settings(&s);
		s.backlight_dim_s = value;
		s.tx_inhibit = value != 0;
		radio_set_settings(&s);
	} else if (kind == 1) {
		radio_p25_settings_t s;
		memset(&s, value, sizeof s);
		radio_req_p25_settings(&s);
	} else if (kind == 2) {
		radio_nxdn_settings_t s;
		memset(&s, value, sizeof s);
		radio_req_nxdn_settings(&s);
	} else if (kind == 3) {
		radio_ysf_settings_t s;
		memset(&s, value, sizeof s);
		radio_req_ysf_settings(&s);
	} else {
		radio_req_dmr_privacy(1, value);
	}
}

static int current_value(void)
{
	switch (active_kind) {
	case 0: return sm.set.backlight_dim_s;
	case 1: return ((const unsigned char *)&got_p25)[0];
	case 2: return ((const unsigned char *)&got_nxdn)[0];
	case 3: return ((const unsigned char *)&got_ysf)[0];
	default: return privacy_arg & 65535;
	}
}

int main(void)
{
	for (active_kind = 0; active_kind < 5; active_kind++) {
		for (unsigned depth = 0; depth <= RADIO_QUEUE_LEN; depth++) {
			for (unsigned count = 1; count <= 3; count++) {
				reset_case();
				for (unsigned i = 0; i < depth; i++) radio_req_power(1);
				for (unsigned v = 1; v <= count; v++) write_value(active_kind, v);
				if (q_len == RADIO_QUEUE_LEN) {
					// Consume only the first filler, leaving all setting markers in place.
					radio_req_t first;
					CHECK(xQueueReceive(requests, &first, 0) == pdTRUE && first.type == RREQ_POWER);
					radio_sm_request(&sm, &first, now);
				}
				radio_req_ptt(true);
				run(RADIO_POLL_MS);
				printf("CASE %u %u %u %d %d %d\n", active_kind, depth, count, ptt_value,
				       current_value(), ptt_held);
			}
		}
	}
	// The contract boundary: a later write can cross an already queued PTT.
	active_kind = 0;
	reset_case();
	write_value(0, 1);
	radio_req_ptt(true);
	write_value(0, 0);
	run(RADIO_POLL_MS);
	printf("CROSS %d %d %d\n", ptt_value, current_value(), ptt_held);
	return fails != 0;
}
