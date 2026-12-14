// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Appended to the synthetic codeplugPowerTest board. Pass only decoded test
// records through the local process pipe, never persisted radio data.
int main(void)
{
	uint8_t r[CODEPLUG_OPENFW_CHANNEL_SIZE] = {0};
	channel_t seed = {.rx_hz = 433450000, .tx_hz = 433450000, .power = 0};
	strcpy(seed.name, "Sample");
	codeplug_openfw_encode(&seed, r);
	channel_t baseline = {0};
	if (!codeplug_openfw_decode(r, &baseline))
		return 1;
	unsigned equal = 0;
	for (unsigned byte = 0; byte < 256; ++byte) {
		r[0x37] = byte;
		channel_t ch;
		if (!codeplug_openfw_decode(r, &ch))
			return 1;
		bool same = memcmp(&ch, &baseline, sizeof(ch)) == 0;
		equal += same;
		fprintf(stderr, "raw=%u sameAsDefault=%u power=%u\n", byte, same, ch.power);
		if (fwrite(&ch, sizeof(ch), 1, stdout) != 1)
			return 1;
	}
	r[0x37] = 0;
	r[0x19] = 10;
	channel_t control;
	if (!codeplug_openfw_decode(r, &control))
		return 1;
	fprintf(stderr, "equal=%u powerControl=%u originalPower=%u\n", equal, control.power, baseline.power);
	return equal != 256 || control.power == baseline.power;
}
