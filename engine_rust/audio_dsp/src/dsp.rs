use serde::{Deserialize, Serialize};

/// 3-band EQ, Soft-Knee Compressor, and Schroeder Reverb offline DSP chain.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct DspParams {
    pub low_gain_db: f32,
    pub mid_gain_db: f32,
    pub high_gain_db: f32,
    pub comp_threshold_db: f32,
    pub comp_ratio: f32,
    pub reverb_mix: f32,
    pub master_gain_db: f32,
}

impl Default for DspParams {
    fn default() -> Self {
        Self {
            low_gain_db: 0.0,
            mid_gain_db: 0.0,
            high_gain_db: 0.0,
            comp_threshold_db: -12.0,
            comp_ratio: 3.0,
            reverb_mix: 0.15,
            master_gain_db: 0.0,
        }
    }
}

fn db_to_linear(db: f32) -> f32 {
    10.0_f32.powf(db / 20.0)
}

fn linear_to_db(lin: f32) -> f32 {
    20.0 * lin.max(1e-6).log10()
}

/// Lightweight 3-band splitting filter + compressor + Schroeder comb reverb (zero heap alloc per block).
pub struct OfflineDspProcessor {
    sample_rate: f32,
    low_lp_state: [f32; 2],
    high_lp_state: [f32; 2],
    comb_buf_l: Vec<f32>,
    comb_buf_r: Vec<f32>,
    comb_idx: usize,
}

impl OfflineDspProcessor {
    pub fn new(sample_rate: u32) -> Self {
        let sr = sample_rate.max(8_000) as f32;
        let delay_samples = ((sr * 0.031) as usize).max(64);
        Self {
            sample_rate: sr,
            low_lp_state: [0.0; 2],
            high_lp_state: [0.0; 2],
            comb_buf_l: vec![0.0; delay_samples],
            comb_buf_r: vec![0.0; delay_samples + 19],
            comb_idx: 0,
        }
    }

    /// Process interleaved stereo f32 frames in-place with EQ, soft-knee compression, and reverb.
    pub fn process_stereo_inplace(&mut self, interleaved: &mut [f32], params: &DspParams) {
        let low_alpha = (2.0 * std::f32::consts::PI * 250.0 / self.sample_rate).clamp(0.001, 0.99);
        let high_alpha = (2.0 * std::f32::consts::PI * 3500.0 / self.sample_rate).clamp(0.001, 0.99);

        let low_g = db_to_linear(params.low_gain_db);
        let mid_g = db_to_linear(params.mid_gain_db);
        let high_g = db_to_linear(params.high_gain_db);
        let master_g = db_to_linear(params.master_gain_db);
        let reverb_mix = params.reverb_mix.clamp(0.0, 1.0);
        let ratio = params.comp_ratio.max(1.0);

        let len_l = self.comb_buf_l.len();
        let len_r = self.comb_buf_r.len();

        for frame in interleaved.as_chunks_mut::<2>().0 {
            for ch in 0..2 {
                let x = frame[ch];
                // Simple 3-band crossover
                self.low_lp_state[ch] += low_alpha * (x - self.low_lp_state[ch]);
                self.high_lp_state[ch] += high_alpha * (x - self.high_lp_state[ch]);
                let low = self.low_lp_state[ch];
                let high = x - self.high_lp_state[ch];
                let mid = self.high_lp_state[ch] - low;

                let mut y = low * low_g + mid * mid_g + high * high_g;

                // Soft-knee compressor
                let level_db = linear_to_db(y.abs());
                if level_db > params.comp_threshold_db {
                    let over = level_db - params.comp_threshold_db;
                    let compressed_over = over / ratio;
                    let gain_reduction_db = compressed_over - over;
                    y *= db_to_linear(gain_reduction_db);
                }

                // Schroeder feedback comb reverb
                let wet = if ch == 0 {
                    let idx = self.comb_idx % len_l;
                    let delayed = self.comb_buf_l[idx];
                    self.comb_buf_l[idx] = y + delayed * 0.45;
                    delayed
                } else {
                    let idx = self.comb_idx % len_r;
                    let delayed = self.comb_buf_r[idx];
                    self.comb_buf_r[idx] = y + delayed * 0.45;
                    delayed
                };

                let mixed = y * (1.0 - reverb_mix) + wet * reverb_mix;
                frame[ch] = (mixed * master_g).clamp(-1.0, 1.0);
            }
            self.comb_idx = self.comb_idx.wrapping_add(1);
        }
    }

    /// Mix multiple stereo tracks with per-track linear gains and apply master DSP.
    pub fn mix_tracks_stereo(
        &mut self,
        tracks: &[(&[f32], f32)],
        out: &mut [f32],
        params: &DspParams,
    ) {
        out.fill(0.0);
        for (track_samples, gain_db) in tracks {
            let g = db_to_linear(*gain_db);
            let n = out.len().min(track_samples.len());
            for i in 0..n {
                out[i] += track_samples[i] * g;
            }
        }
        self.process_stereo_inplace(out, params);
    }
}
