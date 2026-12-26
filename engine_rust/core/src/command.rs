//! CQRS / Event Sourcing foundation for KADR:
//! - Immutable, versioned `DomainEvent` records with monotonic sequence IDs.
//! - Real `EventLog` supporting deterministic Undo / Redo and JSON snapshot round-trips.
//! - Zero UI or network I/O dependencies (strict pure domain boundary).

use serde::{Deserialize, Serialize};

use crate::saas::AspectPreset;
use crate::timeline::StudioMode;

/// Snapshot of undoable studio state fields managed by `EventLog`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct EditableStateSnapshot {
    pub mode: StudioMode,
    pub aspect: AspectPreset,
    pub playhead_ms: u64,
    pub brand_name: String,
    pub watermark_enabled: bool,
    pub safe_margin_pct: u8,
}

/// Immutable event recorded for every reversible user/agent action.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DomainEvent {
    pub seq: u64,
    pub actor: String,
    pub label: String,
    pub before: EditableStateSnapshot,
    pub after: EditableStateSnapshot,
}

/// Append-only event history with bounded memory and cursor-based Undo/Redo.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct EventLog {
    events: Vec<DomainEvent>,
    /// Index pointing to the number of applied events (`0..=events.len()`).
    cursor: usize,
    next_seq: u64,
    max_events: usize,
}

impl Default for EventLog {
    fn default() -> Self {
        Self::new(500)
    }
}

impl EventLog {
    pub fn new(max_events: usize) -> Self {
        Self {
            events: Vec::new(),
            cursor: 0,
            next_seq: 1,
            max_events: max_events.max(1),
        }
    }

    /// Record a new reversible action. Drops any stale redo branch beyond `cursor`.
    pub fn record(
        &mut self,
        actor: impl Into<String>,
        label: impl Into<String>,
        before: EditableStateSnapshot,
        after: EditableStateSnapshot,
    ) -> Option<u64> {
        if before == after {
            return None;
        }
        if self.cursor < self.events.len() {
            self.events.truncate(self.cursor);
        }
        let seq = self.next_seq;
        self.next_seq += 1;
        self.events.push(DomainEvent {
            seq,
            actor: actor.into(),
            label: label.into(),
            before,
            after,
        });
        if self.events.len() > self.max_events {
            let overflow = self.events.len() - self.max_events;
            self.events.drain(0..overflow);
        }
        self.cursor = self.events.len();
        Some(seq)
    }

    pub fn can_undo(&self) -> bool {
        self.cursor > 0
    }

    pub fn can_redo(&self) -> bool {
        self.cursor < self.events.len()
    }

    pub fn peek_undo_label(&self) -> Option<&str> {
        if self.cursor == 0 {
            None
        } else {
            self.events.get(self.cursor - 1).map(|e| e.label.as_str())
        }
    }

    pub fn peek_redo_label(&self) -> Option<&str> {
        self.events.get(self.cursor).map(|e| e.label.as_str())
    }

    pub fn len(&self) -> usize {
        self.events.len()
    }

    pub fn is_empty(&self) -> bool {
        self.events.is_empty()
    }

    pub fn cursor(&self) -> usize {
        self.cursor
    }

    /// Step backward one event and return `(label, snapshot_to_restore)`.
    pub fn undo(&mut self) -> Option<(&str, &EditableStateSnapshot)> {
        if self.cursor == 0 {
            return None;
        }
        self.cursor -= 1;
        let ev = &self.events[self.cursor];
        Some((ev.label.as_str(), &ev.before))
    }

    /// Step forward one event and return `(label, snapshot_to_restore)`.
    pub fn redo(&mut self) -> Option<(&str, &EditableStateSnapshot)> {
        if self.cursor >= self.events.len() {
            return None;
        }
        let ev = &self.events[self.cursor];
        self.cursor += 1;
        Some((ev.label.as_str(), &ev.after))
    }

    /// Serialize the full event log for local-first `.kadr` persistence.
    pub fn to_json(&self) -> Result<String, serde_json::Error> {
        serde_json::to_string_pretty(self)
    }

    /// Restore an event log from JSON.
    pub fn from_json(raw: &str) -> Result<Self, serde_json::Error> {
        let mut parsed: Self = serde_json::from_str(raw)?;
        parsed.cursor = parsed.cursor.min(parsed.events.len());
        Ok(parsed)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn snap(mode: StudioMode, aspect: AspectPreset, name: &str) -> EditableStateSnapshot {
        EditableStateSnapshot {
            mode,
            aspect,
            playhead_ms: 0,
            brand_name: name.into(),
            watermark_enabled: true,
            safe_margin_pct: 8,
        }
    }

    #[test]
    fn undo_redo_and_branch_truncation_work() {
        let mut log = EventLog::new(10);
        let s0 = snap(StudioMode::Scene3D, AspectPreset::Landscape16x9, "KADR");
        let s1 = snap(StudioMode::Scene3D, AspectPreset::Vertical9x16, "KADR");
        let s2 = snap(StudioMode::SoundStudio, AspectPreset::Vertical9x16, "KADR");
        let s3 = snap(StudioMode::Lottie2D, AspectPreset::Square1x1, "Brand X");

        assert!(log.record("user", "no-op", s0.clone(), s0.clone()).is_none());
        log.record("user", "reframe 9:16", s0.clone(), s1.clone());
        log.record("user", "switch audio", s1.clone(), s2.clone());
        assert_eq!(log.len(), 2);
        assert!(log.can_undo());
        assert!(!log.can_redo());

        let (lbl, restored) = log.undo().expect("undo 1");
        assert_eq!(lbl, "switch audio");
        assert_eq!(restored, &s1);
        assert!(log.can_redo());

        // Recording a new branch discards the redo entry ("switch audio").
        log.record("user", "reframe 1:1", s1.clone(), s3.clone());
        assert!(!log.can_redo());
        assert_eq!(log.len(), 2);

        let (_, back) = log.undo().expect("undo branch");
        assert_eq!(back, &s1);
        let (_, fwd) = log.redo().expect("redo branch");
        assert_eq!(fwd, &s3);
    }

    #[test]
    fn event_log_respects_max_capacity_and_round_trips_json() {
        let mut log = EventLog::new(2);
        let a = snap(StudioMode::Scene3D, AspectPreset::Landscape16x9, "A");
        let b = snap(StudioMode::Scene3D, AspectPreset::Vertical9x16, "B");
        let c = snap(StudioMode::Scene3D, AspectPreset::Square1x1, "C");
        let d = snap(StudioMode::PixelCraft, AspectPreset::Portrait4x5, "D");

        log.record("u", "e1", a, b.clone());
        log.record("u", "e2", b, c.clone());
        log.record("u", "e3", c, d.clone());
        assert_eq!(log.len(), 2);

        let raw = log.to_json().expect("serialize");
        let loaded = EventLog::from_json(&raw).expect("deserialize");
        assert_eq!(loaded.len(), 2);
        assert_eq!(loaded.cursor(), 2);
    }
}
