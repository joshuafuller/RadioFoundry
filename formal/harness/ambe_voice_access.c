// SPDX-License-Identifier: MIT
// Copyright (c) 2026 The RadioFoundry Authors
// Formal-only access to the private AMBE voice queues. The mock codec makes frame identity observable.
#define CONFIG_BEEP 0
#include "dmr/ambe/ambeVoice.c"

static bool mock_present(void)
{
	return true;
}

static void mock_reset(void)
{
}

static void mock_encode(const int16_t *pcm, uint8_t bits[VOCODER_BITS])
{
	uint8_t id = (uint8_t)pcm[0];

	memset(bits, 0, VOCODER_BITS);
	for (int i = 0; i < 8; i++)
		bits[i] = (uint8_t)((id >> (7 - i)) & 1u);
}

static void mock_decode(const uint8_t bits[VOCODER_BITS], int16_t *pcm)
{
	uint8_t id = 0;

	for (int i = 0; i < 8; i++)
		id = (uint8_t)((id << 1) | bits[i]);
	memset(pcm, 0, AUDIO_BLOCK_SAMPLES * sizeof(*pcm));
	pcm[0] = id;
}

static const hal_vocoder_t mock_vocoder = {
	.present = mock_present,
	.reset = mock_reset,
	.encode = mock_encode,
	.decode = mock_decode,
};

static void formal_ambe_reset(void)
{
	aud = NULL;
	voc = &mock_vocoder;
	streaming = false;
	rx_head = rx_tail = rx_seq = rx_end_seq = rx_place = 0;
	tx_head = tx_tail = tx_seq = tx_end_seq = 0;
	cb_rx_seq = cb_tx_seq = 0;
	cb_rx_playing = cb_rx_primed = cb_rx_live = cb_tx_on = false;
	cb_speaker = cb_speaker_unsent = cb_mixing = false;
	rx_have_prev = tx_have_prev = have_last = false;
	cb_enc_opts_set = false;
	mic_gain_q8 = MICLIMIT_UNITY;
	test_signal = false;
	memset(&stats, 0, sizeof(stats));
}

int formalAmbeVoiceTxOrder(const uint8_t *ids, int count, uint8_t *out)
{
	formal_ambe_reset();
	source_begin(NULL);
	for (int i = 0; i < count; i++) {
		int16_t mic[AUDIO_BLOCK_SAMPLES] = {0}, spk[AUDIO_BLOCK_SAMPLES];

		mic[0] = ids[i];
		ambeVoiceAudioBlock(mic, spk, NULL);
	}
	int n = 0;
	while (n < count) {
		uint8_t frame[AMBE_FRAME_BYTES], bits[VOCODER_BITS];

		if (!source_next(frame, NULL))
			break;
		ambeFecDecode(frame, bits, NULL);
		out[n] = 0;
		for (int i = 0; i < 8; i++)
			out[n] = (uint8_t)((out[n] << 1) | bits[i]);
		n++;
	}
	source_end(NULL);
	return n;
}

int formalAmbeVoiceRxOrder(const uint8_t *ids, int count, uint8_t *out)
{
	formal_ambe_reset();
	sink_begin(NULL, NULL);
	for (int i = 0; i < count; i++) {
		uint8_t bits[VOCODER_BITS], frame[AMBE_FRAME_BYTES];
		int16_t pcm[AUDIO_BLOCK_SAMPLES] = {0};

		pcm[0] = ids[i];
		mock_encode(pcm, bits);
		ambeFecEncode(bits, frame);
		sink_frame(frame, NULL);
	}
	sink_end(NULL);
	for (int i = 0; i < count; i++) {
		int16_t mic[AUDIO_BLOCK_SAMPLES] = {0}, spk[AUDIO_BLOCK_SAMPLES];

		ambeVoiceAudioBlock(mic, spk, NULL);
		out[i] = (uint8_t)spk[0];
	}
	return count;
}
