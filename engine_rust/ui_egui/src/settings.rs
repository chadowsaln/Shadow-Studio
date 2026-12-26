//! Persistent KADR application settings (`.kadr_projects/settings.json`).
//!
//! Strictly excludes API keys and credentials — stores only safe UI/engine preferences.

use std::fs;
use std::path::Path;

use eframe::egui::{self, RichText, Rounding, Stroke};
use kestrel_ai_gateway::GeminiThinkingLevel;
use kestrel_core::{AspectPreset, LocalFileProjectStore};

use crate::theme::{apply_kadr_theme, colors, StudioTheme};

pub const SETTINGS_PATH: &str = ".kadr_projects/settings.json";

#[derive(Debug, Clone, PartialEq)]
pub struct StudioSettings {
    pub theme_dark: bool,
    pub default_proxy: bool,
    pub default_aspect: AspectPreset,
    pub ai_timeout_secs: u64,
    pub ai_max_retries: u32,
    pub gemini_thinking_level: GeminiThinkingLevel,
    pub chat_history_limit: usize,
    pub default_safe_margin_pct: u8,
    pub autosave_enabled: bool,
    pub project_dir: String,
}

impl Default for StudioSettings {
    fn default() -> Self {
        Self {
            theme_dark: false,
            default_proxy: true,
            default_aspect: AspectPreset::Landscape16x9,
            ai_timeout_secs: 60,
            ai_max_retries: 1,
            gemini_thinking_level: GeminiThinkingLevel::Low,
            chat_history_limit: 6,
            default_safe_margin_pct: 8,
            autosave_enabled: false,
            project_dir: ".kadr_projects".into(),
        }
    }
}

impl StudioSettings {
    pub fn theme(&self) -> StudioTheme {
        if self.theme_dark {
            StudioTheme::CarbonDark
        } else {
            StudioTheme::SilverLight
        }
    }

    pub fn to_json_pretty(&self) -> Result<String, String> {
        let aspect = match self.default_aspect {
            AspectPreset::Landscape16x9 => "16:9",
            AspectPreset::Vertical9x16 => "9:16",
            AspectPreset::Square1x1 => "1:1",
            AspectPreset::Portrait4x5 => "4:5",
        };
        let obj = serde_json::json!({
            "schema_version": 1,
            "theme_dark": self.theme_dark,
            "default_proxy": self.default_proxy,
            "default_aspect": aspect,
            "ai_timeout_secs": self.ai_timeout_secs.clamp(15, 300),
            "ai_max_retries": self.ai_max_retries.min(3),
            "gemini_thinking_level": self.gemini_thinking_level.as_key(),
            "chat_history_limit": self.chat_history_limit.clamp(2, 12),
            "default_safe_margin_pct": self.default_safe_margin_pct.clamp(2, 16),
            "autosave_enabled": self.autosave_enabled,
            "project_dir": self.project_dir,
        });
        serde_json::to_string_pretty(&obj).map_err(|e| e.to_string())
    }

    pub fn from_json(raw: &str) -> Result<Self, String> {
        let v: serde_json::Value = serde_json::from_str(raw).map_err(|e| e.to_string())?;
        let mut s = Self::default();
        if let Some(b) = v.get("theme_dark").and_then(|x| x.as_bool()) {
            s.theme_dark = b;
        }
        if let Some(b) = v.get("default_proxy").and_then(|x| x.as_bool()) {
            s.default_proxy = b;
        }
        if let Some(a) = v.get("default_aspect").and_then(|x| x.as_str()) {
            s.default_aspect = match a {
                "9:16" => AspectPreset::Vertical9x16,
                "1:1" => AspectPreset::Square1x1,
                "4:5" => AspectPreset::Portrait4x5,
                _ => AspectPreset::Landscape16x9,
            };
        }
        if let Some(n) = v.get("ai_timeout_secs").and_then(|x| x.as_u64()) {
            s.ai_timeout_secs = n.clamp(15, 300);
        }
        if let Some(n) = v.get("ai_max_retries").and_then(|x| x.as_u64()) {
            s.ai_max_retries = (n as u32).min(3);
        }
        if let Some(level) = v.get("gemini_thinking_level").and_then(|x| x.as_str()) {
            s.gemini_thinking_level = GeminiThinkingLevel::from_key(level);
        }
        if let Some(n) = v.get("chat_history_limit").and_then(|x| x.as_u64()) {
            s.chat_history_limit = (n as usize).clamp(2, 12);
        }
        if let Some(n) = v.get("default_safe_margin_pct").and_then(|x| x.as_u64()) {
            s.default_safe_margin_pct = (n as u8).clamp(2, 16);
        }
        if let Some(b) = v.get("autosave_enabled").and_then(|x| x.as_bool()) {
            s.autosave_enabled = b;
        }
        if let Some(dir) = v.get("project_dir").and_then(|x| x.as_str()) {
            if !dir.trim().is_empty() {
                s.project_dir = dir.trim().to_string();
            }
        }
        Ok(s)
    }

    pub fn load_from_disk() -> Self {
        let path = Path::new(SETTINGS_PATH);
        if path.exists() {
            if let Ok(raw) = fs::read_to_string(path) {
                if let Ok(parsed) = Self::from_json(&raw) {
                    return parsed;
                }
            }
        }
        Self::default()
    }

    pub fn save_to_disk(&self) -> Result<(), String> {
        let json = self.to_json_pretty()?;
        LocalFileProjectStore::atomic_write(Path::new(SETTINGS_PATH), &json)
            .map_err(|e| e.to_string())
    }
}

pub enum SettingsAction {
    None,
    Saved,
    Reset,
    ThemeChanged(StudioTheme),
}

/// Render the centered Settings modal window (`Ctrl+,` or top-bar `Settings`).
pub fn show_settings_window(
    ctx: &egui::Context,
    open: &mut bool,
    settings: &mut StudioSettings,
) -> SettingsAction {
    if !*open {
        return SettingsAction::None;
    }

    let mut action = SettingsAction::None;
    let close_hit = ctx.input(|i| i.key_pressed(egui::Key::Escape));

    egui::Window::new("Settings")
        .collapsible(false)
        .resizable(false)
        .anchor(egui::Align2::CENTER_CENTER, egui::vec2(0.0, 0.0))
        .fixed_size(egui::vec2(420.0, 425.0))
        .frame(
            egui::Frame::none()
                .fill(colors::surface_panel())
                .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                .rounding(Rounding::same(10.0))
                .inner_margin(egui::Margin::same(14.0)),
        )
        .show(ctx, |ui| {
            ui.label(
                RichText::new("Appearance & workspace")
                    .strong()
                    .size(12.0)
                    .color(colors::on_surface()),
            );
            ui.add_space(4.0);
            if ui
                .checkbox(&mut settings.theme_dark, "Dark theme (Carbon Room)")
                .changed()
            {
                let next = settings.theme();
                apply_kadr_theme(ctx, next);
                action = SettingsAction::ThemeChanged(next);
            }
            ui.checkbox(
                &mut settings.default_proxy,
                "Enable 480p proxy mode by default",
            );
            ui.horizontal(|ui| {
                ui.label("Default aspect:");
                egui::ComboBox::from_id_salt("settings_default_aspect")
                    .selected_text(settings.default_aspect.display_name())
                    .width(180.0)
                    .show_ui(ui, |ui| {
                        for &p in AspectPreset::all() {
                            ui.selectable_value(&mut settings.default_aspect, p, p.display_name());
                        }
                    });
            });
            ui.add(
                egui::Slider::new(&mut settings.default_safe_margin_pct, 2..=16)
                    .text("Default safe margin %"),
            );

            ui.separator();
            ui.label(
                RichText::new("AI gateway & safety")
                    .strong()
                    .size(12.0)
                    .color(colors::on_surface()),
            );
            ui.add_space(4.0);
            ui.add(
                egui::Slider::new(&mut settings.ai_timeout_secs, 15..=300)
                    .text("Request timeout (s)"),
            );
            ui.add(egui::Slider::new(&mut settings.ai_max_retries, 0..=3).text("Max retries"));
            ui.horizontal(|ui| {
                ui.label("Gemini thinking:");
                egui::ComboBox::from_id_salt("settings_gemini_thinking_level")
                    .selected_text(settings.gemini_thinking_level.display_name())
                    .width(200.0)
                    .show_ui(ui, |ui| {
                        for &level in GeminiThinkingLevel::all() {
                            ui.selectable_value(
                                &mut settings.gemini_thinking_level,
                                level,
                                level.display_name(),
                            );
                        }
                    });
            });
            ui.add(
                egui::Slider::new(&mut settings.chat_history_limit, 2..=12)
                    .text("Chat history turns"),
            );

            ui.separator();
            ui.label(
                RichText::new("Project storage (zero API keys stored)")
                    .strong()
                    .size(12.0)
                    .color(colors::on_surface()),
            );
            ui.add_space(4.0);
            ui.checkbox(&mut settings.autosave_enabled, "Auto-save project on edit");
            ui.horizontal(|ui| {
                ui.label("Folder:");
                ui.add(
                    egui::TextEdit::singleline(&mut settings.project_dir)
                        .desired_width(f32::INFINITY),
                );
            });

            ui.add_space(12.0);
            ui.horizontal(|ui| {
                let save_btn = egui::Button::new(
                    RichText::new("Save settings")
                        .strong()
                        .color(colors::on_primary()),
                )
                .fill(colors::primary())
                .stroke(Stroke::NONE)
                .rounding(Rounding::same(6.0));
                if ui.add(save_btn).clicked() {
                    action = SettingsAction::Saved;
                    *open = false;
                }
                if ui.button("Reset defaults").clicked() {
                    *settings = StudioSettings::default();
                    apply_kadr_theme(ctx, settings.theme());
                    action = SettingsAction::Reset;
                }
                if ui.button("Close").clicked() {
                    *open = false;
                }
            });
        });

    if close_hit {
        *open = false;
    }
    action
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn settings_json_round_trip_and_clamping_work() {
        let s = StudioSettings {
            theme_dark: true,
            default_proxy: false,
            default_aspect: AspectPreset::Vertical9x16,
            ai_timeout_secs: 90,
            ai_max_retries: 2,
            gemini_thinking_level: GeminiThinkingLevel::Medium,
            chat_history_limit: 8,
            default_safe_margin_pct: 10,
            autosave_enabled: true,
            project_dir: "custom_proj".into(),
        };
        let raw = s.to_json_pretty().expect("serialize");
        let parsed = StudioSettings::from_json(&raw).expect("parse");
        assert_eq!(parsed, s);
        assert!(!raw.contains("api_key"));

        // Out-of-bounds values clamp safely.
        let clamped = StudioSettings::from_json(r#"{"ai_timeout_secs":9999,"ai_max_retries":50}"#)
            .expect("clamped");
        assert_eq!(clamped.ai_timeout_secs, 300);
        assert_eq!(clamped.ai_max_retries, 3);
        assert_eq!(clamped.gemini_thinking_level, GeminiThinkingLevel::Low);
    }
}
