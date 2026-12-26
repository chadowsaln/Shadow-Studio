use std::sync::mpsc::{self, Receiver, Sender};

use eframe::egui::{self, Align, Color32, Layout, Pos2, Rect, RichText, Rounding, Stroke, Vec2};
use kestrel_ai_gateway::{
    AiProviderAdapter, ChatMessage, ChatRequest, McpClient, McpClientConfig, NativeAiGateway,
    ProviderKind, DEFAULT_COMPOSIO_MCP_URL,
};
use kestrel_audio_dsp::{synthesize_sfx_stereo, DspParams, OfflineDspProcessor, SfxPreset};
use kestrel_core::{
    build_keep_ranges, detect_fillers_and_silences, export_srt, export_vtt,
    score_timeline_for_shorts, AgentRole, AspectPreset, BlackboardPatch, BrandKit, CalmEngine,
    CleanupKind, CleanupSuggestion, Clip, EditableStateSnapshot, EventLog, KadrProjectFile,
    LocalFileProjectStore, OutOfCoreChunkPipeline, PatchOp, ProjectStorePort, ReviewComment,
    StudioEvent, StudioMode, Timeline, Track, TrackKind, TranscriptSegment,
    PROJECT_SCHEMA_VERSION,
};
use kestrel_decode_hw::{ffmpeg_available, HardwareDecoder};
use kestrel_export_web::{emit_framer_motion_tsx, emit_r3f_scene_tsx, FramerMotionExportSpec};
use kestrel_plugin_host::{PluginRegistry, VignetteFilterPlugin};
use kestrel_render_gfx::{
    Camera, MeshNode, PbrMaterial, Scene, SpringConfig, SpringSolver, SpringState, Vec3, Viewport,
};

use crate::chat_state::{ChatSender, ChatSession, ChatTarget};
use crate::command_palette::{show_command_palette, PaletteAction};
use crate::logs::{LogFilter, LogLevel, StudioLog};
use crate::provider_config::{AgentUiCard, BgTaskResult, OrchestrationMode};
use crate::settings::{show_settings_window, SettingsAction, StudioSettings};
use crate::team_browser::{load_team_roles, render_team_directory_card, SpecialistRoleEntry};
use crate::theme::{apply_kadr_theme, colors, StudioTheme};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LeftHubTab {
    Chat,
    Providers,
    Saas,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BottomPanelTab {
    Timeline,
    Logs,
}

pub struct KestrelStudioApp {
    pub engine: CalmEngine,
    pub decoder: HardwareDecoder,
    pub dsp_params: DspParams,
    pub dsp_processor: OfflineDspProcessor,
    pub plugins: PluginRegistry,
    pub scene: Scene,
    pub spring_cfg: SpringConfig,
    pub orchestration_mode: OrchestrationMode,
    pub single_model: AgentUiCard,
    pub agents: Vec<AgentUiCard>,
    pub chat: ChatSession,
    pub logs: StudioLog,
    pub left_tab: LeftHubTab,
    pub bottom_tab: BottomPanelTab,
    pub exported_code_preview: String,
    pub status_banner: String,
    pub use_proxy: bool,
    pub pixel_size: u32,
    pub aspect_preset: AspectPreset,
    pub brand_kit: BrandKit,
    pub review_comments: Vec<ReviewComment>,
    pub comment_draft: String,
    pub next_comment_id: u64,
    pub cleanup_suggestions: Vec<CleanupSuggestion>,
    pub event_log: EventLog,
    pub mcp_endpoint: String,
    pub mcp_api_key: String,
    pub mcp_tools: Vec<String>,
    pub mcp_status: String,
    pub mcp_busy: bool,
    pub team_roles: Vec<SpecialistRoleEntry>,
    pub team_search: String,
    pub palette_open: bool,
    pub palette_query: String,
    pub settings: StudioSettings,
    pub settings_open: bool,
    pub has_ffmpeg: bool,
    bg_tx: Sender<BgTaskResult>,
    bg_rx: Receiver<BgTaskResult>,
    pending_bg_jobs: usize,
    pending_chat_jobs: usize,
    studio_theme: StudioTheme,
    theme_initialized: bool,
}

impl Default for KestrelStudioApp {
    fn default() -> Self {
        let settings = StudioSettings::load_from_disk();
        let (init_w, init_h) = settings.default_aspect.dimensions_1080();
        let mut timeline = Timeline::new("KADR Launch Reel", 60, init_w, init_h);
        timeline.playhead_ms = 84_200;
        timeline.tracks = vec![
            Track {
                id: "v1".into(),
                name: "V1 Video (480p Proxy)".into(),
                kind: TrackKind::Video,
                muted: false,
                solo: false,
                clips: vec![
                    Clip {
                        id: "c1".into(),
                        name: "Hero Intro 4K".into(),
                        source_path: Some("media/intro-4k.mp4".into()),
                        proxy_path: Some("media/intro-480p.proxy.mp4".into()),
                        start_ms: 0,
                        duration_ms: 45_000,
                        gain_db: 0.0,
                        muted: false,
                        metadata: serde_json::json!({}),
                    },
                    Clip {
                        id: "c2".into(),
                        name: "Product Showcase".into(),
                        source_path: Some("media/showcase.mp4".into()),
                        proxy_path: Some("media/showcase-480p.proxy.mp4".into()),
                        start_ms: 45_000,
                        duration_ms: 75_000,
                        gain_db: 0.0,
                        muted: false,
                        metadata: serde_json::json!({}),
                    },
                ],
            },
            Track {
                id: "m1".into(),
                name: "M1 Motion / 3D".into(),
                kind: TrackKind::Scene3D,
                muted: false,
                solo: false,
                clips: vec![Clip {
                    id: "c3".into(),
                    name: "KADR 3D Title + Spring".into(),
                    source_path: None,
                    proxy_path: None,
                    start_ms: 12_000,
                    duration_ms: 48_000,
                    gain_db: 0.0,
                    muted: false,
                    metadata: serde_json::json!({}),
                }],
            },
            Track {
                id: "a1".into(),
                name: "A1 Offline DSP / SFX".into(),
                kind: TrackKind::Audio,
                muted: false,
                solo: false,
                clips: vec![Clip {
                    id: "c4".into(),
                    name: "Procedural Riser + Ambient".into(),
                    source_path: None,
                    proxy_path: None,
                    start_ms: 0,
                    duration_ms: 120_000,
                    gain_db: -2.0,
                    muted: false,
                    metadata: serde_json::json!({}),
                }],
            },
        ];

        let mut engine = CalmEngine::new(timeline);
        engine.telemetry.peak_ram_mb = 412.0;
        engine.telemetry.cpu_percent = 1.4;
        engine.telemetry.last_patch_tokens = 244;

        let mut plugins = PluginRegistry::new(8 * 1024);
        let _ = plugins.load(Box::new(VignetteFilterPlugin::default()));

        let scene = Scene {
            name: "KadrHeroScene".into(),
            camera: Camera::default(),
            root: MeshNode {
                id: "cube-1".into(),
                name: "KadrCube".into(),
                position: Vec3::ZERO,
                rotation: Vec3::new(0.35, 0.65, 0.0),
                scale: Vec3::new(1.5, 1.5, 1.5),
                material: PbrMaterial {
                    name: "KadrTally".into(),
                    base_color: [0.008, 0.518, 0.780],
                    metallic: 0.8,
                    roughness: 0.25,
                    emissive: [0.0, 0.12, 0.2],
                },
                vertices: vec![
                    Vec3::new(-1.0, -1.0, -1.0),
                    Vec3::new(1.0, -1.0, -1.0),
                    Vec3::new(1.0, 1.0, -1.0),
                    Vec3::new(-1.0, 1.0, -1.0),
                    Vec3::new(-1.0, -1.0, 1.0),
                    Vec3::new(1.0, -1.0, 1.0),
                    Vec3::new(1.0, 1.0, 1.0),
                    Vec3::new(-1.0, 1.0, 1.0),
                ],
                indices: vec![],
                children: vec![],
                gltf: None,
            },
        };

        let spring_cfg = SpringConfig {
            stiffness: 220.0,
            damping: 20.0,
            mass: 1.0,
        };

        let decoder = HardwareDecoder::detect();
        let mut logs = StudioLog::default();
        logs.info(
            "decode",
            format!("Detected hardware decode backend: {}", decoder.backend().label()),
        );
        logs.info(
            "mode",
            "Active orchestration: Single Model (Multi-Agent Team is optional)",
        );

        let exported_code_preview = emit_r3f_scene_tsx(&scene);
        let (bg_tx, bg_rx) = mpsc::channel();

        Self {
            engine,
            decoder,
            dsp_params: DspParams::default(),
            dsp_processor: OfflineDspProcessor::new(48_000),
            plugins,
            scene,
            spring_cfg,
            orchestration_mode: OrchestrationMode::SingleModel,
            single_model: AgentUiCard::default_single_model(),
            agents: AgentUiCard::default_agents(),
            chat: ChatSession::default(),
            logs,
            left_tab: LeftHubTab::Chat,
            bottom_tab: BottomPanelTab::Timeline,
            exported_code_preview,
            status_banner: "Calm Idle · Single Model Mode · Dirty-Frame Redraw Active".into(),
            use_proxy: settings.default_proxy,
            pixel_size: 8,
            aspect_preset: settings.default_aspect,
            brand_kit: BrandKit {
                safe_margin_pct: settings.default_safe_margin_pct,
                ..BrandKit::default()
            },
            review_comments: vec![ReviewComment {
                id: 1,
                author: "Producer".into(),
                timestamp_ms: 84_200,
                body: "Tighten transition before CTA and boost hook contrast.".into(),
                resolved: false,
            }],
            comment_draft: String::new(),
            next_comment_id: 2,
            cleanup_suggestions: Vec::new(),
            event_log: EventLog::default(),
            mcp_endpoint: DEFAULT_COMPOSIO_MCP_URL.to_string(),
            mcp_api_key: String::new(),
            mcp_tools: Vec::new(),
            mcp_status: "Not connected (enter consumer key)".into(),
            mcp_busy: false,
            team_roles: load_team_roles(),
            team_search: String::new(),
            palette_open: false,
            palette_query: String::new(),
            studio_theme: settings.theme(),
            settings,
            settings_open: false,
            has_ffmpeg: ffmpeg_available(),
            bg_tx,
            bg_rx,
            pending_bg_jobs: 0,
            pending_chat_jobs: 0,
            theme_initialized: false,
        }
    }
}

impl KestrelStudioApp {
    fn snapshot_editable(&self) -> EditableStateSnapshot {
        EditableStateSnapshot {
            mode: self.engine.mode,
            aspect: self.aspect_preset,
            playhead_ms: self.engine.timeline.playhead_ms,
            brand_name: self.brand_kit.name.clone(),
            watermark_enabled: self.brand_kit.watermark_enabled,
            safe_margin_pct: self.brand_kit.safe_margin_pct,
        }
    }

    fn apply_editable_snapshot(&mut self, snap: EditableStateSnapshot) {
        // View/mode switches are navigation, not document edits — keep current mode.
        self.aspect_preset = snap.aspect;
        let (w, h) = snap.aspect.dimensions_1080();
        self.engine.timeline.width = w;
        self.engine.timeline.height = h;
        self.engine.timeline.playhead_ms = snap.playhead_ms;
        self.brand_kit.name = snap.brand_name;
        self.brand_kit.watermark_enabled = snap.watermark_enabled;
        self.brand_kit.safe_margin_pct = snap.safe_margin_pct;
        self.engine.dirty.mark_dirty();
    }

    fn apply_palette_action(&mut self, action: PaletteAction, ctx: &egui::Context) {
        match action {
            PaletteAction::SwitchMode(mode) => {
                self.engine.dispatch(StudioEvent::SwitchMode(mode));
                if mode == StudioMode::WebExport {
                    self.exported_code_preview = emit_r3f_scene_tsx(&self.scene);
                }
                self.logs.info("viewport", format!("Switched studio mode to {mode:?}"));
            }
            PaletteAction::Reframe(preset) => {
                if self.aspect_preset != preset {
                    let before = self.snapshot_editable();
                    self.aspect_preset = preset;
                    let (w, h) = preset.dimensions_1080();
                    self.engine.timeline.width = w;
                    self.engine.timeline.height = h;
                    let after = self.snapshot_editable();
                    self.event_log.record(
                        "user",
                        format!("Reframe {}", preset.short_label()),
                        before,
                        after,
                    );
                    self.status_banner = format!("Reframed canvas to {}", preset.display_name());
                    self.engine.dirty.mark_dirty();
                }
            }
            PaletteAction::ToggleTheme => {
                self.studio_theme = self.studio_theme.toggled();
                apply_kadr_theme(ctx, self.studio_theme);
                self.engine.dirty.mark_dirty();
            }
            PaletteAction::ToggleProxy => {
                self.use_proxy = !self.use_proxy;
                self.engine.dirty.mark_dirty();
            }
            PaletteAction::ScanFillers => {
                let sample = vec![
                    TranscriptSegment {
                        id: "t1".into(),
                        start_ms: 0,
                        end_ms: 1800,
                        speaker: "Host".into(),
                        text: "So um welcome to KADR".into(),
                    },
                    TranscriptSegment {
                        id: "t2".into(),
                        start_ms: 2900,
                        end_ms: 4800,
                        speaker: "Guest".into(),
                        text: "يعني التجربة سريعة وممتازة".into(),
                    },
                ];
                self.cleanup_suggestions = detect_fillers_and_silences(&sample, 700);
                self.left_tab = LeftHubTab::Saas;
                self.status_banner = format!(
                    "Found {} filler/silence cuts",
                    self.cleanup_suggestions.len()
                );
                self.engine.dirty.mark_dirty();
            }
            PaletteAction::OpenLogs => {
                self.bottom_tab = BottomPanelTab::Logs;
                self.engine.dirty.mark_dirty();
            }
            PaletteAction::OpenProviders => {
                self.left_tab = LeftHubTab::Providers;
                self.engine.dirty.mark_dirty();
            }
            PaletteAction::OpenSaas => {
                self.left_tab = LeftHubTab::Saas;
                self.engine.dirty.mark_dirty();
            }
            PaletteAction::Undo => self.perform_undo(),
            PaletteAction::Redo => self.perform_redo(),
            PaletteAction::SaveProject => self.save_project_local(),
            PaletteAction::LoadProject => self.load_project_local(ctx),
            PaletteAction::OpenSettings => {
                self.settings_open = true;
            }
            PaletteAction::ExportSrt => self.export_subtitles_local("srt"),
            PaletteAction::ExportVtt => self.export_subtitles_local("vtt"),
        }
    }

    fn export_subtitles_local(&mut self, fmt: &str) {
        let sample = vec![
            TranscriptSegment {
                id: "t1".into(),
                start_ms: 0,
                end_ms: 1800,
                speaker: "Host".into(),
                text: "مرحباً بكم في كادر".into(),
            },
            TranscriptSegment {
                id: "t2".into(),
                start_ms: 2200,
                end_ms: 4800,
                speaker: "Guest".into(),
                text: "Welcome to KADR Studio".into(),
            },
        ];
        let (content, filename) = if fmt == "vtt" {
            (export_vtt(&sample), "captions.vtt")
        } else {
            (export_srt(&sample), "captions.srt")
        };
        let keep = build_keep_ranges(5_000, &self.cleanup_suggestions);
        let dir = if self.settings.project_dir.trim().is_empty() {
            ".kadr_projects"
        } else {
            self.settings.project_dir.trim()
        };
        let target = std::path::Path::new(dir).join(filename);
        match LocalFileProjectStore::atomic_write(&target, &content) {
            Ok(()) => {
                let msg = format!(
                    "Exported {} ({} keep segments)",
                    target.display(),
                    keep.len()
                );
                self.status_banner = msg.clone();
                self.logs.success("export", msg);
            }
            Err(e) => {
                self.logs.error("export", format!("Caption export failed: {e}"));
            }
        }
        self.engine.dirty.mark_dirty();
    }

    fn save_project_local(&mut self) {
        let project = KadrProjectFile {
            schema_version: PROJECT_SCHEMA_VERSION,
            mode: self.engine.mode,
            aspect_preset: self.aspect_preset,
            theme_dark: self.studio_theme == StudioTheme::CarbonDark,
            timeline: self.engine.timeline.clone(),
            brand_kit: self.brand_kit.clone(),
            review_comments: self.review_comments.clone(),
            event_log: self.event_log.clone(),
        };
        let dir = self.settings.project_dir.trim();
        let dir = if dir.is_empty() { ".kadr_projects" } else { dir };
        let mut store = LocalFileProjectStore::new(dir);
        match project
            .to_json_pretty()
            .and_then(|json| store.save_manifest("default", &json))
        {
            Ok(()) => {
                let msg = format!("Saved project to {dir}/default.kadr.json (no API keys stored)");
                self.status_banner = msg.clone();
                self.logs.success("storage", msg);
            }
            Err(e) => {
                let msg = format!("Save failed: {e}");
                self.status_banner = msg.clone();
                self.logs.error("storage", msg);
            }
        }
        self.engine.dirty.mark_dirty();
    }

    fn load_project_local(&mut self, ctx: &egui::Context) {
        let dir = self.settings.project_dir.trim();
        let dir = if dir.is_empty() { ".kadr_projects" } else { dir };
        let store = LocalFileProjectStore::new(dir);
        match store
            .load_manifest("default")
            .and_then(|raw| KadrProjectFile::from_json(&raw))
        {
            Ok(proj) => {
                self.engine.mode = proj.mode;
                self.aspect_preset = proj.aspect_preset;
                self.studio_theme = if proj.theme_dark {
                    StudioTheme::CarbonDark
                } else {
                    StudioTheme::SilverLight
                };
                apply_kadr_theme(ctx, self.studio_theme);
                self.engine.timeline = proj.timeline;
                self.brand_kit = proj.brand_kit;
                self.next_comment_id = proj
                    .review_comments
                    .iter()
                    .map(|c| c.id)
                    .max()
                    .unwrap_or(0)
                    + 1;
                self.review_comments = proj.review_comments;
                self.event_log = proj.event_log;
                let msg = "Loaded .kadr_projects/default.kadr.json";
                self.status_banner = msg.into();
                self.logs.success("storage", msg);
            }
            Err(e) => {
                let msg = format!("Load failed: {e}");
                self.status_banner = msg.clone();
                self.logs.error("storage", msg);
            }
        }
        self.engine.dirty.mark_dirty();
    }

    fn perform_undo(&mut self) {
        if let Some((label, snap)) = self.event_log.undo() {
            let label = label.to_string();
            let snap = snap.clone();
            self.apply_editable_snapshot(snap);
            self.status_banner = format!("Undid: {label}");
            self.logs.info("history", format!("Undo — {label}"));
        }
    }

    fn perform_redo(&mut self) {
        if let Some((label, snap)) = self.event_log.redo() {
            let label = label.to_string();
            let snap = snap.clone();
            self.apply_editable_snapshot(snap);
            self.status_banner = format!("Redid: {label}");
            self.logs.info("history", format!("Redo — {label}"));
        }
    }

    fn drain_background_results(&mut self) {
        while let Ok(msg) = self.bg_rx.try_recv() {
            self.pending_bg_jobs = self.pending_bg_jobs.saturating_sub(1);
            match msg {
                BgTaskResult::ModelsDiscovered {
                    role,
                    is_single_model,
                    result,
                } => {
                    let card_opt = if is_single_model {
                        Some(&mut self.single_model)
                    } else {
                        self.agents.iter_mut().find(|a| a.role == role)
                    };
                    if let Some(card) = card_opt {
                        card.is_busy = false;
                        let target_name = if is_single_model {
                            "Single Model"
                        } else {
                            role.display_name()
                        };
                        match result {
                            Ok(models) => {
                                let count = models.len();
                                let prov = card.provider.display_name();
                                card.status_note = format!("{count} live models from {prov}");
                                if let Some(first) = models.first() {
                                    if card.selected_model.trim().is_empty() {
                                        card.selected_model = first.id.clone();
                                    }
                                }
                                card.discovered_models = models;
                                self.logs.success(
                                    "gateway",
                                    format!(
                                        "{target_name}: discovered {count} live models from {prov}"
                                    ),
                                );
                            }
                            Err(e) => {
                                card.status_note = format!("Discovery err: {e}");
                                self.logs.error(
                                    "gateway",
                                    format!("{target_name}: model discovery failed — {e}"),
                                );
                            }
                        }
                    }
                    self.engine.dirty.mark_dirty();
                }
                BgTaskResult::ChatCompleted {
                    target_role,
                    is_single_model,
                    provider_label,
                    model_label,
                    result,
                } => {
                    self.pending_chat_jobs = self.pending_chat_jobs.saturating_sub(1);
                    if is_single_model {
                        self.single_model.is_busy = false;
                    } else if let Some(card) =
                        self.agents.iter_mut().find(|a| a.role == target_role)
                    {
                        card.is_busy = false;
                    }
                    let actor_label = if is_single_model {
                        "Primary Model"
                    } else {
                        target_role.display_name()
                    };
                    match result {
                        Ok((content, tokens, latency_ms, used_fallback)) => {
                            let fb_tag = if used_fallback { " [Fallback]" } else { "" };
                            let badge = format!("{provider_label} · {model_label}{fb_tag}");
                            if is_single_model {
                                self.chat.push_single_assistant(
                                    badge,
                                    content,
                                    tokens,
                                    Some(latency_ms),
                                );
                            } else {
                                self.chat.push_agent(
                                    target_role,
                                    badge,
                                    content,
                                    tokens,
                                    Some(latency_ms),
                                );
                            }
                            self.engine.telemetry.last_patch_tokens = tokens;
                            self.status_banner = format!(
                                "{actor_label} replied via {provider_label} ({latency_ms} ms, ~{tokens} tok)"
                            );
                            if used_fallback {
                                self.logs.warn(
                                    "gateway",
                                    format!(
                                        "{actor_label} failed over to fallback provider ({latency_ms} ms, ~{tokens} tok)"
                                    ),
                                );
                            } else {
                                self.logs.success(
                                    "chat",
                                    format!(
                                        "{actor_label} replied via {provider_label}/{model_label} in {latency_ms} ms (~{tokens} tok)"
                                    ),
                                );
                            }
                        }
                        Err(e) => {
                            let badge = format!("{provider_label} · {model_label}");
                            if is_single_model {
                                self.chat.push_single_error(badge, e.clone());
                            } else {
                                self.chat.push_error(target_role, badge, e.clone());
                            }
                            self.status_banner = format!("Chat error: {e}");
                            self.logs.error(
                                "chat",
                                format!(
                                    "{actor_label} ({provider_label}/{model_label}) error: {e}"
                                ),
                            );
                        }
                    }
                    if self.pending_chat_jobs == 0 {
                        self.chat.awaiting_reply = false;
                    }
                    self.engine.dirty.mark_dirty();
                }
                BgTaskResult::McpToolsListed { result } => {
                    self.mcp_busy = false;
                    match result {
                        Ok(tools) => {
                            let n = tools.len();
                            self.mcp_status = format!("Connected — {n} remote tools");
                            self.mcp_tools = tools;
                            self.logs
                                .success("mcp", format!("Composio MCP listed {n} tools"));
                        }
                        Err(e) => {
                            self.mcp_status = format!("MCP error: {e}");
                            self.logs
                                .error("mcp", format!("Composio MCP discovery failed: {e}"));
                        }
                    }
                    self.engine.dirty.mark_dirty();
                }
            }
        }
    }

    fn spawn_discover_models(
        &mut self,
        role: AgentRole,
        is_single_model: bool,
        ctx: &egui::Context,
    ) {
        let card_opt = if is_single_model {
            Some(&mut self.single_model)
        } else {
            self.agents.iter_mut().find(|a| a.role == role)
        };
        let Some(card) = card_opt else {
            return;
        };
        card.is_busy = true;
        let prov_name = card.provider.display_name().to_string();
        card.status_note = format!("Discovering {prov_name} models...");
        let cfg = card.to_gateway_config();
        let tx = self.bg_tx.clone();
        let repaint_ctx = ctx.clone();
        self.pending_bg_jobs += 1;

        self.logs.info(
            "gateway",
            format!(
                "Discovering models for {} via {prov_name} ({})",
                if is_single_model {
                    "Single Model"
                } else {
                    role.display_name()
                },
                cfg.base_url
            ),
        );

        let max_retries = self.settings.ai_max_retries;
        let timeout_secs = self.settings.ai_timeout_secs;
        std::thread::spawn(move || {
            let mut gw = NativeAiGateway::with_timeout(
                max_retries,
                250,
                3,
                std::time::Duration::from_secs(30),
                std::time::Duration::from_secs(timeout_secs),
            );
            let res = gw.discover_models(&cfg).map_err(|e| e.to_string());
            let _ = tx.send(BgTaskResult::ModelsDiscovered {
                role,
                is_single_model,
                result: res,
            });
            repaint_ctx.request_repaint();
        });
        self.engine.dirty.mark_dirty();
    }

    fn submit_chat_prompt(&mut self, prompt: String, ctx: &egui::Context) {
        let trimmed = prompt.trim().to_string();
        if trimmed.is_empty() {
            return;
        }
        if self.orchestration_mode == OrchestrationMode::SingleModel
            && self.single_model.is_busy
            && self.single_model.can_call_live()
        {
            self.logs.warn(
                "chat",
                "Skipped duplicate send while Single Model request is already in flight",
            );
            return;
        }
        self.chat.push_user(trimmed.clone());

        if self.orchestration_mode == OrchestrationMode::SingleModel {
            self.dispatch_single_model_chat(trimmed, ctx);
            return;
        }

        // Multi-Agent Team Mode (optional)
        let target_roles: Vec<AgentRole> = match self.chat.target {
            ChatTarget::AllPipeline => self
                .agents
                .iter()
                .filter(|a| a.enabled)
                .map(|a| a.role)
                .collect(),
            ChatTarget::Single(role) => vec![role],
        };

        if target_roles.is_empty() {
            self.logs.warn(
                "team",
                "No team members enabled — enable at least one role in Providers & Models or switch to Single Model",
            );
            self.chat.push_single_error(
                "Team Mode".into(),
                "No team members are enabled. Check at least one agent in 'Providers & Models' or switch to 'Single Model'.".into(),
            );
            self.engine.dirty.mark_dirty();
            return;
        }

        let mut spawned_any_live = false;
        for role in target_roles {
            let Some(card) = self.agents.iter_mut().find(|a| a.role == role) else {
                continue;
            };

            if card.can_call_live() {
                spawned_any_live = true;
                card.is_busy = true;
                let cfg = card.to_gateway_config();
                let model = card.active_model_or_default();
                let provider_label = card.provider.display_name().to_string();
                let system_prompt = format!(
                    "You are the {} inside KADR (Rust-native AI video engine, <1 GB RAM, <1K token Blackboard patches). Keep answers concise and actionable.",
                    role.display_name()
                );
                let req = ChatRequest {
                    model: model.clone(),
                    messages: vec![
                        ChatMessage::system(system_prompt),
                        ChatMessage::user(trimmed.clone()),
                    ],
                    max_tokens: Some(450),
                    temperature: Some(0.4),
                    thinking_level: Some(self.settings.gemini_thinking_level),
                };

                self.logs.info(
                    "chat",
                    format!(
                        "Dispatching live prompt to {} via {provider_label}/{model}",
                        role.display_name()
                    ),
                );

                let tx = self.bg_tx.clone();
                let repaint_ctx = ctx.clone();
                self.pending_bg_jobs += 1;
                self.pending_chat_jobs += 1;

                let max_retries = self.settings.ai_max_retries;
                let timeout_secs = self.settings.ai_timeout_secs;
                std::thread::spawn(move || {
                    let mut gw = NativeAiGateway::with_timeout(
                        max_retries,
                        250,
                        3,
                        std::time::Duration::from_secs(30),
                        std::time::Duration::from_secs(timeout_secs),
                    );
                    let res = gw.chat_completion(&cfg, &req).map(|r| {
                        let total_tok = r.prompt_tokens + r.completion_tokens;
                        (r.content, total_tok.max(1), r.latency_ms, r.used_fallback)
                    });
                    let _ = tx.send(BgTaskResult::ChatCompleted {
                        target_role: role,
                        is_single_model: false,
                        provider_label,
                        model_label: model,
                        result: res.map_err(|e| e.to_string()),
                    });
                    repaint_ctx.request_repaint();
                });
            } else {
                let (reply, tokens) = ChatSession::local_preview_reply(role, &trimmed);
                let badge = format!("Local Preview ({} · no key)", card.provider.display_name());
                self.chat.push_agent(role, badge, reply, tokens, Some(1));

                let next_rev = self.engine.blackboard.revision + 1;
                let patch = BlackboardPatch {
                    author: role,
                    revision: next_rev,
                    ops: vec![PatchOp::AdvanceCursor {
                        step_id: format!("chat_{role:?}_rev_{next_rev}"),
                    }],
                };
                let _ = self
                    .engine
                    .blackboard
                    .apply_patch(&patch, &mut self.engine.timeline);
                self.engine.telemetry.last_patch_tokens = tokens;
                self.status_banner = format!(
                    "Local Preview reply from {} (~{tokens} tok)",
                    role.display_name()
                );
                self.logs.info(
                    "chat",
                    format!(
                        "Team Local Preview for {} (~{tokens} tok; no API key configured)",
                        role.display_name()
                    ),
                );
            }
        }

        self.chat.awaiting_reply = spawned_any_live;
        self.engine.dirty.mark_dirty();
    }

    fn dispatch_single_model_chat(&mut self, prompt: String, ctx: &egui::Context) {
        if self.single_model.can_call_live() {
            self.single_model.is_busy = true;
            let cfg = self.single_model.to_gateway_config();
            let model = self.single_model.active_model_or_default();
            let provider_label = self.single_model.provider.display_name().to_string();

            // Include up to the last 6 non-error messages for multi-turn context.
            let mut messages = vec![ChatMessage::system(
                "You are the AI video editing assistant inside KADR (Rust-native, 2D/Motion, 3D, Pixel Craft, Offline DSP, EN/AR captions). Keep answers concise and actionable.",
            )];
            let history_slice: Vec<_> = self
                .chat
                .messages
                .iter()
                .filter(|m| {
                    !m.is_error
                        && matches!(m.sender, ChatSender::User | ChatSender::SingleAssistant)
                })
                .rev()
                .take(self.settings.chat_history_limit.max(1))
                .collect();
            for m in history_slice.into_iter().rev() {
                match m.sender {
                    ChatSender::User => messages.push(ChatMessage::user(m.text.clone())),
                    ChatSender::SingleAssistant => {
                        messages.push(ChatMessage::assistant(m.text.clone()))
                    }
                    _ => {}
                }
            }
            if messages.len() == 1 {
                messages.push(ChatMessage::user(prompt));
            }

            let req = ChatRequest {
                model: model.clone(),
                messages,
                max_tokens: Some(512),
                temperature: Some(0.4),
                thinking_level: Some(self.settings.gemini_thinking_level),
            };

            self.logs.info(
                "chat",
                format!("Single Model live request via {provider_label}/{model}"),
            );

            let tx = self.bg_tx.clone();
            let repaint_ctx = ctx.clone();
            self.pending_bg_jobs += 1;
            self.pending_chat_jobs += 1;
            self.chat.awaiting_reply = true;

            let max_retries = self.settings.ai_max_retries;
            let timeout_secs = self.settings.ai_timeout_secs;
            std::thread::spawn(move || {
                let mut gw = NativeAiGateway::with_timeout(
                    max_retries,
                    250,
                    3,
                    std::time::Duration::from_secs(30),
                    std::time::Duration::from_secs(timeout_secs),
                );
                let res = gw.chat_completion(&cfg, &req).map(|r| {
                    let total_tok = r.prompt_tokens + r.completion_tokens;
                    (r.content, total_tok.max(1), r.latency_ms, r.used_fallback)
                });
                let _ = tx.send(BgTaskResult::ChatCompleted {
                    target_role: AgentRole::Designer,
                    is_single_model: true,
                    provider_label,
                    model_label: model,
                    result: res.map_err(|e| e.to_string()),
                });
                repaint_ctx.request_repaint();
            });
        } else {
            let (reply, tokens) = ChatSession::local_single_preview_reply(&prompt);
            let badge = format!(
                "Single Model · Local Preview ({})",
                self.single_model.provider.display_name()
            );
            self.chat
                .push_single_assistant(badge, reply, tokens, Some(1));
            self.engine.telemetry.last_patch_tokens = tokens;
            self.status_banner = format!(
                "Single Model Local Preview (~{tokens} tok) · Set API key or pick Ollama Local"
            );
            self.logs.info(
                "chat",
                format!(
                    "Single Model Local Preview (~{tokens} tok; provider {} awaiting key)",
                    self.single_model.provider.display_name()
                ),
            );
        }
        self.engine.dirty.mark_dirty();
    }

    fn render_top_bar(&mut self, ctx: &egui::Context) {
        egui::TopBottomPanel::top("zone1_top_telemetry_bar")
            .exact_height(48.0)
            .frame(
                egui::Frame::none()
                    .fill(colors::surface_panel())
                    .inner_margin(egui::Margin::symmetric(14.0, 7.0))
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp())),
            )
            .show(ctx, |ui| {
                ui.horizontal_centered(|ui| {
                    crate::brand::paint_kadr_logo(ui, self.pending_bg_jobs > 0);
                    ui.add_space(16.0);

                    // Calm pill-segmented mode switcher (Braun / Jitter style)
                    egui::Frame::none()
                        .fill(colors::surface_base())
                        .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                        .rounding(Rounding::same(18.0))
                        .inner_margin(egui::Margin::symmetric(4.0, 3.0))
                        .show(ui, |ui| {
                            ui.horizontal(|ui| {
                                ui.spacing_mut().item_spacing.x = 2.0;
                                let modes = [
                                    (StudioMode::Lottie2D, "Motion"),
                                    (StudioMode::PixelCraft, "Pixel"),
                                    (StudioMode::Scene3D, "3D"),
                                    (StudioMode::SoundStudio, "Audio"),
                                    (StudioMode::WebExport, "Export"),
                                ];
                                for (mode, label) in modes {
                                    let active = self.engine.mode == mode;
                                    let btn = egui::Button::new(
                                        RichText::new(label).size(12.0).strong().color(if active {
                                            colors::on_surface()
                                        } else {
                                            colors::on_surface_muted()
                                        }),
                                    )
                                    .fill(if active {
                                        colors::surface_panel()
                                    } else {
                                        Color32::TRANSPARENT
                                    })
                                    .stroke(if active {
                                        Stroke::new(1.0_f32, colors::border_crisp())
                                    } else {
                                        Stroke::NONE
                                    })
                                    .rounding(Rounding::same(14.0));
                                    if ui.add(btn).clicked() && self.engine.mode != mode {
                                        // Mode switching is view navigation, never recorded on Undo stack.
                                        self.engine.dispatch(StudioEvent::SwitchMode(mode));
                                        self.logs.info(
                                            "viewport",
                                            format!("Switched studio mode to {label}"),
                                        );
                                        if mode == StudioMode::WebExport {
                                            self.exported_code_preview =
                                                emit_r3f_scene_tsx(&self.scene);
                                        }
                                    }
                                }
                            });
                        });

                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        let export_btn = egui::Button::new(
                            RichText::new("Export")
                                .strong()
                                .size(12.0)
                                .color(colors::on_primary()),
                        )
                        .fill(colors::primary())
                        .stroke(Stroke::NONE)
                        .rounding(Rounding::same(8.0));
                        if ui.add(export_btn).clicked() {
                            let mut pipe = OutOfCoreChunkPipeline::new(16 * 1024 * 1024, 4_000);
                            match pipe.execute(
                                &self.engine.timeline,
                                |_plan, arena| {
                                    let buf = arena.alloc_zeroed(256 * 1024)?;
                                    buf[0] = 0xAB;
                                    Ok(buf.len())
                                },
                                |_plan, _n| Ok(()),
                            ) {
                                Ok(receipts) => {
                                    let msg = format!(
                                        "Out-of-Core Export OK: {} chunks | Peak Arena {} KB",
                                        receipts.len(),
                                        pipe.peak_arena_bytes() / 1024
                                    );
                                    self.status_banner = msg.clone();
                                    self.logs.success("export", msg);
                                }
                                Err(e) => {
                                    self.logs.error("export", format!("Chunked export failed: {e}"));
                                }
                            }
                            self.engine.dirty.mark_dirty();
                        }

                        // Quick Logs pill in top bar (highlights when errors exist)
                        let logs_active = self.bottom_tab == BottomPanelTab::Logs;
                        let err_count = self.logs.count_errors();
                        let logs_label = if err_count > 0 {
                            format!("Logs ({} · {} err)", self.logs.len(), err_count)
                        } else {
                            format!("Logs ({})", self.logs.len())
                        };
                        let logs_fg = if logs_active {
                            colors::telemetry_green()
                        } else if err_count > 0 {
                            colors::error()
                        } else {
                            colors::on_surface_muted()
                        };
                        let logs_btn = egui::Button::new(
                            RichText::new(logs_label)
                                .monospace()
                                .size(11.0)
                                .color(logs_fg),
                        )
                        .fill(if logs_active {
                            colors::telemetry_container()
                        } else {
                            colors::surface_base()
                        })
                        .stroke(Stroke::new(
                            1.0_f32,
                            if logs_active {
                                colors::telemetry_green()
                            } else if err_count > 0 {
                                colors::error()
                            } else {
                                colors::border_crisp()
                            },
                        ))
                        .rounding(Rounding::same(6.0));
                        if ui.add(logs_btn).clicked() {
                            self.bottom_tab = if logs_active {
                                BottomPanelTab::Timeline
                            } else {
                                BottomPanelTab::Logs
                            };
                            self.engine.dirty.mark_dirty();
                        }

                        // Instant Silver Room (Light) <-> Carbon Room (Dark) toggle
                        let theme_lbl = match self.studio_theme {
                            StudioTheme::SilverLight => "Dark",
                            StudioTheme::CarbonDark => "Light",
                        };
                        let theme_btn = egui::Button::new(
                            RichText::new(theme_lbl)
                                .size(11.0)
                                .color(colors::on_surface_muted()),
                        )
                        .fill(colors::surface_base())
                        .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                        .rounding(Rounding::same(6.0));
                        if ui.add(theme_btn).clicked() {
                            self.studio_theme = self.studio_theme.toggled();
                            apply_kadr_theme(ctx, self.studio_theme);
                            self.logs.info(
                                "theme",
                                format!("Switched KADR theme to {}", self.studio_theme.label()),
                            );
                            self.engine.dirty.mark_dirty();
                        }

                        // Undo / Redo buttons with dynamic action preview tooltips
                        let can_redo = self.event_log.can_redo();
                        let can_undo = self.event_log.can_undo();
                        let redo_tip = self
                            .event_log
                            .peek_redo_label()
                            .map(|l| format!("Redo: {l} (Ctrl+Shift+Z)"))
                            .unwrap_or_else(|| "Redo (Ctrl+Shift+Z)".into());
                        let undo_tip = self
                            .event_log
                            .peek_undo_label()
                            .map(|l| format!("Undo: {l} (Ctrl+Z)"))
                            .unwrap_or_else(|| "Undo (Ctrl+Z)".into());
                        if ui
                            .add_enabled(can_redo, egui::Button::new("↷").small())
                            .on_hover_text(redo_tip)
                            .clicked()
                        {
                            self.perform_redo();
                        }
                        if ui
                            .add_enabled(can_undo, egui::Button::new("↶").small())
                            .on_hover_text(undo_tip)
                            .clicked()
                        {
                            self.perform_undo();
                        }
                        if ui
                            .small_button("Ctrl+K")
                            .on_hover_text("Command palette (Save/Load/Export SRT/Actions)")
                            .clicked()
                        {
                            self.palette_open = true;
                        }
                        if ui
                            .small_button("Settings")
                            .on_hover_text("Open Settings (Ctrl+,)")
                            .clicked()
                        {
                            self.settings_open = true;
                        }
                    });
                });
            });
    }

    fn render_left_agent_hub(&mut self, ctx: &egui::Context) {
        egui::SidePanel::left("zone2_multi_agent_hub")
            .default_width(365.0)
            .width_range(300.0..=540.0)
            .resizable(true)
            .frame(
                egui::Frame::none()
                    .fill(colors::surface_panel())
                    .inner_margin(egui::Margin::same(10.0))
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp())),
            )
            .show(ctx, |ui| {
                // Row 1: Hub Tab Switcher (Chat UI vs Providers & Models)
                ui.horizontal(|ui| {
                    for (tab, label) in [
                        (LeftHubTab::Chat, "Chat UI"),
                        (LeftHubTab::Providers, "Providers"),
                        (LeftHubTab::Saas, "SaaS"),
                    ] {
                        let active = self.left_tab == tab;
                        let btn = egui::Button::new(
                            RichText::new(label).strong().size(11.5).color(if active {
                                colors::on_primary_container()
                            } else {
                                colors::on_surface_muted()
                            }),
                        )
                        .fill(if active {
                            colors::primary_container()
                        } else {
                            colors::surface_base()
                        })
                        .stroke(Stroke::new(
                            1.0_f32,
                            if active {
                                colors::primary()
                            } else {
                                colors::border_crisp()
                            },
                        ))
                        .rounding(Rounding::same(6.0));
                        if ui.add(btn).clicked() {
                            self.left_tab = tab;
                            self.engine.dirty.mark_dirty();
                        }
                    }

                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        ui.label(
                            RichText::new(format!(
                                "~{} tok",
                                self.engine.telemetry.last_patch_tokens
                            ))
                            .monospace()
                            .size(10.0)
                            .color(colors::telemetry_green()),
                        );
                    });
                });

                ui.add_space(5.0);

                // Row 2: Optional Team Mode Toggle (Single Model default <-> Multi-Agent Team optional)
                ui.horizontal(|ui| {
                    ui.label(
                        RichText::new("Mode:")
                            .size(10.5)
                            .color(colors::on_surface_muted()),
                    );
                    for (mode, label) in [
                        (OrchestrationMode::SingleModel, "Single Model"),
                        (OrchestrationMode::MultiAgentTeam, "Team Mode (Optional)"),
                    ] {
                        let active = self.orchestration_mode == mode;
                        let btn = egui::Button::new(
                            RichText::new(label).size(10.5).color(if active {
                                colors::telemetry_green()
                            } else {
                                colors::on_surface_muted()
                            }),
                        )
                        .fill(if active {
                            colors::telemetry_container()
                        } else {
                            colors::surface_base()
                        })
                        .stroke(Stroke::new(
                            1.0_f32,
                            if active {
                                colors::telemetry_green()
                            } else {
                                colors::border_crisp()
                            },
                        ))
                        .rounding(Rounding::same(6.0));
                        if ui.add(btn).clicked() && self.orchestration_mode != mode {
                            self.orchestration_mode = mode;
                            self.logs.info(
                                "mode",
                                format!("Switched AI orchestration to {}", mode.display_name()),
                            );
                            self.status_banner = format!("Mode: {}", mode.display_name());
                            self.engine.dirty.mark_dirty();
                        }
                    }
                });

                ui.add_space(6.0);

                match self.left_tab {
                    LeftHubTab::Chat => self.render_chat_tab(ui, ctx),
                    LeftHubTab::Providers => self.render_providers_tab(ui, ctx),
                    LeftHubTab::Saas => self.render_saas_tab(ui, ctx),
                }
            });
    }

    fn render_saas_tab(&mut self, ui: &mut egui::Ui, ctx: &egui::Context) {
        let mut seek_to_ms: Option<u64> = None;

        egui::ScrollArea::vertical()
            .id_salt("kestrel_saas_scroll")
            .show(ui, |ui| {
                // 1. Auto-Reframe Aspect Presets (OpusClip / CapCut SaaS)
                egui::Frame::none()
                    .fill(colors::surface_base())
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                    .rounding(Rounding::same(6.0))
                    .inner_margin(egui::Margin::same(10.0))
                    .show(ui, |ui| {
                        ui.set_width(ui.available_width());
                        ui.label(
                            RichText::new("Auto-reframe")
                                .strong()
                                .size(11.5)
                                .color(colors::on_surface()),
                        );
                        ui.add_space(4.0);
                        ui.horizontal_wrapped(|ui| {
                            for &preset in AspectPreset::all() {
                                let active = self.aspect_preset == preset;
                                let btn = egui::Button::new(
                                    RichText::new(preset.short_label()).size(11.0).color(
                                        if active {
                                            colors::on_primary_container()
                                        } else {
                                            colors::on_surface_muted()
                                        },
                                    ),
                                )
                                .fill(if active {
                                    colors::primary_container()
                                } else {
                                    colors::surface_elevated()
                                })
                                .stroke(Stroke::new(
                                    1.0_f32,
                                    if active {
                                        colors::primary()
                                    } else {
                                        colors::border_crisp()
                                    },
                                ))
                                .rounding(Rounding::same(6.0));
                                if ui.add(btn).clicked() && self.aspect_preset != preset {
                                    let before = self.snapshot_editable();
                                    self.aspect_preset = preset;
                                    let (w, h) = preset.dimensions_1080();
                                    self.engine.timeline.width = w;
                                    self.engine.timeline.height = h;
                                    let after = self.snapshot_editable();
                                    self.event_log.record(
                                        "user",
                                        format!("Reframe {}", preset.short_label()),
                                        before,
                                        after,
                                    );
                                    let msg = format!(
                                        "Reframed canvas to {} ({w}x{h})",
                                        preset.display_name()
                                    );
                                    self.status_banner = msg.clone();
                                    self.logs.info("saas", msg);
                                    if self.settings.autosave_enabled {
                                        self.save_project_local();
                                    }
                                    self.engine.dirty.mark_dirty();
                                }
                            }
                        });
                        ui.label(
                            RichText::new(format!(
                                "{} · {}x{}",
                                self.aspect_preset.display_name(),
                                self.engine.timeline.width,
                                self.engine.timeline.height
                            ))
                            .monospace()
                            .size(10.0)
                            .color(colors::on_surface_dim()),
                        );
                    });

                ui.add_space(8.0);

                // 2. Shorts Virality Score Card (OpusClip-style)
                let viral = score_timeline_for_shorts(&self.engine.timeline);
                let score_color = if viral.score >= 80 {
                    colors::telemetry_green()
                } else if viral.score >= 60 {
                    colors::warning()
                } else {
                    colors::error()
                };
                egui::Frame::none()
                    .fill(colors::surface_base())
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                    .rounding(Rounding::same(6.0))
                    .inner_margin(egui::Margin::same(10.0))
                    .show(ui, |ui| {
                        ui.set_width(ui.available_width());
                        ui.horizontal(|ui| {
                            ui.label(
                                RichText::new("Shorts score")
                                    .strong()
                                    .size(11.5)
                                    .color(colors::on_surface()),
                            );
                            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                                ui.label(
                                    RichText::new(format!("{}/100", viral.score))
                                        .monospace()
                                        .strong()
                                        .size(13.0)
                                        .color(score_color),
                                );
                            });
                        });
                        ui.add_space(4.0);
                        for (lbl, val) in [
                            ("Hook", viral.hook_strength),
                            ("Pacing", viral.pacing_score),
                            ("Duration", viral.duration_score),
                        ] {
                            ui.add(
                                egui::ProgressBar::new(val as f32 / 100.0)
                                    .desired_height(14.0)
                                    .text(format!("{lbl}: {val}")),
                            );
                        }
                        ui.add_space(4.0);
                        ui.add(
                            egui::Label::new(
                                RichText::new(&viral.recommendation)
                                    .size(10.0)
                                    .color(colors::on_surface_muted()),
                            )
                            .wrap(),
                        );
                    });

                ui.add_space(8.0);

                // 3. Brand Kit Governance Card (VEED / CapCut SaaS)
                egui::Frame::none()
                    .fill(colors::surface_base())
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                    .rounding(Rounding::same(6.0))
                    .inner_margin(egui::Margin::same(10.0))
                    .show(ui, |ui| {
                        ui.set_width(ui.available_width());
                        ui.label(
                            RichText::new("Brand kit")
                                .strong()
                                .size(11.5)
                                .color(colors::on_surface()),
                        );
                        ui.add_space(4.0);
                        ui.horizontal(|ui| {
                            ui.add_sized([52.0, 20.0], egui::Label::new("Name"));
                            ui.text_edit_singleline(&mut self.brand_kit.name);
                        });
                        ui.horizontal(|ui| {
                            ui.add_sized([52.0, 20.0], egui::Label::new("Font"));
                            ui.text_edit_singleline(&mut self.brand_kit.font_family);
                        });
                        ui.checkbox(&mut self.brand_kit.watermark_enabled, "Enforce watermark");
                        ui.add(
                            egui::Slider::new(&mut self.brand_kit.target_lufs, -24.0..=-9.0)
                                .text("Target LUFS"),
                        );
                        ui.add(
                            egui::Slider::new(&mut self.brand_kit.safe_margin_pct, 2..=16)
                                .text("Safe Margin %"),
                        );
                    });

                ui.add_space(8.0);

                // 4. Transcript Filler & Silence Cleanup (Descript-style EN + AR)
                egui::Frame::none()
                    .fill(colors::surface_base())
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                    .rounding(Rounding::same(6.0))
                    .inner_margin(egui::Margin::same(10.0))
                    .show(ui, |ui| {
                        ui.set_width(ui.available_width());
                        ui.label(
                            RichText::new("Transcript cleanup (EN + AR)")
                                .strong()
                                .size(11.5)
                                .color(colors::on_surface()),
                        );
                        ui.add_space(4.0);
                        if ui
                            .add(
                                egui::Button::new("Scan Fillers & Silences")
                                    .min_size(Vec2::new(ui.available_width(), 24.0)),
                            )
                            .clicked()
                        {
                            let sample = vec![
                                TranscriptSegment {
                                    id: "t1".into(),
                                    start_ms: 0,
                                    end_ms: 1800,
                                    speaker: "Host".into(),
                                    text: "So um welcome to Shadow Studio".into(),
                                },
                                TranscriptSegment {
                                    id: "t2".into(),
                                    start_ms: 2900,
                                    end_ms: 4800,
                                    speaker: "Guest".into(),
                                    text: "يعني التجربة سريعة وممتازة".into(),
                                },
                            ];
                            self.cleanup_suggestions = detect_fillers_and_silences(&sample, 700);
                            self.logs.info(
                                "saas",
                                format!(
                                    "Transcript scan found {} cleanup candidates",
                                    self.cleanup_suggestions.len()
                                ),
                            );
                            self.engine.dirty.mark_dirty();
                        }
                        for sug in &self.cleanup_suggestions {
                            let badge = match sug.kind {
                                CleanupKind::SilenceGap => "SILENCE",
                                CleanupKind::FillerWord(_) => "FILLER",
                            };
                            ui.label(
                                RichText::new(format!(
                                    "[{badge}] {} — {}",
                                    self.engine.timeline.format_timecode(sug.start_ms),
                                    sug.reason
                                ))
                                .monospace()
                                .size(10.0)
                                .color(colors::warning()),
                            );
                        }
                        ui.add_space(4.0);
                        ui.horizontal(|ui| {
                            if ui.small_button("Export SRT").clicked() {
                                self.export_subtitles_local("srt");
                            }
                            if ui.small_button("Export VTT").clicked() {
                                self.export_subtitles_local("vtt");
                            }
                        });
                    });

                ui.add_space(8.0);

                // 5. Timecode Review Comments (Frame.io-style)
                egui::Frame::none()
                    .fill(colors::surface_base())
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                    .rounding(Rounding::same(6.0))
                    .inner_margin(egui::Margin::same(10.0))
                    .show(ui, |ui| {
                        ui.set_width(ui.available_width());
                        ui.label(
                            RichText::new(format!(
                                "Review notes ({})",
                                self.review_comments.len()
                            ))
                            .strong()
                            .size(11.5)
                            .color(colors::on_surface()),
                        );
                        ui.add_space(4.0);
                        ui.horizontal(|ui| {
                            ui.add(
                                egui::TextEdit::singleline(&mut self.comment_draft)
                                    .hint_text("Pin note at playhead...")
                                    .desired_width((ui.available_width() - 54.0).max(80.0)),
                            );
                            if ui.button("Pin").clicked() && !self.comment_draft.trim().is_empty() {
                                let body = std::mem::take(&mut self.comment_draft)
                                    .trim()
                                    .to_string();
                                let ts = self.engine.timeline.playhead_ms;
                                let id = self.next_comment_id;
                                self.next_comment_id += 1;
                                self.review_comments.push(ReviewComment {
                                    id,
                                    author: "You".into(),
                                    timestamp_ms: ts,
                                    body,
                                    resolved: false,
                                });
                                self.logs.info(
                                    "review",
                                    format!(
                                        "Pinned comment #{id} at {}",
                                        self.engine.timeline.format_timecode(ts)
                                    ),
                                );
                                self.engine.dirty.mark_dirty();
                            }
                        });
                        ui.add_space(4.0);
                        for comment in &mut self.review_comments {
                            let tc = self.engine.timeline.format_timecode(comment.timestamp_ms);
                            ui.horizontal(|ui| {
                                ui.checkbox(&mut comment.resolved, "");
                                if ui
                                    .small_button(
                                        RichText::new(tc)
                                            .monospace()
                                            .size(9.5)
                                            .color(colors::on_primary_container()),
                                    )
                                    .clicked()
                                {
                                    seek_to_ms = Some(comment.timestamp_ms);
                                }
                                let text_color = if comment.resolved {
                                    colors::on_surface_dim()
                                } else {
                                    colors::on_surface()
                                };
                                ui.add(
                                    egui::Label::new(
                                        RichText::new(format!(
                                            "{}: {}",
                                            comment.author, comment.body
                                        ))
                                        .size(10.5)
                                        .color(text_color),
                                    )
                                    .wrap(),
                                );
                            });
                        }
                    });

                ui.add_space(8.0);

                // 6. Composio MCP Integration (hexagonal ToolBridgePort)
                egui::Frame::none()
                    .fill(colors::surface_base())
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                    .rounding(Rounding::same(6.0))
                    .inner_margin(egui::Margin::same(10.0))
                    .show(ui, |ui| {
                        ui.set_width(ui.available_width());
                        ui.label(
                            RichText::new("Composio MCP bridge")
                                .strong()
                                .size(11.0)
                                .color(colors::on_surface()),
                        );
                        ui.add(
                            egui::TextEdit::singleline(&mut self.mcp_endpoint)
                                .hint_text("https://connect.composio.dev/mcp")
                                .desired_width(f32::INFINITY),
                        );
                        ui.add(
                            egui::TextEdit::singleline(&mut self.mcp_api_key)
                                .password(true)
                                .hint_text("x-consumer-api-key (session only)")
                                .desired_width(f32::INFINITY),
                        );
                        let connect_label = if self.mcp_busy {
                            "Connecting..."
                        } else {
                            "Connect & list tools"
                        };
                        if ui
                            .add_enabled(
                                !self.mcp_busy && !self.mcp_api_key.trim().is_empty(),
                                egui::Button::new(connect_label)
                                    .min_size(Vec2::new(ui.available_width(), 24.0)),
                            )
                            .clicked()
                        {
                            self.mcp_busy = true;
                            self.mcp_status = "Connecting to Composio MCP...".into();
                            let cfg = McpClientConfig::composio(self.mcp_api_key.trim())
                                .with_url(self.mcp_endpoint.trim());
                            let tx = self.bg_tx.clone();
                            let repaint_ctx = ctx.clone();
                            self.pending_bg_jobs += 1;
                            std::thread::spawn(move || {
                                let res = McpClient::new(cfg)
                                    .and_then(|mut c| {
                                        let _ = c.initialize()?;
                                        c.list_tools()
                                    })
                                    .map(|tools| tools.into_iter().map(|t| t.name).collect())
                                    .map_err(|e| e.to_string());
                                let _ = tx.send(BgTaskResult::McpToolsListed { result: res });
                                repaint_ctx.request_repaint();
                            });
                            self.engine.dirty.mark_dirty();
                        }
                        let st_lower = self.mcp_status.to_ascii_lowercase();
                        let st_col = if st_lower.contains("err") || st_lower.contains("fail") {
                            colors::error()
                        } else if st_lower.contains("connected") {
                            colors::telemetry_green()
                        } else {
                            colors::on_surface_muted()
                        };
                        ui.add(
                            egui::Label::new(
                                RichText::new(&self.mcp_status).size(10.0).color(st_col),
                            )
                            .wrap(),
                        );
                        for tool_name in self.mcp_tools.iter().take(6) {
                            ui.label(
                                RichText::new(format!("• {tool_name}"))
                                    .monospace()
                                    .size(9.5)
                                    .color(colors::on_surface_dim()),
                            );
                        }
                    });

                ui.add_space(8.0);

                // 7. Read-only 56-role Specialist Team Directory
                render_team_directory_card(ui, &self.team_roles, &mut self.team_search);
            });

        if let Some(ms) = seek_to_ms {
            self.engine.dispatch(StudioEvent::SeekMs(ms));
        }
    }

    fn render_chat_tab(&mut self, ui: &mut egui::Ui, ctx: &egui::Context) {
        let mut provider_log_msg: Option<String> = None;

        // Top Card inside Chat UI: Single Model bar OR Multi-Agent Target Selector
        egui::Frame::none()
            .fill(colors::surface_base())
            .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
            .rounding(Rounding::same(6.0))
            .inner_margin(egui::Margin::same(8.0))
            .show(ui, |ui| {
                if self.orchestration_mode == OrchestrationMode::SingleModel {
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Provider:")
                                .size(10.5)
                                .color(colors::on_surface_muted()),
                        );
                        let current = self.single_model.provider;
                        let mut next_provider = current;
                        egui::ComboBox::from_id_salt("single_chat_quick_provider")
                            .selected_text(current.display_name())
                            .width(160.0)
                            .show_ui(ui, |ui| {
                                for &p in ProviderKind::all() {
                                    ui.selectable_value(&mut next_provider, p, p.display_name());
                                }
                            });
                        if next_provider != current {
                            self.single_model.set_provider(next_provider);
                            provider_log_msg = Some(format!(
                                "Single Model provider switched to {}",
                                next_provider.display_name()
                            ));
                            self.engine.dirty.mark_dirty();
                        }
                        if ui.small_button("Configure").clicked() {
                            self.left_tab = LeftHubTab::Providers;
                        }
                    });
                    ui.label(
                        RichText::new(format!(
                            "Model: {} · {}",
                            self.single_model.active_model_or_default(),
                            if self.single_model.can_call_live() {
                                "Live Ready"
                            } else {
                                "Local Preview (add key or pick Ollama)"
                            }
                        ))
                        .monospace()
                        .size(10.0)
                        .color(if self.single_model.can_call_live() {
                            colors::telemetry_green()
                        } else {
                            colors::warning()
                        }),
                    );
                } else {
                    let enabled_count = self.agents.iter().filter(|a| a.enabled).count();
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new(format!("Team ({enabled_count}/4):"))
                                .size(10.5)
                                .color(colors::on_surface_muted()),
                        );
                        egui::ComboBox::from_id_salt("chat_target_selector")
                            .selected_text(self.chat.target.display_name())
                            .width(195.0)
                            .show_ui(ui, |ui| {
                                for &t in ChatTarget::all() {
                                    if ui
                                        .selectable_value(
                                            &mut self.chat.target,
                                            t,
                                            t.display_name(),
                                        )
                                        .clicked()
                                    {
                                        self.engine.dirty.mark_dirty();
                                    }
                                }
                            });
                    });

                    if let ChatTarget::Single(role) = self.chat.target {
                        if let Some(card) = self.agents.iter_mut().find(|a| a.role == role) {
                            ui.add_space(4.0);
                            ui.horizontal(|ui| {
                                ui.label(
                                    RichText::new("Provider:")
                                        .size(10.5)
                                        .color(colors::on_surface_muted()),
                                );
                                let current = card.provider;
                                let mut next_provider = current;
                                egui::ComboBox::from_id_salt("chat_quick_provider")
                                    .selected_text(current.display_name())
                                    .width(150.0)
                                    .show_ui(ui, |ui| {
                                        for &p in ProviderKind::all() {
                                            ui.selectable_value(
                                                &mut next_provider,
                                                p,
                                                p.display_name(),
                                            );
                                        }
                                    });
                                if next_provider != current {
                                    card.set_provider(next_provider);
                                    provider_log_msg = Some(format!(
                                        "{} provider switched to {}",
                                        role.display_name(),
                                        next_provider.display_name()
                                    ));
                                    self.engine.dirty.mark_dirty();
                                }
                                if ui.small_button("Keys/Models").clicked() {
                                    self.left_tab = LeftHubTab::Providers;
                                }
                            });
                            ui.label(
                                RichText::new(format!(
                                    "Model: {} · {}",
                                    card.active_model_or_default(),
                                    if card.can_call_live() {
                                        "Live Ready"
                                    } else {
                                        "Local Preview (set key or pick Ollama)"
                                    }
                                ))
                                .monospace()
                                .size(10.0)
                                .color(if card.can_call_live() {
                                    colors::telemetry_green()
                                } else {
                                    colors::warning()
                                }),
                            );
                        }
                    }
                }
            });

        if let Some(msg) = provider_log_msg {
            self.logs.info("gateway", msg);
        }

        ui.add_space(6.0);

        // Quick Starter Prompt Chips
        let mut quick_prompt: Option<String> = None;
        let single_busy = self.orchestration_mode == OrchestrationMode::SingleModel
            && self.single_model.is_busy;
        ui.horizontal_wrapped(|ui| {
            for &(label, prompt) in ChatSession::starter_prompts() {
                let chip = egui::Button::new(
                    RichText::new(label)
                        .size(10.0)
                        .color(colors::on_primary_container()),
                )
                .fill(colors::surface_elevated())
                .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                .rounding(Rounding::same(6.0));
                if ui.add_enabled(!single_busy, chip).clicked() {
                    quick_prompt = Some(prompt.to_string());
                }
            }
        });

        ui.add_space(6.0);

        // Scrollable Chat Transcript
        let composer_height = 88.0;
        let transcript_height = (ui.available_height() - composer_height).max(110.0);
        let mut retry_requested = false;
        let mut open_providers_requested = false;
        let mut copy_status: Option<String> = None;

        egui::ScrollArea::vertical()
            .id_salt("kestrel_chat_scroll")
            .max_height(transcript_height)
            .stick_to_bottom(true)
            .show(ui, |ui| {
                for msg in &self.chat.messages {
                    let (bg, border, title_color, title) = match &msg.sender {
                        ChatSender::User => (
                            colors::primary_container(),
                            colors::primary(),
                            colors::on_primary_container(),
                            "You".to_string(),
                        ),
                        ChatSender::System => (
                            colors::surface_base(),
                            colors::border_crisp(),
                            colors::on_surface_muted(),
                            msg.provider_badge.clone(),
                        ),
                        ChatSender::SingleAssistant => {
                            if msg.is_error {
                                (
                                    colors::surface_base(),
                                    colors::error(),
                                    colors::error(),
                                    format!("Assistant · {}", msg.provider_badge),
                                )
                            } else {
                                (
                                    colors::surface_base(),
                                    colors::telemetry_green(),
                                    colors::telemetry_green(),
                                    format!("Assistant · {}", msg.provider_badge),
                                )
                            }
                        }
                        ChatSender::Agent(role) => {
                            if msg.is_error {
                                (
                                    colors::surface_base(),
                                    colors::error(),
                                    colors::error(),
                                    format!("{} · {}", role.display_name(), msg.provider_badge),
                                )
                            } else {
                                (
                                    colors::surface_base(),
                                    colors::telemetry_green(),
                                    colors::telemetry_green(),
                                    format!("{} · {}", role.display_name(), msg.provider_badge),
                                )
                            }
                        }
                    };

                    egui::Frame::none()
                        .fill(bg)
                        .stroke(Stroke::new(1.0_f32, border))
                        .rounding(Rounding::same(6.0))
                        .inner_margin(egui::Margin::same(8.0))
                        .show(ui, |ui| {
                            ui.set_width(ui.available_width());
                            ui.horizontal(|ui| {
                                ui.label(
                                    RichText::new(title).strong().size(10.5).color(title_color),
                                );
                                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                                    let meta = match msg.latency_ms {
                                        Some(ms) => format!("{ms}ms · ~{} tok", msg.tokens_est),
                                        None if msg.tokens_est > 0 => {
                                            format!("~{} tok", msg.tokens_est)
                                        }
                                        None => String::new(),
                                    };
                                    if !meta.is_empty() {
                                        ui.label(
                                            RichText::new(meta)
                                                .monospace()
                                                .size(9.5)
                                                .color(colors::on_surface_dim()),
                                        );
                                    }
                                });
                            });
                            ui.add_space(3.0);
                            ui.add(
                                egui::Label::new(
                                    RichText::new(&msg.text)
                                        .size(11.5)
                                        .color(colors::on_surface()),
                                )
                                .wrap()
                                .selectable(true),
                            );
                            ui.add_space(4.0);
                            ui.horizontal(|ui| {
                                if ui.small_button("Copy").clicked() {
                                    ctx.copy_text(msg.text.clone());
                                    copy_status = Some("Copied message to clipboard".into());
                                }
                                if msg.is_error {
                                    if ui.small_button("Retry").clicked() {
                                        retry_requested = true;
                                    }
                                    if ui.small_button("Providers").clicked() {
                                        open_providers_requested = true;
                                    }
                                }
                            });
                        });
                    ui.add_space(6.0);
                }

                if self.chat.awaiting_reply {
                    ui.label(
                        RichText::new("Waiting for live provider response...")
                            .monospace()
                            .size(10.5)
                            .color(colors::on_primary_container()),
                    );
                }
            });

        ui.add_space(6.0);

        // Composer Box
        let mut send_now = false;
        let text_resp = ui.add(
            egui::TextEdit::multiline(&mut self.chat.input_draft)
                .desired_rows(2)
                .desired_width(f32::INFINITY)
                .hint_text("Type a prompt (Ctrl+Enter or Send)..."),
        );
        if text_resp.has_focus()
            && ui.input(|i| i.key_pressed(egui::Key::Enter) && i.modifiers.ctrl)
        {
            send_now = true;
        }

        ui.add_space(4.0);
        ui.horizontal(|ui| {
            let send_label = if single_busy { "Sending..." } else { "Send" };
            let send_btn = egui::Button::new(
                RichText::new(send_label)
                    .strong()
                    .size(11.5)
                    .color(colors::on_primary()),
            )
            .fill(if single_busy {
                colors::surface_hover()
            } else {
                colors::primary()
            })
            .rounding(Rounding::same(6.0));
            if ui.add_enabled(!single_busy, send_btn).clicked() {
                send_now = true;
            }
            if ui.button("Clear").clicked() {
                let still_in_flight = self.pending_chat_jobs > 0;
                self.chat.clear();
                self.chat.awaiting_reply = still_in_flight;
                self.logs.info("chat", "Cleared chat transcript");
                self.engine.dirty.mark_dirty();
            }
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                ui.label(
                    RichText::new("Ctrl+Enter")
                        .monospace()
                        .size(9.5)
                        .color(colors::on_surface_dim()),
                );
            });
        });

        if single_busy {
            send_now = false;
        }

        if let Some(st) = copy_status {
            self.status_banner = st;
        }
        if open_providers_requested {
            self.left_tab = LeftHubTab::Providers;
            self.engine.dirty.mark_dirty();
        }
        if retry_requested {
            if let Some(last_user) = self
                .chat
                .messages
                .iter()
                .rev()
                .find(|m| m.sender == ChatSender::User)
                .map(|m| m.text.clone())
            {
                self.submit_chat_prompt(last_user, ctx);
            }
        } else if let Some(p) = quick_prompt {
            self.submit_chat_prompt(p, ctx);
        } else if send_now {
            let draft = std::mem::take(&mut self.chat.input_draft);
            self.submit_chat_prompt(draft, ctx);
        }
    }

    fn render_provider_card_ui(
        ui: &mut egui::Ui,
        card: &mut AgentUiCard,
        id_prefix: &str,
        title: &str,
        show_enable_toggle: bool,
    ) -> (bool, Option<String>) {
        let mut clicked_discover = false;
        let mut log_event: Option<String> = None;

        egui::Frame::none()
            .fill(colors::surface_base())
            .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
            .rounding(Rounding::same(6.0))
            .inner_margin(egui::Margin::same(10.0))
            .show(ui, |ui| {
                ui.set_width(ui.available_width());
                ui.horizontal(|ui| {
                    if show_enable_toggle && ui.checkbox(&mut card.enabled, "").changed() {
                        log_event = Some(format!(
                            "{title} {} in Team Mode",
                            if card.enabled { "enabled" } else { "disabled" }
                        ));
                    }
                    ui.label(
                        RichText::new(title).strong().size(12.0).color(
                            if show_enable_toggle && !card.enabled {
                                colors::on_surface_dim()
                            } else {
                                colors::on_surface()
                            },
                        ),
                    );
                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        let state_txt = if show_enable_toggle && !card.enabled {
                            "Disabled"
                        } else if card.is_busy {
                            "Busy..."
                        } else if card.can_call_live() {
                            "Live Ready"
                        } else {
                            "Needs Key"
                        };
                        ui.label(
                            RichText::new(state_txt)
                                .monospace()
                                .size(10.0)
                                .color(if show_enable_toggle && !card.enabled {
                                    colors::on_surface_dim()
                                } else if card.is_busy {
                                    colors::on_primary_container()
                                } else if card.can_call_live() {
                                    colors::telemetry_green()
                                } else {
                                    colors::warning()
                                }),
                        );
                    });
                });

                if show_enable_toggle && !card.enabled {
                    return;
                }

                ui.add_space(6.0);
                let label_w = 60.0;

                ui.horizontal(|ui| {
                    ui.add_sized(
                        [label_w, 20.0],
                        egui::Label::new(
                            RichText::new("Provider")
                                .size(10.5)
                                .color(colors::on_surface_muted()),
                        ),
                    );
                    let current = card.provider;
                    let mut chosen = current;
                    let combo_w = ui.available_width().max(120.0);
                    egui::ComboBox::from_id_salt(format!("prov_{id_prefix}"))
                        .selected_text(current.display_name())
                        .width(combo_w)
                        .show_ui(ui, |ui| {
                            for &p in ProviderKind::all() {
                                ui.selectable_value(&mut chosen, p, p.display_name());
                            }
                        });
                    if chosen != current {
                        card.set_provider(chosen);
                        log_event = Some(format!(
                            "{title}: switched provider to {}",
                            chosen.display_name()
                        ));
                    }
                });

                ui.horizontal(|ui| {
                    ui.add_sized(
                        [label_w, 20.0],
                        egui::Label::new(
                            RichText::new("Base URL")
                                .size(10.5)
                                .color(colors::on_surface_muted()),
                        ),
                    );
                    ui.add(
                        egui::TextEdit::singleline(&mut card.base_url)
                            .desired_width(f32::INFINITY)
                            .hint_text("https://.../v1"),
                    );
                });

                ui.horizontal(|ui| {
                    ui.add_sized(
                        [label_w, 20.0],
                        egui::Label::new(
                            RichText::new("API Key")
                                .size(10.5)
                                .color(colors::on_surface_muted()),
                        ),
                    );
                    let hint = if card.provider.requires_api_key() {
                        "Required"
                    } else {
                        "Optional (local)"
                    };
                    ui.add(
                        egui::TextEdit::singleline(&mut card.api_key)
                            .password(true)
                            .hint_text(hint)
                            .desired_width(f32::INFINITY),
                    );
                });

                let discover_label = if card.is_busy {
                    "Discovering live models..."
                } else {
                    "Discover Live Models"
                };
                if ui
                    .add_enabled(
                        !card.is_busy,
                        egui::Button::new(
                            RichText::new(discover_label).size(11.0),
                        )
                        .min_size(Vec2::new(ui.available_width(), 24.0)),
                    )
                    .clicked()
                {
                    clicked_discover = true;
                }

                if !card.discovered_models.is_empty() {
                    ui.horizontal(|ui| {
                        ui.add_sized(
                            [label_w, 20.0],
                            egui::Label::new(
                                RichText::new(format!("Models ({})", card.discovered_models.len()))
                                    .size(10.0)
                                    .color(colors::on_surface_muted()),
                            ),
                        );
                        let selected_preview = if card.selected_model.is_empty() {
                            "Pick discovered model...".to_string()
                        } else {
                            card.selected_model.clone()
                        };
                        let combo_w = ui.available_width().max(120.0);
                        egui::ComboBox::from_id_salt(format!("model_pick_{id_prefix}"))
                            .selected_text(selected_preview)
                            .width(combo_w)
                            .show_ui(ui, |ui| {
                                for m in &card.discovered_models {
                                    ui.selectable_value(
                                        &mut card.selected_model,
                                        m.id.clone(),
                                        format!("{} ({})", m.display_name, m.id),
                                    );
                                }
                            });
                    });
                }

                ui.horizontal(|ui| {
                    ui.add_sized(
                        [label_w, 20.0],
                        egui::Label::new(
                            RichText::new("Model ID")
                                .size(10.5)
                                .color(colors::on_surface_muted()),
                        ),
                    );
                    ui.add(
                        egui::TextEdit::singleline(&mut card.selected_model)
                            .hint_text(card.provider.default_model_hint())
                            .desired_width(f32::INFINITY),
                    );
                });

                egui::CollapsingHeader::new(
                    RichText::new("Fallback Provider (Circuit Breaker)")
                        .size(10.0)
                        .color(colors::on_surface_dim()),
                )
                .id_salt(format!("fb_hdr_{id_prefix}"))
                .show(ui, |ui| {
                    let current_fb = card.fallback_provider;
                    let mut next_fb = current_fb;
                    let fb_label = current_fb
                        .map(|p| p.display_name())
                        .unwrap_or("None (disabled)");
                    let fb_w = ui.available_width().max(120.0);
                    egui::ComboBox::from_id_salt(format!("fb_sel_{id_prefix}"))
                        .selected_text(fb_label)
                        .width(fb_w)
                        .show_ui(ui, |ui| {
                            ui.selectable_value(&mut next_fb, None, "None (disabled)");
                            for &p in ProviderKind::all() {
                                ui.selectable_value(&mut next_fb, Some(p), p.display_name());
                            }
                        });
                    if next_fb != current_fb {
                        card.set_fallback_provider(next_fb);
                    }
                    if card.fallback_provider.is_some() {
                        ui.add(
                            egui::TextEdit::singleline(&mut card.fallback_base_url)
                                .hint_text("Fallback Base URL")
                                .desired_width(f32::INFINITY),
                        );
                        ui.add(
                            egui::TextEdit::singleline(&mut card.fallback_api_key)
                                .password(true)
                                .hint_text("Fallback API Key")
                                .desired_width(f32::INFINITY),
                        );
                    }
                });

                let status_lower = card.status_note.to_ascii_lowercase();
                let status_color = if status_lower.contains("err") || status_lower.contains("fail") {
                    colors::error()
                } else if status_lower.contains("live model") {
                    colors::telemetry_green()
                } else {
                    colors::on_surface_dim()
                };
                ui.add(
                    egui::Label::new(
                        RichText::new(&card.status_note)
                            .size(10.0)
                            .color(status_color),
                    )
                    .wrap(),
                );
            });

        (clicked_discover, log_event)
    }

    fn render_providers_tab(&mut self, ui: &mut egui::Ui, ctx: &egui::Context) {
        let mut discover_request: Option<(AgentRole, bool)> = None;
        let mut pending_logs: Vec<String> = Vec::new();

        egui::ScrollArea::vertical()
            .id_salt("kestrel_providers_scroll")
            .show(ui, |ui| {
                if self.orchestration_mode == OrchestrationMode::SingleModel {
                    ui.label(
                        RichText::new(
                            "Single Model Mode: configure 1 provider & model freely. Switch to 'Team Mode (Optional)' above only if you want multiple models.",
                        )
                        .size(10.5)
                        .color(colors::on_surface_muted()),
                    );
                    ui.add_space(6.0);

                    let (clicked, log_ev) = Self::render_provider_card_ui(
                        ui,
                        &mut self.single_model,
                        "single_primary",
                        "Primary AI Model",
                        false,
                    );
                    if clicked {
                        discover_request = Some((AgentRole::Designer, true));
                    }
                    if let Some(msg) = log_ev {
                        pending_logs.push(msg);
                    }
                } else {
                    ui.label(
                        RichText::new(
                            "Team Mode (Optional): check the roles you want active and assign any provider & model to each.",
                        )
                        .size(10.5)
                        .color(colors::on_surface_muted()),
                    );
                    ui.add_space(6.0);

                    for card in &mut self.agents {
                        let title = card.role.display_name().to_string();
                        let id_prefix = format!("{:?}", card.role);
                        let (clicked, log_ev) = Self::render_provider_card_ui(
                            ui,
                            card,
                            &id_prefix,
                            &title,
                            true,
                        );
                        if clicked {
                            discover_request = Some((card.role, false));
                        }
                        if let Some(msg) = log_ev {
                            pending_logs.push(msg);
                        }
                        ui.add_space(6.0);
                    }
                }

                ui.add_space(6.0);
                if ui.button("Run Blackboard Delta (<1K tok)").clicked() {
                    let next_rev = self.engine.blackboard.revision + 1;
                    let patch = BlackboardPatch {
                        author: AgentRole::Designer,
                        revision: next_rev,
                        ops: vec![PatchOp::AdvanceCursor {
                            step_id: format!("delta_rev_{next_rev}"),
                        }],
                    };
                    if self
                        .engine
                        .blackboard
                        .apply_patch(&patch, &mut self.engine.timeline)
                        .is_ok()
                    {
                        let msg = format!(
                            "Applied Blackboard Delta rev {next_rev} (~{} tokens)",
                            self.engine.blackboard.last_patch_tokens
                        );
                        self.status_banner = msg.clone();
                        pending_logs.push(msg);
                        self.engine.dirty.mark_dirty();
                    }
                }
            });

        for msg in pending_logs {
            self.logs.info("provider", msg);
        }
        if let Some((role, is_single)) = discover_request {
            self.spawn_discover_models(role, is_single, ctx);
        }
    }

    fn render_right_inspector(&mut self, ctx: &egui::Context) {
        egui::SidePanel::right("zone4_inspector_dsp")
            .exact_width(280.0)
            .resizable(false)
            .frame(
                egui::Frame::none()
                    .fill(colors::surface_panel())
                    .inner_margin(egui::Margin::same(12.0))
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp())),
            )
            .show(ctx, |ui| {
                egui::ScrollArea::vertical()
                    .id_salt("kestrel_inspector_scroll")
                    .show(ui, |ui| {
                        let mode_title = match self.engine.mode {
                            StudioMode::Lottie2D => "Motion inspector",
                            StudioMode::PixelCraft => "Pixel inspector",
                            StudioMode::Scene3D => "Scene inspector",
                            StudioMode::SoundStudio => "Audio inspector",
                            StudioMode::WebExport => "Export inspector",
                        };
                        ui.label(
                            RichText::new(mode_title)
                                .strong()
                                .size(12.5)
                                .color(colors::on_surface()),
                        );
                        ui.add_space(6.0);

                        // Progressive Disclosure: expand primary controls matching active mode.
                        let audio_primary = self.engine.mode == StudioMode::SoundStudio;
                        let motion_primary = self.engine.mode == StudioMode::Lottie2D;
                        let pixel_primary = self.engine.mode == StudioMode::PixelCraft;

                        if pixel_primary {
                            ui.label(
                                RichText::new("Pixel grid")
                                    .strong()
                                    .size(11.5)
                                    .color(colors::on_surface()),
                            );
                            if ui
                                .add(
                                    egui::Slider::new(&mut self.pixel_size, 2..=24)
                                        .text("Pixel size"),
                                )
                                .changed()
                            {
                                self.engine.dirty.mark_dirty();
                            }
                            ui.separator();
                        }

                        egui::CollapsingHeader::new(
                            RichText::new("Sound mixer").strong().size(11.5),
                        )
                        .id_salt("kadr_insp_audio")
                        .default_open(audio_primary || self.engine.mode == StudioMode::Scene3D)
                        .show(ui, |ui| {
                            ui.horizontal(|ui| {
                                ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                                    if ui.small_button("Reset").clicked() {
                                        self.dsp_params = DspParams::default();
                                        self.engine.dirty.mark_dirty();
                                    }
                                });
                            });
                            let mut dsp_changed = false;
                            dsp_changed |= ui
                                .add(
                                    egui::Slider::new(&mut self.dsp_params.low_gain_db, -12.0..=12.0)
                                        .text("Low dB"),
                                )
                                .changed();
                            dsp_changed |= ui
                                .add(
                                    egui::Slider::new(&mut self.dsp_params.mid_gain_db, -12.0..=12.0)
                                        .text("Mid dB"),
                                )
                                .changed();
                            dsp_changed |= ui
                                .add(
                                    egui::Slider::new(&mut self.dsp_params.high_gain_db, -12.0..=12.0)
                                        .text("High dB"),
                                )
                                .changed();
                            dsp_changed |= ui
                                .add(
                                    egui::Slider::new(&mut self.dsp_params.comp_ratio, 1.0..=10.0)
                                        .text("Comp ratio"),
                                )
                                .changed();
                            dsp_changed |= ui
                                .add(
                                    egui::Slider::new(&mut self.dsp_params.reverb_mix, 0.0..=1.0)
                                        .text("Reverb mix"),
                                )
                                .changed();
                            dsp_changed |= ui
                                .add(
                                    egui::Slider::new(
                                        &mut self.dsp_params.master_gain_db,
                                        -18.0..=12.0,
                                    )
                                    .text("Master dB"),
                                )
                                .changed();
                            if dsp_changed {
                                self.engine.dirty.mark_dirty();
                            }
                            if ui.button("Preview offline SFX whoosh").clicked() {
                                let mut buf = synthesize_sfx_stereo(SfxPreset::Whoosh, 48_000, 250);
                                self.dsp_processor
                                    .process_stereo_inplace(&mut buf, &self.dsp_params);
                                let msg = format!(
                                    "Offline DSP rendered {} stereo samples (0 downloads)",
                                    buf.len() / 2
                                );
                                self.status_banner = msg.clone();
                                self.logs.success("dsp", msg);
                                self.engine.dirty.mark_dirty();
                            }
                        });

                        ui.add_space(4.0);

                        egui::CollapsingHeader::new(
                            RichText::new("Spring motion").strong().size(11.5),
                        )
                        .id_salt("kadr_insp_spring")
                        .default_open(motion_primary || self.engine.mode == StudioMode::WebExport)
                        .show(ui, |ui| {
                            let mut spring_changed = false;
                            spring_changed |= ui
                                .add(
                                    egui::Slider::new(&mut self.spring_cfg.stiffness, 50.0..=500.0)
                                        .text("Stiffness"),
                                )
                                .changed();
                            spring_changed |= ui
                                .add(
                                    egui::Slider::new(&mut self.spring_cfg.damping, 5.0..=60.0)
                                        .text("Damping"),
                                )
                                .changed();
                            if spring_changed {
                                self.engine.dirty.mark_dirty();
                            }
                            if ui.button("Emit Framer Motion TSX").clicked() {
                                self.exported_code_preview =
                                    emit_framer_motion_tsx(&FramerMotionExportSpec {
                                        component_name: "KadrMotionLayer".into(),
                                        initial_x: -32.0,
                                        target_x: 0.0,
                                        initial_opacity: 0.0,
                                        target_opacity: 1.0,
                                        spring: self.spring_cfg,
                                    });
                                self.engine
                                    .dispatch(StudioEvent::SwitchMode(StudioMode::WebExport));
                                self.logs.success(
                                    "export",
                                    format!(
                                        "Generated Framer Motion TSX (stiffness={:.0}, damping={:.0})",
                                        self.spring_cfg.stiffness, self.spring_cfg.damping
                                    ),
                                );
                            }
                        });

                        ui.separator();
                        ui.label(
                            RichText::new(format!(
                                "Decode: {} ({})",
                                self.decoder.backend().label(),
                                if self.has_ffmpeg { "FFmpeg ready" } else { "FFmpeg missing" }
                            ))
                            .size(10.5)
                            .color(colors::telemetry_green()),
                        );
                        ui.label(
                            RichText::new(format!(
                                "Plugins: {} loaded ({} KB)",
                                self.plugins.list_manifests().len(),
                                self.plugins.active_ram_kb()
                            ))
                            .size(10.0)
                            .color(colors::on_surface_muted()),
                        );
                    });
            });
    }

    fn render_bottom_panel(&mut self, ctx: &egui::Context) {
        egui::TopBottomPanel::bottom("zone5_bottom_timeline")
            .default_height(225.0)
            .height_range(150.0..=420.0)
            .resizable(true)
            .frame(
                egui::Frame::none()
                    .fill(colors::surface_panel())
                    .inner_margin(egui::Margin::same(10.0))
                    .stroke(Stroke::new(1.0_f32, colors::border_crisp())),
            )
            .show(ctx, |ui| {
                // Header tabs: Timeline | Logs (N)
                ui.horizontal(|ui| {
                    for (tab, label) in [
                        (BottomPanelTab::Timeline, "Timeline (4s Chunks)".to_string()),
                        (BottomPanelTab::Logs, format!("Logs ({})", self.logs.len())),
                    ] {
                        let active = self.bottom_tab == tab;
                        let btn = egui::Button::new(
                            RichText::new(label).strong().size(11.0).color(if active {
                                colors::on_primary_container()
                            } else {
                                colors::on_surface_muted()
                            }),
                        )
                        .fill(if active {
                            colors::primary_container()
                        } else {
                            colors::surface_base()
                        })
                        .stroke(Stroke::new(
                            1.0_f32,
                            if active {
                                colors::primary()
                            } else {
                                colors::border_crisp()
                            },
                        ))
                        .rounding(Rounding::same(6.0));
                        if ui.add(btn).clicked() {
                            self.bottom_tab = tab;
                            self.engine.dirty.mark_dirty();
                        }
                    }

                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        ui.label(
                            RichText::new(&self.status_banner)
                                .monospace()
                                .size(11.0)
                                .color(colors::telemetry_green()),
                        );
                    });
                });
                ui.add_space(6.0);

                match self.bottom_tab {
                    BottomPanelTab::Timeline => self.render_timeline_tracks(ui),
                    BottomPanelTab::Logs => self.render_logs_view(ui, ctx),
                }
            });
    }

    fn render_timeline_tracks(&mut self, ui: &mut egui::Ui) {
        let total_ms = self.engine.timeline.duration_ms().max(120_000) as f32;
        let playhead_frac =
            (self.engine.timeline.playhead_ms as f32 / total_ms).clamp(0.0, 1.0);
        let mut pending_seek_ms: Option<u64> = None;

        // Time Ruler + Frame.io-style review comment markers above track lanes
        ui.horizontal(|ui| {
            ui.allocate_ui_with_layout(
                Vec2::new(170.0, 20.0),
                Layout::left_to_right(Align::Center),
                |ui| {
                    ui.label(
                        RichText::new("Time ruler")
                            .size(10.0)
                            .color(colors::on_surface_dim()),
                    );
                },
            );
            let avail_w = ui.available_width().max(200.0);
            let (ruler_rect, ruler_resp) =
                ui.allocate_exact_size(Vec2::new(avail_w, 20.0), egui::Sense::click_and_drag());
            let rp = ui.painter();
            let ticks = 6usize;
            for i in 0..=ticks {
                let frac = i as f32 / ticks as f32;
                let tx = ruler_rect.left() + frac * ruler_rect.width();
                let secs = ((frac * total_ms) / 1000.0) as u64;
                let mins = secs / 60;
                let rem = secs % 60;
                rp.line_segment(
                    [Pos2::new(tx, ruler_rect.bottom() - 5.0), Pos2::new(tx, ruler_rect.bottom())],
                    Stroke::new(1.0_f32, colors::border_crisp()),
                );
                let align = if i == ticks {
                    egui::Align2::RIGHT_TOP
                } else {
                    egui::Align2::LEFT_TOP
                };
                rp.text(
                    Pos2::new(tx + if i == ticks { -2.0 } else { 2.0 }, ruler_rect.top()),
                    align,
                    format!("{mins}:{rem:02}"),
                    egui::FontId::monospace(9.5),
                    colors::on_surface_dim(),
                );
            }
            // Review comment markers directly on ruler (click to jump!)
            for comment in &self.review_comments {
                let frac = (comment.timestamp_ms as f32 / total_ms).clamp(0.0, 1.0);
                let mx = ruler_rect.left() + frac * ruler_rect.width();
                let my = ruler_rect.bottom() - 6.0;
                let marker_rect = Rect::from_center_size(Pos2::new(mx, my), Vec2::splat(10.0));
                let dot_col = if comment.resolved {
                    colors::on_surface_dim()
                } else {
                    colors::warning()
                };
                rp.circle_filled(Pos2::new(mx, my), 4.0, dot_col);
                let mresp = ui.interact(
                    marker_rect,
                    ui.make_persistent_id(format!("cm_{}", comment.id)),
                    egui::Sense::click(),
                );
                if mresp.clicked() {
                    pending_seek_ms = Some(comment.timestamp_ms);
                }
                mresp.on_hover_text(format!("{}: {}", comment.author, comment.body));
            }
            if ruler_resp.clicked() || ruler_resp.dragged() {
                if let Some(pos) = ruler_resp.interact_pointer_pos() {
                    let frac = ((pos.x - ruler_rect.left()) / ruler_rect.width()).clamp(0.0, 1.0);
                    pending_seek_ms = Some((frac * total_ms) as u64);
                }
            }
        });
        ui.add_space(2.0);

        egui::ScrollArea::vertical()
            .id_salt("kestrel_timeline_scroll")
            .show(ui, |ui| {
                for track in &self.engine.timeline.tracks {
                    ui.horizontal(|ui| {
                        ui.allocate_ui_with_layout(
                            Vec2::new(170.0, 32.0),
                            Layout::left_to_right(Align::Center),
                            |ui| {
                                ui.label(
                                    RichText::new(&track.name)
                                        .size(11.0)
                                        .color(colors::on_surface()),
                                );
                            },
                        );

                        let avail_w = ui.available_width().max(200.0);
                        let (lane_rect, resp) = ui.allocate_exact_size(
                            Vec2::new(avail_w, 32.0),
                            egui::Sense::click_and_drag(),
                        );
                        let painter = ui.painter();
                        painter.rect_filled(lane_rect, Rounding::same(6.0), colors::surface_base());
                        painter.rect_stroke(
                            lane_rect,
                            Rounding::same(6.0),
                            Stroke::new(1.0_f32, colors::border_crisp()),
                        );

                        for clip in &track.clips {
                            let x0 = lane_rect.left()
                                + (clip.start_ms as f32 / total_ms) * lane_rect.width();
                            let x1 = lane_rect.left()
                                + (clip.end_ms() as f32 / total_ms) * lane_rect.width();
                            let clip_rect = Rect::from_min_max(
                                Pos2::new(x0, lane_rect.top() + 3.0),
                                Pos2::new(x1.max(x0 + 8.0), lane_rect.bottom() - 3.0),
                            );
                            let fill = match track.kind {
                                TrackKind::Video => colors::video_container(),
                                TrackKind::Audio => colors::telemetry_container(),
                                _ => colors::motion_container(),
                            };
                            let border = match track.kind {
                                TrackKind::Video => colors::video_accent(),
                                TrackKind::Audio => colors::telemetry_green(),
                                _ => colors::motion_accent(),
                            };
                            painter.rect_filled(clip_rect, Rounding::same(5.0), fill);
                            painter.rect_stroke(
                                clip_rect,
                                Rounding::same(5.0),
                                Stroke::new(1.0_f32, border),
                            );
                            painter.with_clip_rect(clip_rect).text(
                                Pos2::new(clip_rect.left() + 8.0, clip_rect.center().y),
                                egui::Align2::LEFT_CENTER,
                                &clip.name,
                                egui::FontId::proportional(11.0),
                                colors::on_surface(),
                            );
                        }

                        // Disciplined Tally Red cinema playhead
                        let px = lane_rect.left() + playhead_frac * lane_rect.width();
                        painter.line_segment(
                            [Pos2::new(px, lane_rect.top()), Pos2::new(px, lane_rect.bottom())],
                            Stroke::new(1.8_f32, colors::tally_red()),
                        );
                        painter.add(egui::Shape::convex_polygon(
                            vec![
                                Pos2::new(px - 4.5, lane_rect.top()),
                                Pos2::new(px + 4.5, lane_rect.top()),
                                Pos2::new(px, lane_rect.top() + 5.5),
                            ],
                            colors::tally_red(),
                            Stroke::NONE,
                        ));

                        if resp.clicked() || resp.dragged() {
                            if let Some(pos) = resp.interact_pointer_pos() {
                                let frac =
                                    ((pos.x - lane_rect.left()) / lane_rect.width()).clamp(0.0, 1.0);
                                pending_seek_ms = Some((frac * total_ms) as u64);
                            }
                        }
                    });
                    ui.add_space(4.0);
                }
            });

        if let Some(ms) = pending_seek_ms {
            self.engine.dispatch(StudioEvent::SeekMs(ms));
        }
    }

    fn render_logs_view(&mut self, ui: &mut egui::Ui, ctx: &egui::Context) {
        let err_count = self.logs.count_errors();
        ui.horizontal(|ui| {
            let error_label = if err_count > 0 {
                format!("Error ({err_count})")
            } else {
                "Error".to_string()
            };
            for (filter, label) in [
                (LogFilter::All, "All".to_string()),
                (LogFilter::Info, "Info".to_string()),
                (LogFilter::Warn, "Warn".to_string()),
                (LogFilter::Error, error_label),
            ] {
                let mut rt = RichText::new(label).monospace().size(10.5);
                if filter == LogFilter::Error && err_count > 0 {
                    rt = rt.color(colors::error());
                }
                if ui.selectable_label(self.logs.filter == filter, rt).clicked() {
                    self.logs.filter = filter;
                }
            }

            ui.add_space(8.0);
            ui.add(
                egui::TextEdit::singleline(&mut self.logs.search_query)
                    .hint_text("Search logs...")
                    .desired_width(220.0),
            );

            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                if ui.small_button("Clear").clicked() {
                    self.logs.clear();
                }
                if ui.small_button("Copy All").clicked() {
                    ctx.copy_text(self.logs.format_all_plain());
                    self.status_banner = "Copied studio logs to clipboard".into();
                }
            });
        });

        ui.add_space(4.0);

        let log_area_h = (ui.available_height() - 12.0).max(80.0);
        egui::Frame::none()
            .fill(colors::surface_base())
            .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
            .rounding(Rounding::same(6.0))
            .inner_margin(egui::Margin::same(6.0))
            .show(ui, |ui| {
                egui::ScrollArea::vertical()
                    .id_salt("kestrel_logs_scroll")
                    .max_height(log_area_h)
                    .stick_to_bottom(true)
                    .show(ui, |ui| {
                        let filtered = self.logs.filtered_entries();
                        if filtered.is_empty() {
                            ui.label(
                                RichText::new("No log entries match the current filter.")
                                    .monospace()
                                    .size(10.5)
                                    .color(colors::on_surface_dim()),
                            );
                        } else {
                            for entry in filtered {
                                let lvl_color = match entry.level {
                                    LogLevel::Info => colors::on_primary_container(),
                                    LogLevel::Success => colors::telemetry_green(),
                                    LogLevel::Warn => colors::warning(),
                                    LogLevel::Error => colors::error(),
                                };
                                ui.horizontal(|ui| {
                                    ui.label(
                                        RichText::new(format!(
                                            "#{:03} [{:>6.2}s]",
                                            entry.seq, entry.elapsed_secs
                                        ))
                                        .monospace()
                                        .size(10.0)
                                        .color(colors::on_surface_dim()),
                                    );
                                    ui.label(
                                        RichText::new(format!("{:<7}", entry.level.label()))
                                            .monospace()
                                            .strong()
                                            .size(10.0)
                                            .color(lvl_color),
                                    );
                                    ui.label(
                                        RichText::new(format!("[{}]", entry.category))
                                            .monospace()
                                            .size(10.0)
                                            .color(colors::on_surface_muted()),
                                    );
                                    ui.add(
                                        egui::Label::new(
                                            RichText::new(&entry.message)
                                                .monospace()
                                                .size(10.5)
                                                .color(colors::on_surface()),
                                        )
                                        .wrap()
                                        .selectable(true),
                                    );
                                });
                            }
                        }
                    });
            });
    }

    fn render_center_viewport(&mut self, ctx: &egui::Context) {
        egui::CentralPanel::default()
            .frame(
                egui::Frame::none()
                    .fill(colors::surface_base())
                    .inner_margin(egui::Margin::same(16.0)),
            )
            .show(ctx, |ui| {
                if self.engine.mode == StudioMode::WebExport {
                    egui::ScrollArea::vertical().show(ui, |ui| {
                        ui.add(
                            egui::TextEdit::multiline(&mut self.exported_code_preview)
                                .code_editor()
                                .desired_width(f32::INFINITY)
                                .desired_rows(26),
                        );
                    });
                    return;
                }

                // Leave room for the floating capsule transport bar beneath the screening well.
                let avail = egui::vec2(ui.available_width(), (ui.available_height() - 52.0).max(160.0));
                let (rect, _resp) = ui.allocate_exact_size(avail, egui::Sense::hover());
                let painter = ui.painter();

                // True neutral matte-carbon screening well floating on anodized silver desk
                painter.rect_filled(rect, Rounding::same(12.0), colors::stage_carbon());
                painter.rect_stroke(
                    rect,
                    Rounding::same(12.0),
                    Stroke::new(1.0_f32, colors::stage_line()),
                );

                // Subtle neutral grid inside screening well
                let step = if self.engine.mode == StudioMode::PixelCraft {
                    (self.pixel_size * 2).max(8) as f32
                } else {
                    28.0
                };
                let grid_stroke = Stroke::new(1.0_f32, colors::stage_grid());
                let mut x = rect.left() + step;
                while x < rect.right() {
                    painter.line_segment(
                        [Pos2::new(x, rect.top() + 8.0), Pos2::new(x, rect.bottom() - 8.0)],
                        grid_stroke,
                    );
                    x += step;
                }
                let mut y = rect.top() + step;
                while y < rect.bottom() {
                    painter.line_segment(
                        [Pos2::new(rect.left() + 8.0, y), Pos2::new(rect.right() - 8.0, y)],
                        grid_stroke,
                    );
                    y += step;
                }

                let stage_white = colors::stage_ink();
                let stage_muted = colors::stage_ink_muted();

                // Mode-specific center visualization inside screening well
                let center = rect.center();
                match self.engine.mode {
                    StudioMode::SoundStudio => {
                        let bars = 48usize;
                        let bar_w = ((rect.width() - 64.0) / bars as f32).max(2.0);
                        let phase = self.engine.timeline.playhead_ms as f32 / 140.0;
                        let gain_scale = (1.0 + self.dsp_params.master_gain_db / 18.0).clamp(0.2, 1.5);
                        for i in 0..bars {
                            let fi = i as f32;
                            let amp = ((fi * 0.42 + phase).sin().abs() * 0.65
                                + (fi * 0.17 - phase * 0.6).cos().abs() * 0.35)
                                * (rect.height() * 0.32)
                                * gain_scale;
                            let bx = rect.left() + 32.0 + fi * bar_w;
                            let color = if amp > rect.height() * 0.27 {
                                colors::tally_red()
                            } else if i % 2 == 0 {
                                stage_white
                            } else {
                                colors::stage_meter_ok()
                            };
                            painter.rect_filled(
                                egui::Rect::from_center_size(
                                    Pos2::new(bx + bar_w * 0.35, center.y),
                                    egui::vec2((bar_w - 2.0).max(1.5), (amp * 2.0).max(4.0)),
                                ),
                                Rounding::same(6.0),
                                color,
                            );
                        }
                        painter.line_segment(
                            [Pos2::new(rect.left() + 24.0, center.y), Pos2::new(rect.right() - 24.0, center.y)],
                            Stroke::new(1.0_f32, colors::stage_line()),
                        );
                    }
                    StudioMode::PixelCraft => {
                        let swatch = [
                            colors::surface_base(),
                            colors::surface_panel(),
                            colors::stage_carbon(),
                            colors::tally_red(),
                            colors::video_accent(),
                            colors::telemetry_green(),
                            colors::motion_accent(),
                            colors::warning(),
                        ];
                        let cell = (self.pixel_size * 3).max(20) as f32;
                        let total_w = swatch.len() as f32 * cell;
                        let start_x = center.x - total_w * 0.5;
                        for (i, c) in swatch.iter().enumerate() {
                            let r = egui::Rect::from_min_size(
                                Pos2::new(start_x + i as f32 * cell, center.y - cell * 0.5),
                                egui::vec2(cell - 2.0, cell - 2.0),
                            );
                            painter.rect_filled(r, Rounding::same(6.0), *c);
                            painter.rect_stroke(r, Rounding::same(6.0), Stroke::new(1.0_f32, colors::stage_line()));
                        }
                    }
                    StudioMode::Lottie2D => {
                        let left_x = rect.left() + 64.0;
                        let right_x = rect.right() - 64.0;
                        let top_y = center.y - rect.height() * 0.22;
                        let bot_y = center.y + rect.height() * 0.22;
                        let mut prev = Pos2::new(left_x, bot_y);
                        let samples = 48usize;
                        for i in 1..=samples {
                            let u = i as f32 / samples as f32;
                            let eased = if u < 0.5 {
                                4.0 * u * u * u
                            } else {
                                1.0 - (-2.0 * u + 2.0).powi(3) / 2.0
                            };
                            let pt = Pos2::new(
                                left_x + (right_x - left_x) * u,
                                bot_y + (top_y - bot_y) * eased,
                            );
                            painter.line_segment([prev, pt], Stroke::new(2.2_f32, stage_white));
                            prev = pt;
                        }
                        let solver = SpringSolver::new(self.spring_cfg);
                        let t = (self.engine.timeline.playhead_ms % 3000) as f64 / 1000.0;
                        let sp = solver
                            .step(SpringState { position: 0.0, velocity: 0.0 }, 1.0, t)
                            .state
                            .position as f32;
                        let marker_x = left_x + (right_x - left_x) * sp.clamp(0.0, 1.0);
                        let marker_y = bot_y + (top_y - bot_y) * sp.clamp(0.0, 1.05);
                        painter.circle_filled(Pos2::new(marker_x, marker_y), 6.0, colors::tally_red());
                    }
                    _ => {
                        painter.line_segment(
                            [Pos2::new(center.x - 10.0, center.y), Pos2::new(center.x + 10.0, center.y)],
                            Stroke::new(1.0_f32, colors::stage_line()),
                        );
                        painter.line_segment(
                            [Pos2::new(center.x, center.y - 10.0), Pos2::new(center.x, center.y + 10.0)],
                            Stroke::new(1.0_f32, colors::stage_line()),
                        );
                        let vp = Viewport {
                            width: rect.width().max(1.0) as u32,
                            height: rect.height().max(1.0) as u32,
                        };
                        let projected = self.scene.project_node(&vp, &self.scene.root);
                        let pts: Vec<Pos2> = projected
                            .iter()
                            .map(|(_, px, py, _)| Pos2::new(rect.left() + *px, rect.top() + *py))
                            .collect();
                        let edges = [
                            (0, 1), (1, 2), (2, 3), (3, 0),
                            (4, 5), (5, 6), (6, 7), (7, 4),
                            (0, 4), (1, 5), (2, 6), (3, 7),
                        ];
                        if pts.len() == 8 {
                            for (a, b) in edges {
                                painter.line_segment(
                                    [pts[a], pts[b]],
                                    Stroke::new(1.6_f32, stage_white),
                                );
                            }
                            for pt in &pts {
                                painter.circle_filled(*pt, 2.5, colors::tally_red());
                            }
                        }
                    }
                }

                // Aspect-Ratio Frame Guide (live Auto-Reframe + Brand Kit safe zone)
                let target_w = self.engine.timeline.width.max(1) as f32;
                let target_h = self.engine.timeline.height.max(1) as f32;
                let target_aspect = target_w / target_h;
                let max_fw = (rect.width() - 56.0).max(40.0);
                let max_fh = (rect.height() - 64.0).max(40.0);
                let (fw, fh) = if max_fw / max_fh > target_aspect {
                    (max_fh * target_aspect, max_fh)
                } else {
                    (max_fw, max_fw / target_aspect)
                };
                let frame_rect = Rect::from_center_size(rect.center(), egui::vec2(fw, fh));
                painter.rect_stroke(
                    frame_rect,
                    Rounding::same(6.0),
                    Stroke::new(1.1_f32, colors::stage_frame()),
                );
                let m = (self.brand_kit.safe_margin_pct as f32 / 100.0).clamp(0.02, 0.20);
                let safe_rect = frame_rect.shrink2(egui::vec2(fw * m, fh * m));
                painter.rect_stroke(
                    safe_rect,
                    Rounding::same(6.0),
                    Stroke::new(1.0_f32, colors::stage_safe()),
                );
                if self.brand_kit.watermark_enabled && !self.brand_kit.name.trim().is_empty() {
                    painter.text(
                        Pos2::new(safe_rect.right() - 6.0, safe_rect.top() + 4.0),
                        egui::Align2::RIGHT_TOP,
                        &self.brand_kit.name,
                        egui::FontId::proportional(10.0),
                        stage_muted,
                    );
                }

                // Quiet corner stage label
                let mode_label = match self.engine.mode {
                    StudioMode::Lottie2D => "Motion preview",
                    StudioMode::PixelCraft => "Pixel grid",
                    StudioMode::Scene3D => "3D scene",
                    StudioMode::SoundStudio => "Audio waveform",
                    StudioMode::WebExport => "Export code",
                };
                painter.text(
                    Pos2::new(rect.left() + 14.0, rect.top() + 12.0),
                    egui::Align2::LEFT_TOP,
                    format!("{mode_label}  {}x{}", self.engine.timeline.width, self.engine.timeline.height),
                    egui::FontId::proportional(11.0),
                    stage_muted,
                );

                // Floating capsule transport bar beneath screening well
                ui.add_space(10.0);
                ui.horizontal(|ui| {
                    let frame = self.decoder.decode_frame_zero_copy(
                        self.engine.timeline.playhead_ms / 16,
                        60,
                        self.engine.timeline.width,
                        self.engine.timeline.height,
                        self.use_proxy,
                    );
                    egui::Frame::none()
                        .fill(colors::surface_panel())
                        .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                        .rounding(Rounding::same(20.0))
                        .inner_margin(egui::Margin::symmetric(10.0, 4.0))
                        .show(ui, |ui| {
                            ui.horizontal(|ui| {
                                if ui.small_button("◀").clicked() {
                                    self.engine.dispatch(StudioEvent::StepFrames(-1));
                                }
                                let play_btn = egui::Button::new(
                                    RichText::new(if self.engine.playing { "Pause" } else { "Play" })
                                        .strong()
                                        .size(11.5)
                                        .color(colors::on_primary()),
                                )
                                .fill(colors::primary())
                                .stroke(Stroke::NONE)
                                .rounding(Rounding::same(14.0));
                                if ui.add(play_btn).clicked() {
                                    self.engine.dispatch(StudioEvent::TogglePlay);
                                }
                                if ui.small_button("▶").clicked() {
                                    self.engine.dispatch(StudioEvent::StepFrames(1));
                                }
                                ui.add_space(6.0);
                                let tc = self
                                    .engine
                                    .timeline
                                    .format_timecode(self.engine.timeline.playhead_ms);
                                ui.label(
                                    RichText::new(tc)
                                        .monospace()
                                        .strong()
                                        .size(12.0)
                                        .color(colors::on_surface()),
                                );
                            });
                        });

                    ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                        let proxy_txt = if self.use_proxy { "480p proxy" } else { "1080p full" };
                        if ui.small_button(proxy_txt).clicked() {
                            self.use_proxy = !self.use_proxy;
                            self.logs.info("decode", format!("Switched decode mode to {proxy_txt}"));
                            self.engine.dirty.mark_dirty();
                        }
                        ui.label(
                            RichText::new(format!(
                                "{}x{}  {} FPS  {:.0} MB",
                                frame.width,
                                frame.height,
                                self.engine.timeline.fps,
                                self.engine.telemetry.peak_ram_mb
                            ))
                            .size(11.0)
                            .color(colors::on_surface_muted()),
                        );
                    });
                });
            });
    }
}

impl eframe::App for KestrelStudioApp {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        if !self.theme_initialized {
            apply_kadr_theme(ctx, self.studio_theme);
            self.theme_initialized = true;
        }

        self.drain_background_results();

        // `Ctrl+K` toggles Command Palette; `Ctrl+S` saves project atomically.
        if ctx.input(|i| i.modifiers.ctrl && i.key_pressed(egui::Key::K)) {
            self.palette_open = !self.palette_open;
        }
        if ctx.input(|i| i.modifiers.ctrl && i.key_pressed(egui::Key::S)) {
            self.save_project_local();
        }
        if ctx.input(|i| i.modifiers.ctrl && i.key_pressed(egui::Key::Comma)) {
            self.settings_open = !self.settings_open;
        }

        // Global playback & Undo/Redo shortcuts when no text input is focused.
        if !ctx.wants_keyboard_input() && !self.palette_open {
            let (toggle_play, step_back, step_fwd, undo_hit, redo_hit) = ctx.input(|i| {
                (
                    i.key_pressed(egui::Key::Space),
                    i.key_pressed(egui::Key::ArrowLeft),
                    i.key_pressed(egui::Key::ArrowRight),
                    i.modifiers.ctrl && !i.modifiers.shift && i.key_pressed(egui::Key::Z),
                    i.modifiers.ctrl && i.modifiers.shift && i.key_pressed(egui::Key::Z),
                )
            });
            if undo_hit {
                self.perform_undo();
            }
            if redo_hit {
                self.perform_redo();
            }
            if toggle_play {
                self.engine.dispatch(StudioEvent::TogglePlay);
            }
            if step_back {
                self.engine.dispatch(StudioEvent::StepFrames(-1));
            }
            if step_fwd {
                self.engine.dispatch(StudioEvent::StepFrames(1));
            }
        }

        let _redraw = self.engine.should_redraw();
        if self.engine.playing {
            let dt_s = ctx.input(|i| i.stable_dt).clamp(0.0, 0.1);
            let delta_ms = (dt_s * 1000.0) as u64;
            if delta_ms > 0 {
                self.engine.timeline.playhead_ms =
                    self.engine.timeline.playhead_ms.saturating_add(delta_ms);
            }
            ctx.request_repaint();
        }

        self.render_top_bar(ctx);
        self.render_left_agent_hub(ctx);
        self.render_right_inspector(ctx);
        self.render_bottom_panel(ctx);
        self.render_center_viewport(ctx);

        if let Some(action) =
            show_command_palette(ctx, &mut self.palette_open, &mut self.palette_query)
        {
            self.apply_palette_action(action, ctx);
        }

        match show_settings_window(ctx, &mut self.settings_open, &mut self.settings) {
            SettingsAction::Saved => {
                self.studio_theme = self.settings.theme();
                self.use_proxy = self.settings.default_proxy;
                self.brand_kit.safe_margin_pct = self.settings.default_safe_margin_pct;
                match self.settings.save_to_disk() {
                    Ok(()) => {
                        let msg = "Saved settings to .kadr_projects/settings.json";
                        self.status_banner = msg.into();
                        self.logs.success("settings", msg);
                    }
                    Err(e) => {
                        let msg = format!("Settings save failed: {e}");
                        self.status_banner = msg.clone();
                        self.logs.error("settings", msg);
                    }
                }
                self.engine.dirty.mark_dirty();
            }
            SettingsAction::Reset => {
                self.studio_theme = self.settings.theme();
                self.logs.info("settings", "Reset settings to defaults");
                self.engine.dirty.mark_dirty();
            }
            SettingsAction::ThemeChanged(next) => {
                self.studio_theme = next;
                self.engine.dirty.mark_dirty();
            }
            SettingsAction::None => {}
        }
    }
}
