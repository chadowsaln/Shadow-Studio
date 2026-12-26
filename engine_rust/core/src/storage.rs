//! Crash-safe local-first project persistence (`.kadr.json`).
//!
//! Implements the hexagonal `ProjectStorePort` using atomic temp-file writes
//! followed by rename, so a crash mid-save cannot corrupt the user's project.
//! Credentials / API keys are deliberately EXCLUDED from `KadrProjectFile`.

use std::fs;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use crate::command::EventLog;
use crate::ports::{PortError, ProjectStorePort};
use crate::saas::{AspectPreset, BrandKit, ReviewComment};
use crate::timeline::{StudioMode, Timeline};

/// Current schema version for `.kadr.json` migration safety.
pub const PROJECT_SCHEMA_VERSION: u32 = 1;

/// Serializable project snapshot (strictly zero API keys or secrets).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct KadrProjectFile {
    pub schema_version: u32,
    pub mode: StudioMode,
    pub aspect_preset: AspectPreset,
    pub theme_dark: bool,
    pub timeline: Timeline,
    pub brand_kit: BrandKit,
    pub review_comments: Vec<ReviewComment>,
    pub event_log: EventLog,
}

impl KadrProjectFile {
    pub fn to_json_pretty(&self) -> Result<String, PortError> {
        serde_json::to_string_pretty(self).map_err(|e| PortError::Io(e.to_string()))
    }

    pub fn from_json(raw: &str) -> Result<Self, PortError> {
        let parsed: Self = serde_json::from_str(raw).map_err(|e| PortError::Io(e.to_string()))?;
        if parsed.schema_version == 0 || parsed.schema_version > PROJECT_SCHEMA_VERSION {
            return Err(PortError::Io(format!(
                "unsupported project schema_version: {}",
                parsed.schema_version
            )));
        }
        Ok(parsed)
    }
}

/// Atomic filesystem adapter implementing `ProjectStorePort`.
#[derive(Debug, Clone)]
pub struct LocalFileProjectStore {
    root_dir: PathBuf,
}

impl LocalFileProjectStore {
    pub fn new(root_dir: impl Into<PathBuf>) -> Self {
        Self {
            root_dir: root_dir.into(),
        }
    }

    fn path_for(&self, project_id: &str) -> Result<PathBuf, PortError> {
        // Prevent path traversal in project_id.
        let safe = project_id
            .chars()
            .filter(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_')
            .collect::<String>();
        if safe.is_empty() {
            return Err(PortError::Io("invalid empty project_id".into()));
        }
        Ok(self.root_dir.join(format!("{safe}.kadr.json")))
    }

    /// Write JSON atomically to `target` using a sibling `.tmp` file + rename.
    pub fn atomic_write(target: &Path, content: &str) -> Result<(), PortError> {
        if let Some(parent) = target.parent() {
            if !parent.as_os_str().is_empty() {
                fs::create_dir_all(parent).map_err(|e| PortError::Io(e.to_string()))?;
            }
        }
        let tmp = target.with_extension("kadr.json.tmp");
        fs::write(&tmp, content.as_bytes()).map_err(|e| PortError::Io(e.to_string()))?;
        fs::rename(&tmp, target).map_err(|e| PortError::Io(e.to_string()))?;
        Ok(())
    }
}

impl ProjectStorePort for LocalFileProjectStore {
    fn save_manifest(&mut self, project_id: &str, json: &str) -> Result<(), PortError> {
        let target = self.path_for(project_id)?;
        Self::atomic_write(&target, json)
    }

    fn load_manifest(&self, project_id: &str) -> Result<String, PortError> {
        let target = self.path_for(project_id)?;
        if !target.exists() {
            return Err(PortError::NotFound(target.display().to_string()));
        }
        fs::read_to_string(&target).map_err(|e| PortError::Io(e.to_string()))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn local_store_round_trips_project_atomically_and_blocks_traversal() {
        let tmp_dir = std::env::temp_dir().join(format!(
            "kadr_store_test_{}_{}",
            std::process::id(),
            PROJECT_SCHEMA_VERSION
        ));
        let _ = fs::remove_dir_all(&tmp_dir);
        let mut store = LocalFileProjectStore::new(&tmp_dir);

        let proj = KadrProjectFile {
            schema_version: PROJECT_SCHEMA_VERSION,
            mode: StudioMode::Scene3D,
            aspect_preset: AspectPreset::Vertical9x16,
            theme_dark: true,
            timeline: Timeline::new("Test Reel", 60, 1080, 1920),
            brand_kit: BrandKit::default(),
            review_comments: vec![ReviewComment {
                id: 1,
                author: "QA".into(),
                timestamp_ms: 1500,
                body: "Nice hook".into(),
                resolved: false,
            }],
            event_log: EventLog::default(),
        };

        let raw = proj.to_json_pretty().expect("serialize");
        store.save_manifest("demo_proj", &raw).expect("save");
        let loaded_raw = store.load_manifest("demo_proj").expect("load");
        let loaded = KadrProjectFile::from_json(&loaded_raw).expect("parse");
        assert_eq!(loaded.timeline.project_name, "Test Reel");
        assert_eq!(loaded.aspect_preset, AspectPreset::Vertical9x16);
        assert!(loaded.theme_dark);

        // Traversal chars stripped safely; pure punctuation rejected.
        assert!(store.save_manifest("../../..", "{}").is_err());

        let _ = fs::remove_dir_all(&tmp_dir);
    }

    #[test]
    fn rejects_unsupported_schema_version() {
        let bad = r#"{"schema_version":999}"#;
        assert!(KadrProjectFile::from_json(bad).is_err());
    }
}
