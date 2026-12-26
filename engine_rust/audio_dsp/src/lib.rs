pub mod dsp;
pub mod ring_buffer;
pub mod sfx;

pub use dsp::{DspParams, OfflineDspProcessor};
pub use ring_buffer::AudioRingBuffer;
pub use sfx::{encode_wav_pcm16, synthesize_sfx_stereo, SfxPreset};

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Instant;

    #[test]
    fn offline_dsp_block_latency_stays_well_under_15ms() {
        let mut proc = OfflineDspProcessor::new(48_000);
        // 512 stereo frames = 10.67 ms audio block @ 48 kHz
        let mut block = synthesize_sfx_stereo(SfxPreset::CinematicRiser, 48_000, 11);
        let params = DspParams {
            low_gain_db: 2.0,
            mid_gain_db: -1.0,
            high_gain_db: 1.5,
            comp_threshold_db: -10.0,
            comp_ratio: 4.0,
            reverb_mix: 0.25,
            master_gain_db: 0.0,
        };

        let started = Instant::now();
        proc.process_stereo_inplace(&mut block, &params);
        let elapsed_ms = started.elapsed().as_secs_f64() * 1000.0;
        assert!(elapsed_ms < 15.0, "DSP block took {elapsed_ms:.3} ms (>= 15 ms)");
    }

    #[test]
    fn procedural_sfx_encodes_valid_riff_wave() {
        let stereo = synthesize_sfx_stereo(SfxPreset::Whoosh, 48_000, 250);
        let wav = encode_wav_pcm16(&stereo, 48_000);
        assert_eq!(&wav[0..4], b"RIFF");
        assert_eq!(&wav[8..12], b"WAVE");
        assert_eq!(&wav[36..40], b"data");
        assert_eq!(wav.len(), 44 + stereo.len() * 2);
    }
}
