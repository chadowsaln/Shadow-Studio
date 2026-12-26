//! Competitive SaaS capabilities for Kestrel Rust Studio:
//! - Brand Kits (VEED / CapCut-style centralized governance)
//! - Auto-Reframe Aspect Presets (16:9, 9:16, 1:1, 4:5)
//! - Transcript Filler & Silence Detection (Descript-style EN + AR cleanup)
//! - Shorts/Reels Virality Scoring (OpusClip-style pacing & hook audit)
//! - Timecode Review Comments (Frame.io-style collaborative feedback)

use serde::{Deserialize, Serialize};

use crate::timeline::Timeline;

/// Centralized brand identity enforced across all team exports.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct BrandKit {
    pub name: String,
    pub primary_hex: String,
    pub accent_hex: String,
    pub font_family: String,
    pub watermark_enabled: bool,
    pub target_lufs: f32,
    pub safe_margin_pct: u8,
}

impl Default for BrandKit {
    fn default() -> Self {
        Self {
            name: "KADR Brand".into(),
            primary_hex: "#38BDF8".into(),
            accent_hex: "#34D399".into(),
            font_family: "Inter".into(),
            watermark_enabled: true,
            target_lufs: -14.0,
            safe_margin_pct: 8,
        }
    }
}

/// Target delivery aspect ratios for multi-platform auto-reframing.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AspectPreset {
    Landscape16x9,
    Vertical9x16,
    Square1x1,
    Portrait4x5,
}

impl AspectPreset {
    pub fn all() -> &'static [AspectPreset] {
        &[
            AspectPreset::Landscape16x9,
            AspectPreset::Vertical9x16,
            AspectPreset::Square1x1,
            AspectPreset::Portrait4x5,
        ]
    }

    pub fn display_name(&self) -> &'static str {
        match self {
            AspectPreset::Landscape16x9 => "16:9 YouTube",
            AspectPreset::Vertical9x16 => "9:16 Reels / TikTok",
            AspectPreset::Square1x1 => "1:1 Square",
            AspectPreset::Portrait4x5 => "4:5 Feed",
        }
    }

    pub fn short_label(&self) -> &'static str {
        match self {
            AspectPreset::Landscape16x9 => "16:9",
            AspectPreset::Vertical9x16 => "9:16",
            AspectPreset::Square1x1 => "1:1",
            AspectPreset::Portrait4x5 => "4:5",
        }
    }

    /// Output `(width, height)` for a 1080p-class base target.
    pub fn dimensions_1080(&self) -> (u32, u32) {
        match self {
            AspectPreset::Landscape16x9 => (1920, 1080),
            AspectPreset::Vertical9x16 => (1080, 1920),
            AspectPreset::Square1x1 => (1080, 1080),
            AspectPreset::Portrait4x5 => (1080, 1350),
        }
    }
}

/// A word/sentence segment from an audio/video transcript.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TranscriptSegment {
    pub id: String,
    pub start_ms: u64,
    pub end_ms: u64,
    pub speaker: String,
    pub text: String,
}

/// Reason a segment or gap was flagged for optional automated cutting.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CleanupKind {
    FillerWord(String),
    SilenceGap,
}

/// Suggested transcript-driven cut range (Descript-style).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CleanupSuggestion {
    pub start_ms: u64,
    pub end_ms: u64,
    pub kind: CleanupKind,
    pub reason: String,
}

const EN_FILLERS: &[&str] = &["um", "uh", "erm", "hmm", "uhh", "umm"];
const AR_FILLERS: &[&str] = &["امم", "آه", "ااه", "يعني"];

/// Scan transcript segments for English/Arabic filler words and dead-air gaps
/// longer than `min_silence_ms`.
pub fn detect_fillers_and_silences(
    segments: &[TranscriptSegment],
    min_silence_ms: u64,
) -> Vec<CleanupSuggestion> {
    let mut out = Vec::new();
    let mut prev_end: Option<u64> = None;

    for seg in segments {
        if let Some(pe) = prev_end {
            if seg.start_ms > pe {
                let gap = seg.start_ms - pe;
                if gap >= min_silence_ms {
                    out.push(CleanupSuggestion {
                        start_ms: pe,
                        end_ms: seg.start_ms,
                        kind: CleanupKind::SilenceGap,
                        reason: format!("Dead air gap ({gap} ms)"),
                    });
                }
            }
        }
        prev_end = Some(prev_end.map_or(seg.end_ms, |pe| pe.max(seg.end_ms)));

        for raw_word in seg.text.split_whitespace() {
            let cleaned = raw_word
                .trim_matches(|c: char| !c.is_alphanumeric())
                .to_lowercase();
            let is_en = EN_FILLERS.contains(&cleaned.as_str());
            let is_ar = AR_FILLERS.contains(&cleaned.as_str());
            if is_en || is_ar {
                out.push(CleanupSuggestion {
                    start_ms: seg.start_ms,
                    end_ms: seg.end_ms,
                    kind: CleanupKind::FillerWord(cleaned.clone()),
                    reason: format!("Filler word \"{cleaned}\" in {}", seg.speaker),
                });
            }
        }
    }

    out
}

/// Algorithmic retention / virality assessment for short-form repurposing.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ViralScoreReport {
    pub score: u8,
    pub hook_strength: u8,
    pub pacing_score: u8,
    pub duration_score: u8,
    pub clip_count: usize,
    pub total_duration_ms: u64,
    pub recommendation: String,
}

/// Evaluate a timeline against short-form retention heuristics (OpusClip-style).
pub fn score_timeline_for_shorts(timeline: &Timeline) -> ViralScoreReport {
    let total_ms = timeline.duration_ms();
    let mut clips: Vec<(u64, u64)> = timeline
        .tracks
        .iter()
        .filter(|t| !t.muted)
        .flat_map(|t| t.clips.iter())
        .filter(|c| !c.muted)
        .map(|c| (c.start_ms, c.end_ms()))
        .collect();
    clips.sort_by_key(|c| c.0);

    let clip_count = clips.len();
    if clip_count == 0 || total_ms == 0 {
        return ViralScoreReport {
            score: 0,
            hook_strength: 0,
            pacing_score: 0,
            duration_score: 0,
            clip_count: 0,
            total_duration_ms: 0,
            recommendation: "Add at least one active clip to evaluate short-form retention."
                .into(),
        };
    }

    // Hook strength: active clip starts within the first 500ms & first cut happens quickly.
    let first_start = clips[0].0;
    let hook_strength: u8 = if first_start == 0 {
        92
    } else if first_start <= 500 {
        78
    } else if first_start <= 1_500 {
        55
    } else {
        30
    };

    // Pacing score: ideal cut density is ~1.5s–4.0s average segment length.
    let avg_seg_ms = total_ms / clip_count.max(1) as u64;
    let pacing_score: u8 = if (1_500..=4_000).contains(&avg_seg_ms) {
        95
    } else if (800..=6_000).contains(&avg_seg_ms) {
        78
    } else if avg_seg_ms < 800 {
        60
    } else {
        48
    };

    // Duration score: 15s–60s is the prime Reels/Shorts/TikTok window.
    let duration_score: u8 = if (15_000..=60_000).contains(&total_ms) {
        94
    } else if (8_000..=90_000).contains(&total_ms) {
        76
    } else if total_ms < 8_000 {
        52
    } else {
        58
    };

    let score = ((hook_strength as u32 * 40 + pacing_score as u32 * 35 + duration_score as u32 * 25)
        / 100) as u8;

    let recommendation = if duration_score < 70 && total_ms > 60_000 {
        "Trim or auto-clip into 30–60s vertical highlights for stronger completion rate.".into()
    } else if pacing_score < 70 {
        "Add B-roll or kinetic cuts every 1.8–3.5s to tighten pacing.".into()
    } else if hook_strength < 75 {
        "Trim dead intro space so the visual hook hits inside the first 0.5s.".into()
    } else {
        "Strong retention profile — ready for 9:16 export with kinetic captions.".into()
    };

    ViralScoreReport {
        score,
        hook_strength,
        pacing_score,
        duration_score,
        clip_count,
        total_duration_ms: total_ms,
        recommendation,
    }
}

/// Timecode-pinned review comment (Frame.io-style SaaS collaboration).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReviewComment {
    pub id: u64,
    pub author: String,
    pub timestamp_ms: u64,
    pub body: String,
    pub resolved: bool,
}

fn format_caption_ts(ms: u64, sep: char) -> String {
    let hrs = ms / 3_600_000;
    let mins = (ms % 3_600_000) / 60_000;
    let secs = (ms % 60_000) / 1_000;
    let rem = ms % 1_000;
    format!("{hrs:02}:{mins:02}:{secs:02}{sep}{rem:03}")
}

/// Export transcript segments as standard SubRip (`.srt`) supporting UTF-8 AR/EN.
pub fn export_srt(segments: &[TranscriptSegment]) -> String {
    let mut out = String::new();
    for (idx, seg) in segments.iter().enumerate() {
        out.push_str(&format!(
            "{}\n{} --> {}\n{}\n\n",
            idx + 1,
            format_caption_ts(seg.start_ms, ','),
            format_caption_ts(seg.end_ms.max(seg.start_ms + 100), ','),
            seg.text.trim()
        ));
    }
    out
}

/// Export transcript segments as WebVTT (`.vtt`) supporting UTF-8 AR/EN.
pub fn export_vtt(segments: &[TranscriptSegment]) -> String {
    let mut out = String::from("WEBVTT\n\n");
    for seg in segments {
        out.push_str(&format!(
            "{} --> {}\n{}\n\n",
            format_caption_ts(seg.start_ms, '.'),
            format_caption_ts(seg.end_ms.max(seg.start_ms + 100), '.'),
            seg.text.trim()
        ));
    }
    out
}

/// Convert suggested silence/filler cut ranges into non-overlapping kept `(start_ms, end_ms)`
/// spans ready for FFmpeg `trim`/`concat` auto-cut pipelines.
pub fn build_keep_ranges(total_ms: u64, cuts: &[CleanupSuggestion]) -> Vec<(u64, u64)> {
    if total_ms == 0 {
        return Vec::new();
    }
    let mut sorted: Vec<(u64, u64)> = cuts
        .iter()
        .filter(|c| c.end_ms > c.start_ms && c.start_ms < total_ms)
        .map(|c| (c.start_ms, c.end_ms.min(total_ms)))
        .collect();
    sorted.sort_by_key(|r| r.0);

    let mut merged: Vec<(u64, u64)> = Vec::new();
    for (s, e) in sorted {
        if let Some(last) = merged.last_mut() {
            if s <= last.1 {
                last.1 = last.1.max(e);
                continue;
            }
        }
        merged.push((s, e));
    }

    let mut keep = Vec::new();
    let mut cursor = 0u64;
    for (cs, ce) in merged {
        if cs > cursor {
            keep.push((cursor, cs));
        }
        cursor = cursor.max(ce);
    }
    if cursor < total_ms {
        keep.push((cursor, total_ms));
    }
    keep
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::timeline::{Clip, Track, TrackKind};

    fn sample_timeline(clip_ranges: &[(u64, u64)]) -> Timeline {
        let mut tl = Timeline::new("SaaS Test", 60, 1920, 1080);
        let clips = clip_ranges
            .iter()
            .enumerate()
            .map(|(i, (s, e))| Clip {
                id: format!("c{i}"),
                name: format!("Clip {i}"),
                source_path: None,
                proxy_path: None,
                start_ms: *s,
                duration_ms: e - s,
                gain_db: 0.0,
                muted: false,
                metadata: serde_json::json!({}),
            })
            .collect();
        tl.tracks.push(Track {
            id: "v1".into(),
            name: "Video 1".into(),
            kind: TrackKind::Video,
            muted: false,
            solo: false,
            clips,
        });
        tl
    }

    #[test]
    fn brand_kit_defaults_match_kestrel_palette() {
        let kit = BrandKit::default();
        assert_eq!(kit.name, "KADR Brand");
        assert_eq!(kit.primary_hex, "#38BDF8");
        assert_eq!(kit.target_lufs, -14.0);
        assert!(kit.watermark_enabled);
    }

    #[test]
    fn aspect_presets_return_expected_1080p_dimensions() {
        assert_eq!(AspectPreset::Landscape16x9.dimensions_1080(), (1920, 1080));
        assert_eq!(AspectPreset::Vertical9x16.dimensions_1080(), (1080, 1920));
        assert_eq!(AspectPreset::Square1x1.dimensions_1080(), (1080, 1080));
        assert_eq!(AspectPreset::Portrait4x5.dimensions_1080(), (1080, 1350));
    }

    #[test]
    fn detects_english_arabic_fillers_and_silence_gaps() {
        let segs = vec![
            TranscriptSegment {
                id: "s1".into(),
                start_ms: 0,
                end_ms: 1500,
                speaker: "Host".into(),
                text: "So um welcome to our studio".into(),
            },
            TranscriptSegment {
                id: "s2".into(),
                start_ms: 2600,
                end_ms: 4200,
                speaker: "Guest".into(),
                text: "يعني التجربة سريعة جداً".into(),
            },
        ];
        let found = detect_fillers_and_silences(&segs, 700);
        assert_eq!(found.len(), 3);
        assert!(matches!(found[0].kind, CleanupKind::FillerWord(ref w) if w == "um"));
        assert!(matches!(found[1].kind, CleanupKind::SilenceGap));
        assert!(matches!(found[2].kind, CleanupKind::FillerWord(ref w) if w == "يعني"));
    }

    #[test]
    fn virality_score_rewards_tight_short_form_cuts() {
        let tight = sample_timeline(&[
            (0, 3_000),
            (3_000, 6_000),
            (6_000, 9_000),
            (9_000, 12_000),
            (12_000, 15_000),
            (15_000, 18_000),
        ]);
        let report = score_timeline_for_shorts(&tight);
        assert!(report.score >= 90, "expected >= 90, got {}", report.score);

        let empty = Timeline::new("Empty", 60, 1920, 1080);
        assert_eq!(score_timeline_for_shorts(&empty).score, 0);
    }

    #[test]
    fn review_comment_serializes_cleanly() {
        let c = ReviewComment {
            id: 1,
            author: "Reviewer".into(),
            timestamp_ms: 12_500,
            body: "Tighten cut before chorus".into(),
            resolved: false,
        };
        let json = serde_json::to_string(&c).expect("serialize");
        let back: ReviewComment = serde_json::from_str(&json).expect("deserialize");
        assert_eq!(back, c);
    }

    #[test]
    fn srt_vtt_export_and_keep_ranges_work() {
        let segs = vec![
            TranscriptSegment {
                id: "1".into(),
                start_ms: 0,
                end_ms: 1500,
                speaker: "Host".into(),
                text: "مرحباً بكم في كادر".into(),
            },
            TranscriptSegment {
                id: "2".into(),
                start_ms: 2500,
                end_ms: 4000,
                speaker: "Host".into(),
                text: "Welcome to KADR".into(),
            },
        ];
        let srt = export_srt(&segs);
        assert!(srt.contains("00:00:00,000 --> 00:00:01,500"));
        assert!(srt.contains("مرحباً بكم في كادر"));

        let vtt = export_vtt(&segs);
        assert!(vtt.starts_with("WEBVTT\n\n"));
        assert!(vtt.contains("00:00:02.500 --> 00:00:04.000"));

        let cuts = vec![
            CleanupSuggestion {
                start_ms: 1500,
                end_ms: 2500,
                kind: CleanupKind::SilenceGap,
                reason: "gap".into(),
            },
            CleanupSuggestion {
                start_ms: 2200,
                end_ms: 2700,
                kind: CleanupKind::SilenceGap,
                reason: "overlap".into(),
            },
        ];
        assert_eq!(build_keep_ranges(5000, &cuts), vec![(0, 1500), (2700, 5000)]);
    }
}
