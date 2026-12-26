use serde::{Deserialize, Serialize};

use crate::blackboard::BlackboardState;
use crate::timeline::{StudioMode, Timeline};

/// Memory ceiling from architecture spec: 1,024 MB total peak RAM.
pub const PEAK_RAM_CEILING_MB: f32 = 1024.0;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TelemetrySnapshot {
    pub core_idle_mb: f32,
    pub peak_ram_mb: f32,
    pub ram_ceiling_mb: f32,
    pub cpu_percent: f32,
    pub fps: f32,
    pub proxy_label: String,
    pub last_patch_tokens: usize,
    pub resume_ready: bool,
    pub dirty_redraws: u64,
    pub skipped_idle_frames: u64,
}

impl Default for TelemetrySnapshot {
    fn default() -> Self {
        Self {
            core_idle_mb: 1.0,
            peak_ram_mb: 9.5,
            ram_ceiling_mb: PEAK_RAM_CEILING_MB,
            cpu_percent: 0.4,
            fps: 60.0,
            proxy_label: "480p Proxy".to_string(),
            last_patch_tokens: 0,
            resume_ready: true,
            dirty_redraws: 0,
            skipped_idle_frames: 0,
        }
    }
}

impl TelemetrySnapshot {
    pub fn headroom_mb(&self) -> f32 {
        (self.ram_ceiling_mb - self.peak_ram_mb).max(0.0)
    }

    pub fn within_budget(&self) -> bool {
        self.peak_ram_mb <= self.ram_ceiling_mb
    }
}

/// Tracks dirty state so the UI redraws strictly on change (Dirty-Frame Redraw = ~0% idle CPU).
#[derive(Debug, Default)]
pub struct DirtyTracker {
    dirty: bool,
    redraw_count: u64,
    skipped_idle_frames: u64,
}

impl DirtyTracker {
    pub fn new_dirty() -> Self {
        Self {
            dirty: true,
            redraw_count: 0,
            skipped_idle_frames: 0,
        }
    }

    pub fn mark_dirty(&mut self) {
        self.dirty = true;
    }

    pub fn is_dirty(&self) -> bool {
        self.dirty
    }

    /// Returns true if a frame should be rendered now; otherwise records a calm skipped frame.
    pub fn poll_redraw(&mut self) -> bool {
        if self.dirty {
            self.dirty = false;
            self.redraw_count += 1;
            true
        } else {
            self.skipped_idle_frames += 1;
            false
        }
    }

    pub fn redraw_count(&self) -> u64 {
        self.redraw_count
    }

    pub fn skipped_idle_frames(&self) -> u64 {
        self.skipped_idle_frames
    }
}

#[derive(Debug, Clone, PartialEq)]
pub enum StudioEvent {
    SwitchMode(StudioMode),
    TogglePlay,
    StepFrames(i64),
    SeekMs(u64),
    UpdateMemoryTelemetry { peak_ram_mb: f32, cpu_percent: f32 },
}

/// Core event-driven engine state coordinating timeline, blackboard, and dirty-frame redraws.
#[derive(Debug)]
pub struct CalmEngine {
    pub mode: StudioMode,
    pub playing: bool,
    pub timeline: Timeline,
    pub blackboard: BlackboardState,
    pub telemetry: TelemetrySnapshot,
    pub dirty: DirtyTracker,
}

impl CalmEngine {
    pub fn new(timeline: Timeline) -> Self {
        Self {
            mode: StudioMode::Scene3D,
            playing: false,
            timeline,
            blackboard: BlackboardState::default(),
            telemetry: TelemetrySnapshot::default(),
            dirty: DirtyTracker::new_dirty(),
        }
    }

    pub fn dispatch(&mut self, event: StudioEvent) {
        match event {
            StudioEvent::SwitchMode(mode) => {
                if self.mode != mode {
                    self.mode = mode;
                    self.dirty.mark_dirty();
                }
            }
            StudioEvent::TogglePlay => {
                self.playing = !self.playing;
                self.dirty.mark_dirty();
            }
            StudioEvent::StepFrames(delta) => {
                self.timeline.step_frame(delta);
                self.dirty.mark_dirty();
            }
            StudioEvent::SeekMs(ms) => {
                if self.timeline.playhead_ms != ms {
                    self.timeline.playhead_ms = ms;
                    self.dirty.mark_dirty();
                }
            }
            StudioEvent::UpdateMemoryTelemetry {
                peak_ram_mb,
                cpu_percent,
            } => {
                self.telemetry.peak_ram_mb = peak_ram_mb;
                self.telemetry.cpu_percent = cpu_percent;
                self.dirty.mark_dirty();
            }
        }
    }

    pub fn should_redraw(&mut self) -> bool {
        if self.playing {
            self.dirty.mark_dirty();
        }
        let redraw = self.dirty.poll_redraw();
        self.telemetry.dirty_redraws = self.dirty.redraw_count();
        self.telemetry.skipped_idle_frames = self.dirty.skipped_idle_frames();
        self.telemetry.last_patch_tokens = self.blackboard.last_patch_tokens;
        redraw
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn calm_engine_skips_idle_redraws_until_event_arrives() {
        let mut engine = CalmEngine::new(Timeline::new("calm", 60, 1920, 1080));
        assert!(engine.should_redraw()); // initial paint
        assert!(!engine.should_redraw()); // calm idle
        assert!(!engine.should_redraw()); // calm idle
        assert_eq!(engine.telemetry.skipped_idle_frames, 2);

        engine.dispatch(StudioEvent::SwitchMode(StudioMode::Lottie2D));
        assert!(engine.should_redraw()); // dirty triggered
        assert!(!engine.should_redraw()); // back to calm idle
    }
}
