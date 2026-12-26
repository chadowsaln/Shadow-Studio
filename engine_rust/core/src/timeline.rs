use serde::{Deserialize, Serialize};
use thiserror::Error;

use crate::arena::{ArenaError, FrameArena};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum StudioMode {
    Lottie2D,
    PixelCraft,
    Scene3D,
    SoundStudio,
    WebExport,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TrackKind {
    Video,
    Audio,
    Motion,
    Scene3D,
    Pixel,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Clip {
    pub id: String,
    pub name: String,
    pub source_path: Option<String>,
    pub proxy_path: Option<String>,
    pub start_ms: u64,
    pub duration_ms: u64,
    pub gain_db: f32,
    pub muted: bool,
    pub metadata: serde_json::Value,
}

impl Clip {
    pub fn end_ms(&self) -> u64 {
        self.start_ms.saturating_add(self.duration_ms)
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Track {
    pub id: String,
    pub name: String,
    pub kind: TrackKind,
    pub muted: bool,
    pub solo: bool,
    pub clips: Vec<Clip>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Timeline {
    pub project_name: String,
    pub fps: u32,
    pub width: u32,
    pub height: u32,
    pub playhead_ms: u64,
    pub tracks: Vec<Track>,
}

impl Timeline {
    pub fn new(project_name: impl Into<String>, fps: u32, width: u32, height: u32) -> Self {
        Self {
            project_name: project_name.into(),
            fps: fps.max(1),
            width,
            height,
            playhead_ms: 0,
            tracks: Vec::new(),
        }
    }

    pub fn duration_ms(&self) -> u64 {
        self.tracks
            .iter()
            .flat_map(|t| t.clips.iter())
            .map(Clip::end_ms)
            .max()
            .unwrap_or(0)
    }

    pub fn format_timecode(&self, ms: u64) -> String {
        let total_secs = ms / 1000;
        let hours = total_secs / 3600;
        let mins = (total_secs % 3600) / 60;
        let secs = total_secs % 60;
        let rem_ms = ms % 1000;
        let frame = (rem_ms * self.fps as u64) / 1000;
        format!("{hours:02}:{mins:02}:{secs:02}:{frame:02}")
    }

    pub fn step_frame(&mut self, delta_frames: i64) {
        let frame_ms = (1000.0 / self.fps as f64).round() as i64;
        let next = (self.playhead_ms as i64 + delta_frames * frame_ms).max(0) as u64;
        let max_ms = self.duration_ms();
        self.playhead_ms = if max_ms > 0 { next.min(max_ms) } else { next };
    }

    /// Partition timeline into deterministic out-of-core chunks (2s-4s default).
    pub fn plan_chunks(&self, chunk_duration_ms: u64) -> Vec<ChunkPlan> {
        let chunk_ms = chunk_duration_ms.clamp(2_000, 4_000);
        let total = self.duration_ms();
        if total == 0 {
            return Vec::new();
        }
        let mut plans = Vec::new();
        let mut start = 0u64;
        let mut index = 0usize;
        while start < total {
            let end = (start + chunk_ms).min(total);
            let active_clips = self
                .tracks
                .iter()
                .filter(|t| !t.muted)
                .flat_map(|t| t.clips.iter())
                .filter(|c| !c.muted && c.start_ms < end && c.end_ms() > start)
                .map(|c| c.id.clone())
                .collect();
            plans.push(ChunkPlan {
                index,
                start_ms: start,
                end_ms: end,
                active_clips,
            });
            start = end;
            index += 1;
        }
        plans
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChunkPlan {
    pub index: usize,
    pub start_ms: u64,
    pub end_ms: u64,
    pub active_clips: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChunkReceipt {
    pub chunk_index: usize,
    pub start_ms: u64,
    pub end_ms: u64,
    pub bytes_written: usize,
    pub peak_arena_bytes: usize,
}

#[derive(Debug, Error)]
pub enum ChunkPipelineError {
    #[error("arena allocation error during chunk {chunk_index}: {source}")]
    Arena {
        chunk_index: usize,
        #[source]
        source: ArenaError,
    },
    #[error("chunk sink error during chunk {chunk_index}: {message}")]
    Sink { chunk_index: usize, message: String },
}

/// Out-of-core chunked rendering pipeline.
///
/// Renders each 2-4 second chunk into a bounded [`FrameArena`], flushes the rendered
/// bytes to a sink (disk file / muxer), and immediately resets the arena so a 10-minute
/// export stays strictly under the 600 MB RAM acceptance gate.
pub struct OutOfCoreChunkPipeline {
    arena: FrameArena,
    chunk_duration_ms: u64,
}

impl OutOfCoreChunkPipeline {
    pub fn new(arena_cap_bytes: usize, chunk_duration_ms: u64) -> Self {
        Self {
            arena: FrameArena::new(arena_cap_bytes),
            chunk_duration_ms: chunk_duration_ms.clamp(2_000, 4_000),
        }
    }

    pub fn execute<R, S>(
        &mut self,
        timeline: &Timeline,
        mut render_chunk: R,
        mut flush_chunk: S,
    ) -> Result<Vec<ChunkReceipt>, ChunkPipelineError>
    where
        R: FnMut(&ChunkPlan, &mut FrameArena) -> Result<usize, ArenaError>,
        S: FnMut(&ChunkPlan, usize) -> Result<(), String>,
    {
        let plans = timeline.plan_chunks(self.chunk_duration_ms);
        let mut receipts = Vec::with_capacity(plans.len());

        for plan in &plans {
            let bytes = render_chunk(plan, &mut self.arena).map_err(|source| {
                ChunkPipelineError::Arena {
                    chunk_index: plan.index,
                    source,
                }
            })?;
            flush_chunk(plan, bytes).map_err(|message| ChunkPipelineError::Sink {
                chunk_index: plan.index,
                message,
            })?;

            let peak_arena_bytes = self.arena.peak_bytes();
            receipts.push(ChunkReceipt {
                chunk_index: plan.index,
                start_ms: plan.start_ms,
                end_ms: plan.end_ms,
                bytes_written: bytes,
                peak_arena_bytes,
            });

            // Arena Reset before next chunk so memory never accumulates across the timeline.
            self.arena.reset();
        }

        self.arena.shrink_to_idle();
        Ok(receipts)
    }

    pub fn peak_arena_bytes(&self) -> usize {
        self.arena.peak_bytes()
    }

    pub fn arena_resets(&self) -> u64 {
        self.arena.reset_count()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ten_minute_timeline_chunks_stay_within_bounded_arena() {
        let mut tl = Timeline::new("10min-export", 30, 1920, 1080);
        tl.tracks.push(Track {
            id: "v1".into(),
            name: "Video 1".into(),
            kind: TrackKind::Video,
            muted: false,
            solo: false,
            clips: vec![Clip {
                id: "clip-1".into(),
                name: "Main Footage".into(),
                source_path: Some("footage.mp4".into()),
                proxy_path: Some("footage.480p.proxy.mp4".into()),
                start_ms: 0,
                duration_ms: 600_000, // 10 minutes
                gain_db: 0.0,
                muted: false,
                metadata: serde_json::json!({}),
            }],
        });

        // 4 MB cap simulating strict out-of-core chunk ceiling; 150 chunks x 4s = 10 min.
        let mut pipeline = OutOfCoreChunkPipeline::new(4 * 1024 * 1024, 4_000);
        let receipts = pipeline
            .execute(
                &tl,
                |_plan, arena| {
                    let buf = arena.alloc_zeroed(1024 * 1024)?; // 1 MB per chunk
                    buf[0] = 1;
                    Ok(buf.len())
                },
                |_plan, _bytes| Ok(()),
            )
            .expect("chunked render should succeed");

        assert_eq!(receipts.len(), 150);
        // Peak stayed at 1 MB across all 150 chunks (never grew to 150 MB).
        assert_eq!(pipeline.peak_arena_bytes(), 1024 * 1024);
        assert!(pipeline.arena_resets() >= 150);
    }

    #[test]
    fn timecode_formatting_is_deterministic() {
        let tl = Timeline::new("tc", 60, 1920, 1080);
        assert_eq!(tl.format_timecode(84_200), "00:01:24:12");
    }
}
