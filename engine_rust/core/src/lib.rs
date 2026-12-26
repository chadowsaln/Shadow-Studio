pub mod arena;
pub mod blackboard;
pub mod command;
pub mod event_loop;
pub mod ports;
pub mod saas;
pub mod storage;
pub mod timeline;

pub use arena::{ArenaError, FrameArena};
pub use blackboard::{
    AgentRole, BlackboardError, BlackboardPatch, BlackboardState, PatchOp, TrendBrief,
};
pub use command::{DomainEvent, EditableStateSnapshot, EventLog};
pub use event_loop::{
    CalmEngine, DirtyTracker, StudioEvent, TelemetrySnapshot, PEAK_RAM_CEILING_MB,
};
pub use ports::{
    ExternalToolSummary, InMemorySecretVault, PortError, ProjectStorePort, SecretVaultPort,
    ToolBridgePort,
};
pub use saas::{
    build_keep_ranges, detect_fillers_and_silences, export_srt, export_vtt,
    score_timeline_for_shorts, AspectPreset, BrandKit, CleanupKind, CleanupSuggestion,
    ReviewComment, TranscriptSegment, ViralScoreReport,
};
pub use storage::{KadrProjectFile, LocalFileProjectStore, PROJECT_SCHEMA_VERSION};
pub use timeline::{
    ChunkPipelineError, ChunkPlan, ChunkReceipt, Clip, OutOfCoreChunkPipeline, StudioMode,
    Timeline, Track, TrackKind,
};
