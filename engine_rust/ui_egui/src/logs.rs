use std::collections::VecDeque;
use std::time::Instant;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LogLevel {
    Info,
    Success,
    Warn,
    Error,
}

impl LogLevel {
    pub fn label(&self) -> &'static str {
        match self {
            LogLevel::Info => "INFO",
            LogLevel::Success => "SUCCESS",
            LogLevel::Warn => "WARN",
            LogLevel::Error => "ERROR",
        }
    }

    #[allow(dead_code)]
    pub fn color_hex(&self) -> &'static str {
        match self {
            LogLevel::Info => "#93CCFF",
            LogLevel::Success => "#10B981",
            LogLevel::Warn => "#F09637",
            LogLevel::Error => "#FF5449",
        }
    }
}

#[derive(Debug, Clone)]
pub struct LogEntry {
    pub seq: u64,
    pub elapsed_secs: f64,
    pub level: LogLevel,
    pub category: String,
    pub message: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LogFilter {
    All,
    Info,
    Warn,
    Error,
}

impl LogFilter {
    pub fn matches(&self, level: LogLevel) -> bool {
        match self {
            LogFilter::All => true,
            LogFilter::Info => level == LogLevel::Info,
            LogFilter::Warn => level == LogLevel::Warn,
            LogFilter::Error => level == LogLevel::Error,
        }
    }
}

pub struct StudioLog {
    entries: VecDeque<LogEntry>,
    max_entries: usize,
    next_seq: u64,
    started_at: Instant,
    pub filter: LogFilter,
    pub search_query: String,
}

impl Default for StudioLog {
    fn default() -> Self {
        let mut log = Self::new(500);
        log.log(
            LogLevel::Info,
            "system",
            "KADR boot — engine initialized",
        );
        log
    }
}

impl StudioLog {
    pub fn new(max_entries: usize) -> Self {
        Self {
            entries: VecDeque::with_capacity(max_entries),
            max_entries: max_entries.max(1),
            next_seq: 0,
            started_at: Instant::now(),
            filter: LogFilter::All,
            search_query: String::new(),
        }
    }

    pub fn log(&mut self, level: LogLevel, category: impl Into<String>, message: impl Into<String>) {
        let entry = LogEntry {
            seq: self.next_seq,
            elapsed_secs: self.started_at.elapsed().as_secs_f64(),
            level,
            category: category.into(),
            message: message.into(),
        };
        self.next_seq += 1;
        if self.entries.len() >= self.max_entries {
            self.entries.pop_front();
        }
        self.entries.push_back(entry);
    }

    pub fn info(&mut self, category: impl Into<String>, message: impl Into<String>) {
        self.log(LogLevel::Info, category, message);
    }

    pub fn success(&mut self, category: impl Into<String>, message: impl Into<String>) {
        self.log(LogLevel::Success, category, message);
    }

    pub fn warn(&mut self, category: impl Into<String>, message: impl Into<String>) {
        self.log(LogLevel::Warn, category, message);
    }

    pub fn error(&mut self, category: impl Into<String>, message: impl Into<String>) {
        self.log(LogLevel::Error, category, message);
    }

    pub fn filtered_entries(&self) -> Vec<&LogEntry> {
        self.entries
            .iter()
            .filter(|e| self.filter.matches(e.level))
            .filter(|e| {
                if self.search_query.is_empty() {
                    true
                } else {
                    let q = self.search_query.to_lowercase();
                    e.category.to_lowercase().contains(&q) || e.message.to_lowercase().contains(&q)
                }
            })
            .collect()
    }

    pub fn len(&self) -> usize {
        self.entries.len()
    }

    pub fn count_errors(&self) -> usize {
        self.entries
            .iter()
            .filter(|e| e.level == LogLevel::Error)
            .count()
    }

    #[allow(dead_code)]
    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }

    pub fn clear(&mut self) {
        self.entries.clear();
        self.next_seq = 0;
    }

    pub fn format_all_plain(&self) -> String {
        let mut out = String::new();
        for e in self.entries.iter() {
            out.push_str(&format!(
                "[{:06}] {:9.3}s [{}] {}: {}\n",
                e.seq, e.elapsed_secs, e.level.label(), e.category, e.message
            ));
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn default_log_has_boot_entry() {
        let log = StudioLog::default();
        assert_eq!(log.len(), 1);
        assert_eq!(log.entries[0].level, LogLevel::Info);
        assert_eq!(log.entries[0].category, "system");
        assert!(log.entries[0].message.contains("boot"));
    }

    #[test]
    fn ring_buffer_evicts_oldest_when_at_cap() {
        let mut log = StudioLog::new(3);
        log.info("a", "one");
        log.info("b", "two");
        log.info("c", "three");
        assert_eq!(log.len(), 3);
        log.info("d", "four");
        assert_eq!(log.len(), 3);
        let seqs: Vec<u64> = log.entries.iter().map(|e| e.seq).collect();
        assert_eq!(seqs, vec![1, 2, 3]); // seq 0 evicted
    }

    #[test]
    fn level_filtering_works() {
        let mut log = StudioLog::new(100);
        log.info("cat", "info msg");
        log.warn("cat", "warn msg");
        log.error("cat", "error msg");

        log.filter = LogFilter::Warn;
        let filtered: Vec<&LogEntry> = log.filtered_entries();
        assert_eq!(filtered.len(), 1);
        assert_eq!(filtered[0].level, LogLevel::Warn);

        log.filter = LogFilter::Error;
        let filtered: Vec<&LogEntry> = log.filtered_entries();
        assert_eq!(filtered.len(), 1);
        assert_eq!(filtered[0].level, LogLevel::Error);

        log.filter = LogFilter::All;
        assert_eq!(log.filtered_entries().len(), 3);
    }

    #[test]
    fn search_filtering_works() {
        let mut log = StudioLog::new(100);
        log.info("render", "frame complete");
        log.info("audio", "mixdown started");
        log.warn("render", "dropped frame");

        log.search_query = "render".to_string();
        let filtered: Vec<&LogEntry> = log.filtered_entries();
        assert_eq!(filtered.len(), 2);
        assert!(filtered.iter().all(|e| e.category == "render"));

        log.search_query = "mixdown".to_string();
        let filtered: Vec<&LogEntry> = log.filtered_entries();
        assert_eq!(filtered.len(), 1);
        assert_eq!(filtered[0].category, "audio");

        log.search_query = String::new();
        assert_eq!(log.filtered_entries().len(), 3);
    }

    #[test]
    fn convenience_methods_map_to_levels() {
        let mut log = StudioLog::new(100);
        log.info("c", "i");
        log.success("c", "s");
        log.warn("c", "w");
        log.error("c", "e");
        assert_eq!(log.len(), 4);
        let levels: Vec<LogLevel> = log.entries.iter().map(|e| e.level).collect();
        assert_eq!(levels, vec![LogLevel::Info, LogLevel::Success, LogLevel::Warn, LogLevel::Error]);
    }

    #[test]
    fn clear_empties_and_resets_seq() {
        let mut log = StudioLog::new(100);
        log.info("c", "m");
        assert!(!log.is_empty());
        log.clear();
        assert!(log.is_empty());
        assert_eq!(log.next_seq, 0);
        log.info("c", "after clear");
        assert_eq!(log.entries[0].seq, 0);
    }

    #[test]
    fn format_all_plain_contains_levels_and_messages() {
        let mut log = StudioLog::new(100);
        log.error("engine", "shader compile failed");
        let text = log.format_all_plain();
        assert!(text.contains("ERROR"));
        assert!(text.contains("engine"));
        assert!(text.contains("shader compile failed"));
        assert!(text.contains("[000000]"));
    }

    #[test]
    fn log_level_labels() {
        assert_eq!(LogLevel::Info.label(), "INFO");
        assert_eq!(LogLevel::Success.label(), "SUCCESS");
        assert_eq!(LogLevel::Warn.label(), "WARN");
        assert_eq!(LogLevel::Error.label(), "ERROR");
    }
}
