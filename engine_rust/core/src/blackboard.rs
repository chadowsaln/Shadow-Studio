use serde::{Deserialize, Serialize};
use thiserror::Error;

use crate::timeline::{Clip, Timeline};

/// Specialized agents defined by the Kestrel Multi-Agent Architecture.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AgentRole {
    Manager,
    Designer,
    Sound,
    Marketing,
}

impl AgentRole {
    pub fn display_name(&self) -> &'static str {
        match self {
            AgentRole::Manager => "Manager Agent",
            AgentRole::Designer => "Designer & Editor Agent",
            AgentRole::Sound => "Sound & SFX Agent",
            AgentRole::Marketing => "Marketing & Trend Agent",
        }
    }

    /// Only the Designer agent is authorized to mutate visual timeline clips directly.
    pub fn can_edit_visual_timeline(&self) -> bool {
        matches!(self, AgentRole::Designer)
    }
}

/// Compact JSON Patch operation exchanged over the shared Blackboard.
/// Designed to stay well below the 1,000-token per-edit ceiling.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "op", rename_all = "snake_case")]
pub enum PatchOp {
    SetProjectPlan {
        summary: String,
        target_pacing_bpm: u16,
    },
    AddClip {
        track_id: String,
        clip: Clip,
    },
    RemoveClip {
        track_id: String,
        clip_id: String,
    },
    SetAudioSync {
        clip_id: String,
        gain_db: f32,
        reverb_mix: f32,
    },
    SetTrendBrief {
        hook_3s: String,
        pacing_note: String,
        palette_hex: Vec<String>,
    },
    AdvanceCursor {
        step_id: String,
    },
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct BlackboardPatch {
    pub author: AgentRole,
    pub revision: u64,
    pub ops: Vec<PatchOp>,
}

impl BlackboardPatch {
    /// Conservative token estimate (~4 chars per token) for enforcing the <1K token budget.
    pub fn estimate_tokens(&self) -> usize {
        let json = serde_json::to_string(self).unwrap_or_default();
        json.len().div_ceil(4)
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TrendBrief {
    pub hook_3s: String,
    pub pacing_note: String,
    pub palette_hex: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct BlackboardState {
    pub revision: u64,
    pub resume_cursor: String,
    pub project_summary: String,
    pub target_pacing_bpm: u16,
    pub trend_brief: Option<TrendBrief>,
    pub reverb_mix_by_clip: std::collections::BTreeMap<String, f32>,
    pub last_patch_tokens: usize,
}

impl Default for BlackboardState {
    fn default() -> Self {
        Self {
            revision: 0,
            resume_cursor: "init".to_string(),
            project_summary: String::new(),
            target_pacing_bpm: 120,
            trend_brief: None,
            reverb_mix_by_clip: std::collections::BTreeMap::new(),
            last_patch_tokens: 0,
        }
    }
}

#[derive(Debug, Error, PartialEq, Eq)]
pub enum BlackboardError {
    #[error("permission denied: {role:?} cannot execute visual timeline mutation")]
    PermissionDenied { role: AgentRole },
    #[error("token budget exceeded: patch uses ~{tokens} tokens (max 1000)")]
    TokenBudgetExceeded { tokens: usize },
    #[error("stale revision: expected {expected}, got {got}")]
    StaleRevision { expected: u64, got: u64 },
    #[error("track not found: {track_id}")]
    TrackNotFound { track_id: String },
}

impl BlackboardState {
    pub fn apply_patch(
        &mut self,
        patch: &BlackboardPatch,
        timeline: &mut Timeline,
    ) -> Result<(), BlackboardError> {
        let tokens = patch.estimate_tokens();
        if tokens > 1000 {
            return Err(BlackboardError::TokenBudgetExceeded { tokens });
        }
        if patch.revision != self.revision + 1 {
            return Err(BlackboardError::StaleRevision {
                expected: self.revision + 1,
                got: patch.revision,
            });
        }

        for op in &patch.ops {
            match op {
                PatchOp::SetProjectPlan {
                    summary,
                    target_pacing_bpm,
                } => {
                    self.project_summary = summary.clone();
                    self.target_pacing_bpm = *target_pacing_bpm;
                }
                PatchOp::AddClip { track_id, clip } => {
                    if !patch.author.can_edit_visual_timeline() {
                        return Err(BlackboardError::PermissionDenied { role: patch.author });
                    }
                    let track = timeline
                        .tracks
                        .iter_mut()
                        .find(|t| t.id == *track_id)
                        .ok_or_else(|| BlackboardError::TrackNotFound {
                            track_id: track_id.clone(),
                        })?;
                    track.clips.push(clip.clone());
                }
                PatchOp::RemoveClip { track_id, clip_id } => {
                    if !patch.author.can_edit_visual_timeline() {
                        return Err(BlackboardError::PermissionDenied { role: patch.author });
                    }
                    let track = timeline
                        .tracks
                        .iter_mut()
                        .find(|t| t.id == *track_id)
                        .ok_or_else(|| BlackboardError::TrackNotFound {
                            track_id: track_id.clone(),
                        })?;
                    track.clips.retain(|c| c.id != *clip_id);
                }
                PatchOp::SetAudioSync {
                    clip_id,
                    gain_db,
                    reverb_mix,
                } => {
                    for track in &mut timeline.tracks {
                        for clip in &mut track.clips {
                            if clip.id == *clip_id {
                                clip.gain_db = *gain_db;
                            }
                        }
                    }
                    self.reverb_mix_by_clip
                        .insert(clip_id.clone(), reverb_mix.clamp(0.0, 1.0));
                }
                PatchOp::SetTrendBrief {
                    hook_3s,
                    pacing_note,
                    palette_hex,
                } => {
                    self.trend_brief = Some(TrendBrief {
                        hook_3s: hook_3s.clone(),
                        pacing_note: pacing_note.clone(),
                        palette_hex: palette_hex.clone(),
                    });
                }
                PatchOp::AdvanceCursor { step_id } => {
                    self.resume_cursor = step_id.clone();
                }
            }
        }

        self.revision = patch.revision;
        self.last_patch_tokens = tokens;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::timeline::{Track, TrackKind};

    #[test]
    fn enforces_designer_permission_and_token_budget() {
        let mut tl = Timeline::new("bb-test", 60, 1920, 1080);
        tl.tracks.push(Track {
            id: "v1".into(),
            name: "V1".into(),
            kind: TrackKind::Video,
            muted: false,
            solo: false,
            clips: vec![],
        });
        let mut bb = BlackboardState::default();

        // Marketing cannot edit visual timeline directly.
        let illegal_patch = BlackboardPatch {
            author: AgentRole::Marketing,
            revision: 1,
            ops: vec![PatchOp::AddClip {
                track_id: "v1".into(),
                clip: Clip {
                    id: "c1".into(),
                    name: "Intro".into(),
                    source_path: None,
                    proxy_path: None,
                    start_ms: 0,
                    duration_ms: 3000,
                    gain_db: 0.0,
                    muted: false,
                    metadata: serde_json::json!({}),
                },
            }],
        };
        assert_eq!(
            bb.apply_patch(&illegal_patch, &mut tl),
            Err(BlackboardError::PermissionDenied {
                role: AgentRole::Marketing
            })
        );

        // Designer succeeds and stays far below 1K tokens.
        let designer_patch = BlackboardPatch {
            author: AgentRole::Designer,
            revision: 1,
            ops: illegal_patch.ops,
        };
        assert!(designer_patch.estimate_tokens() < 200);
        bb.apply_patch(&designer_patch, &mut tl)
            .expect("designer patch applies");
        assert_eq!(tl.tracks[0].clips.len(), 1);
        assert_eq!(bb.revision, 1);
    }
}
