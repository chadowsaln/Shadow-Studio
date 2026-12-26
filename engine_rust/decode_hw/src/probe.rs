//! Safe, zero-shell-interpolation FFprobe metadata probing and frame extraction.
//!
//! Zero extra crate dependencies: invokes system `ffprobe` / `ffmpeg` via
//! `std::process::Command::arg` arrays and parses `key=value` output cleanly.

use std::path::{Path, PathBuf};
use std::process::Command;

use serde::{Deserialize, Serialize};

use crate::DecodeError;

/// Parsed media container metadata returned by `probe_media()`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct MediaMetadata {
    pub path: String,
    pub duration_ms: u64,
    pub width: u32,
    pub height: u32,
    pub fps: f32,
    pub video_codec: Option<String>,
    pub audio_codec: Option<String>,
    pub has_audio: bool,
    pub size_bytes: u64,
}

pub fn ffmpeg_available() -> bool {
    Command::new("ffmpeg")
        .arg("-version")
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false)
}

pub fn ffprobe_available() -> bool {
    Command::new("ffprobe")
        .arg("-version")
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false)
}

fn parse_fps_ratio(raw: &str) -> f32 {
    if let Some((num, den)) = raw.split_once('/') {
        let n: f32 = num.trim().parse().unwrap_or(0.0);
        let d: f32 = den.trim().parse().unwrap_or(1.0);
        if d > 0.0 {
            return n / d;
        }
    }
    raw.trim().parse().unwrap_or(0.0)
}

/// Probe a real media file using `ffprobe` (pure arg array, zero shell).
pub fn probe_media(path: &Path) -> Result<MediaMetadata, DecodeError> {
    if !path.exists() {
        return Err(DecodeError::SourceMissing(path.to_path_buf()));
    }
    let output = Command::new("ffprobe")
        .args([
            "-v",
            "error",
            "-show_entries",
            "format=duration,size:stream=codec_type,codec_name,width,height,avg_frame_rate",
            "-of",
            "default=noprint_wrappers=1",
        ])
        .arg(path)
        .output()
        .map_err(|e| DecodeError::FfmpegUnavailable(e.to_string()))?;

    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr);
        return Err(DecodeError::ProxyFailed(format!(
            "ffprobe failed: {}",
            stderr.trim()
        )));
    }

    let text = String::from_utf8_lossy(&output.stdout);
    let mut duration_ms = 0u64;
    let mut size_bytes = 0u64;
    let mut width = 0u32;
    let mut height = 0u32;
    let mut fps = 0.0f32;
    let mut video_codec: Option<String> = None;
    let mut audio_codec: Option<String> = None;
    let mut current_type = String::new();
    let mut last_codec = String::new();

    for line in text.lines() {
        let Some((k, v)) = line.split_once('=') else {
            continue;
        };
        let key = k.trim();
        let val = v.trim();
        match key {
            "duration" => {
                if let Ok(secs) = val.parse::<f64>() {
                    duration_ms = (secs * 1000.0).round() as u64;
                }
            }
            "size" => {
                size_bytes = val.parse().unwrap_or(0);
            }
            "codec_name" => {
                last_codec = val.to_string();
                if current_type == "video" && video_codec.is_none() {
                    video_codec = Some(val.to_string());
                } else if current_type == "audio" && audio_codec.is_none() {
                    audio_codec = Some(val.to_string());
                }
            }
            "codec_type" => {
                current_type = val.to_string();
                if current_type == "video" && video_codec.is_none() && !last_codec.is_empty() {
                    video_codec = Some(last_codec.clone());
                } else if current_type == "audio" && audio_codec.is_none() && !last_codec.is_empty()
                {
                    audio_codec = Some(last_codec.clone());
                }
                last_codec.clear();
            }
            "width" if width == 0 => width = val.parse().unwrap_or(0),
            "height" if height == 0 => height = val.parse().unwrap_or(0),
            "avg_frame_rate" if fps == 0.0 && val != "0/0" => fps = parse_fps_ratio(val),
            _ => {}
        }
    }

    Ok(MediaMetadata {
        path: path.to_string_lossy().to_string(),
        duration_ms,
        width,
        height,
        fps,
        video_codec,
        has_audio: audio_codec.is_some(),
        audio_codec,
        size_bytes,
    })
}

/// Extract a single PNG frame at `timestamp_ms` from `input` into `output`.
pub fn extract_frame_png(
    input: &Path,
    timestamp_ms: u64,
    output: &Path,
) -> Result<PathBuf, DecodeError> {
    if !input.exists() {
        return Err(DecodeError::SourceMissing(input.to_path_buf()));
    }
    let ts_secs = format!("{:.3}", timestamp_ms as f64 / 1000.0);
    let status = Command::new("ffmpeg")
        .args(["-y", "-hide_banner", "-loglevel", "error", "-ss"])
        .arg(&ts_secs)
        .arg("-i")
        .arg(input)
        .args(["-frames:v", "1"])
        .arg(output)
        .status()
        .map_err(|e| DecodeError::FfmpegUnavailable(e.to_string()))?;
    if !status.success() {
        return Err(DecodeError::ProxyFailed(format!(
            "frame extract failed with status {status}"
        )));
    }
    Ok(output.to_path_buf())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{HardwareDecoder, HwBackend, ProxyProfile};
    use std::fs;

    #[test]
    fn parse_fps_ratio_handles_ntsc_and_integer() {
        assert!((parse_fps_ratio("30000/1001") - 29.97).abs() < 0.01);
        assert!((parse_fps_ratio("60/1") - 60.0).abs() < 0.001);
        assert_eq!(parse_fps_ratio("0/0"), 0.0);
    }

    #[test]
    fn probe_and_proxy_real_synthetic_mp4() {
        if !ffmpeg_available() || !ffprobe_available() {
            return;
        }
        let dir = std::env::temp_dir().join(format!("kadr_media_probe_{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).expect("mkdir");

        let src = dir.join("sample.mp4");
        let proxy = dir.join("sample.proxy.mp4");
        let frame = dir.join("frame.png");

        // Generate a real 1-second 320x180 H.264 MP4 + silent AAC audio
        let status = Command::new("ffmpeg")
            .args([
                "-y", "-hide_banner", "-loglevel", "error",
                "-f", "lavfi", "-i", "testsrc=size=320x180:rate=30:duration=1",
                "-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo",
                "-t", "1",
                "-c:v", "libx264", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-shortest",
            ])
            .arg(&src)
            .status()
            .expect("ffmpeg synth");
        assert!(status.success(), "synthetic mp4 generation failed");

        let meta = probe_media(&src).expect("probe");
        assert_eq!(meta.width, 320);
        assert_eq!(meta.height, 180);
        assert!((meta.fps - 30.0).abs() < 0.5);
        assert!(meta.duration_ms >= 900 && meta.duration_ms <= 1200);
        assert_eq!(meta.video_codec.as_deref(), Some("h264"));
        assert!(meta.has_audio);

        let dec = HardwareDecoder::with_backend(
            HwBackend::SoftwareFallback,
            ProxyProfile {
                height: 180,
                intra_only: true,
                crf: 28,
                low_priority: true,
            },
        );
        dec.generate_proxy(&src, &proxy).expect("proxy");
        assert!(proxy.exists() && fs::metadata(&proxy).expect("stat").len() > 0);

        extract_frame_png(&src, 500, &frame).expect("frame");
        assert!(frame.exists() && fs::metadata(&frame).expect("stat").len() > 0);

        let _ = fs::remove_dir_all(&dir);
    }
}
