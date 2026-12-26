use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SfxPreset {
    Whoosh,
    UiClick,
    CinematicRiser,
    AmbientPad,
}

/// Deterministic PRNG (xorshift32) for zero-dependency offline procedural noise synthesis.
struct XorShift32(u32);

impl XorShift32 {
    fn next_f32(&mut self) -> f32 {
        let mut x = self.0;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        self.0 = x;
        (x as f32 / u32::MAX as f32) * 2.0 - 1.0
    }
}

/// Synthesize an offline stereo f32 SFX/Soundscape clip with zero external WAV downloads.
pub fn synthesize_sfx_stereo(preset: SfxPreset, sample_rate: u32, duration_ms: u32) -> Vec<f32> {
    let sr = sample_rate.max(8_000) as f32;
    let frames = ((sr * duration_ms as f32) / 1000.0).round() as usize;
    let mut out = vec![0.0_f32; frames * 2];
    let mut rng = XorShift32(0x5A17_C0DE);
    let mut lp = 0.0_f32;

    for i in 0..frames {
        let t = i as f32 / sr;
        let norm = i as f32 / frames.max(1) as f32;
        let sample = match preset {
            SfxPreset::Whoosh => {
                let env = (norm * std::f32::consts::PI).sin().powf(1.5);
                let alpha = 0.02 + 0.25 * env;
                let n = rng.next_f32();
                lp += alpha * (n - lp);
                lp * env * 0.7
            }
            SfxPreset::UiClick => {
                let env = (-t * 75.0).exp();
                let tone = (2.0 * std::f32::consts::PI * 1650.0 * t).sin();
                tone * env * 0.65
            }
            SfxPreset::CinematicRiser => {
                let freq = 65.0 + 480.0 * norm * norm;
                let env = norm.powf(1.2) * (1.0 - (norm - 0.92).max(0.0) * 12.5).clamp(0.0, 1.0);
                let osc = (2.0 * std::f32::consts::PI * freq * t).sin() * 0.6
                    + rng.next_f32() * 0.15;
                osc * env * 0.75
            }
            SfxPreset::AmbientPad => {
                let fade = (norm * 8.0).min(1.0) * ((1.0 - norm) * 8.0).min(1.0);
                let c = (2.0 * std::f32::consts::PI * 130.81 * t).sin();
                let g = (2.0 * std::f32::consts::PI * 196.00 * t).sin();
                let e = (2.0 * std::f32::consts::PI * 329.63 * t).sin();
                (c * 0.45 + g * 0.35 + e * 0.20) * fade * 0.45
            }
        };
        out[i * 2] = sample;
        out[i * 2 + 1] = sample * 0.98;
    }

    out
}

/// Encode interleaved stereo f32 samples into a standard 16-bit PCM RIFF/WAVE byte buffer.
pub fn encode_wav_pcm16(interleaved_stereo: &[f32], sample_rate: u32) -> Vec<u8> {
    let channels: u16 = 2;
    let bits_per_sample: u16 = 16;
    let byte_rate = sample_rate * channels as u32 * (bits_per_sample as u32 / 8);
    let block_align = channels * (bits_per_sample / 8);
    let data_bytes = (interleaved_stereo.len() * 2) as u32;
    let riff_size = 36 + data_bytes;

    let mut buf = Vec::with_capacity(44 + data_bytes as usize);
    buf.extend_from_slice(b"RIFF");
    buf.extend_from_slice(&riff_size.to_le_bytes());
    buf.extend_from_slice(b"WAVE");
    buf.extend_from_slice(b"fmt ");
    buf.extend_from_slice(&16u32.to_le_bytes());
    buf.extend_from_slice(&1u16.to_le_bytes()); // PCM
    buf.extend_from_slice(&channels.to_le_bytes());
    buf.extend_from_slice(&sample_rate.to_le_bytes());
    buf.extend_from_slice(&byte_rate.to_le_bytes());
    buf.extend_from_slice(&block_align.to_le_bytes());
    buf.extend_from_slice(&bits_per_sample.to_le_bytes());
    buf.extend_from_slice(b"data");
    buf.extend_from_slice(&data_bytes.to_le_bytes());

    for &s in interleaved_stereo {
        let clamped = s.clamp(-1.0, 1.0);
        let pcm = (clamped * i16::MAX as f32).round() as i16;
        buf.extend_from_slice(&pcm.to_le_bytes());
    }

    buf
}
