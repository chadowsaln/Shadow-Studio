//! `Ctrl+K` Command Palette action catalog (keyboard-first Linear / DaVinci flow).

use eframe::egui::{self, Align, Layout, RichText, Rounding, Stroke};
use kestrel_core::{AspectPreset, StudioMode};

use crate::theme::colors;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PaletteAction {
    SwitchMode(StudioMode),
    Reframe(AspectPreset),
    ToggleTheme,
    ToggleProxy,
    ScanFillers,
    OpenLogs,
    OpenProviders,
    OpenSaas,
    Undo,
    Redo,
    SaveProject,
    LoadProject,
    OpenSettings,
    ExportSrt,
    ExportVtt,
}

pub struct PaletteItem {
    pub title: &'static str,
    pub category: &'static str,
    pub action: PaletteAction,
}

pub fn all_items() -> &'static [PaletteItem] {
    &[
        PaletteItem { title: "Switch to Motion (2D / Lottie)", category: "View", action: PaletteAction::SwitchMode(StudioMode::Lottie2D) },
        PaletteItem { title: "Switch to Pixel Craft", category: "View", action: PaletteAction::SwitchMode(StudioMode::PixelCraft) },
        PaletteItem { title: "Switch to 3D Scene", category: "View", action: PaletteAction::SwitchMode(StudioMode::Scene3D) },
        PaletteItem { title: "Switch to Audio (Sound Studio)", category: "View", action: PaletteAction::SwitchMode(StudioMode::SoundStudio) },
        PaletteItem { title: "Switch to Export Code", category: "View", action: PaletteAction::SwitchMode(StudioMode::WebExport) },
        PaletteItem { title: "Auto-reframe 16:9 YouTube", category: "SaaS", action: PaletteAction::Reframe(AspectPreset::Landscape16x9) },
        PaletteItem { title: "Auto-reframe 9:16 Reels / TikTok", category: "SaaS", action: PaletteAction::Reframe(AspectPreset::Vertical9x16) },
        PaletteItem { title: "Auto-reframe 1:1 Square", category: "SaaS", action: PaletteAction::Reframe(AspectPreset::Square1x1) },
        PaletteItem { title: "Auto-reframe 4:5 Feed", category: "SaaS", action: PaletteAction::Reframe(AspectPreset::Portrait4x5) },
        PaletteItem { title: "Toggle Light / Dark theme (Silver / Carbon)", category: "Theme", action: PaletteAction::ToggleTheme },
        PaletteItem { title: "Toggle 480p proxy / 1080p full", category: "Decode", action: PaletteAction::ToggleProxy },
        PaletteItem { title: "Scan transcript fillers & silences (EN + AR)", category: "SaaS", action: PaletteAction::ScanFillers },
        PaletteItem { title: "Open Providers & Models", category: "AI", action: PaletteAction::OpenProviders },
        PaletteItem { title: "Open SaaS tools", category: "SaaS", action: PaletteAction::OpenSaas },
        PaletteItem { title: "Open Studio Logs", category: "Debug", action: PaletteAction::OpenLogs },
        PaletteItem { title: "Undo last edit", category: "History", action: PaletteAction::Undo },
        PaletteItem { title: "Redo edit", category: "History", action: PaletteAction::Redo },
        PaletteItem { title: "Save project (.kadr.json)", category: "File", action: PaletteAction::SaveProject },
        PaletteItem { title: "Load project (.kadr.json)", category: "File", action: PaletteAction::LoadProject },
        PaletteItem { title: "Open Settings (Ctrl+,)", category: "Settings", action: PaletteAction::OpenSettings },
        PaletteItem { title: "Export subtitles (.srt AR/EN)", category: "Export", action: PaletteAction::ExportSrt },
        PaletteItem { title: "Export subtitles (.vtt AR/EN)", category: "Export", action: PaletteAction::ExportVtt },
    ]
}

/// Filter command items case-insensitively by query matching title or category.
pub fn filter_items<'a>(query: &str) -> Vec<&'a PaletteItem> {
    let q = query.trim().to_ascii_lowercase();
    all_items()
        .iter()
        .filter(|it| {
            q.is_empty()
                || it.title.to_ascii_lowercase().contains(&q)
                || it.category.to_ascii_lowercase().contains(&q)
        })
        .collect()
}

/// Render the centered `Ctrl+K` Command Palette overlay. Returns the chosen action if any.
pub fn show_command_palette(
    ctx: &egui::Context,
    open: &mut bool,
    query: &mut String,
) -> Option<PaletteAction> {
    if !*open {
        return None;
    }

    let mut chosen: Option<PaletteAction> = None;
    let close_hit = ctx.input(|i| i.key_pressed(egui::Key::Escape));
    let enter_hit = ctx.input(|i| i.key_pressed(egui::Key::Enter));

    egui::Window::new("Command Palette")
        .title_bar(false)
        .collapsible(false)
        .resizable(false)
        .anchor(egui::Align2::CENTER_TOP, egui::vec2(0.0, 96.0))
        .fixed_size(egui::vec2(480.0, 320.0))
        .frame(
            egui::Frame::none()
                .fill(colors::surface_panel())
                .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
                .rounding(Rounding::same(10.0))
                .inner_margin(egui::Margin::same(12.0)),
        )
        .show(ctx, |ui| {
            ui.horizontal(|ui| {
                let resp = ui.add(
                    egui::TextEdit::singleline(query)
                        .hint_text("Type a command (mode, 9:16, theme, undo, scan)...")
                        .desired_width((ui.available_width() - 56.0).max(200.0)),
                );
                resp.request_focus();
                if ui.small_button("Esc").clicked() {
                    *open = false;
                }
            });
            ui.add_space(6.0);
            ui.separator();

            let matches = filter_items(query);
            if enter_hit {
                if let Some(first) = matches.first() {
                    chosen = Some(first.action);
                    *open = false;
                }
            }

            egui::ScrollArea::vertical()
                .id_salt("kadr_palette_scroll")
                .max_height(248.0)
                .show(ui, |ui| {
                    if matches.is_empty() {
                        ui.label(
                            RichText::new("No matching commands.")
                                .size(11.5)
                                .color(colors::on_surface_dim()),
                        );
                    }
                    for (idx, item) in matches.iter().enumerate() {
                        let highlight = idx == 0;
                        let btn = egui::Button::new(
                            RichText::new(item.title).size(12.0).color(colors::on_surface()),
                        )
                        .fill(if highlight {
                            colors::primary_container()
                        } else {
                            egui::Color32::TRANSPARENT
                        })
                        .stroke(Stroke::NONE)
                        .rounding(Rounding::same(6.0))
                        .min_size(egui::vec2(ui.available_width(), 28.0));
                        ui.horizontal(|ui| {
                            if ui.add(btn).clicked() {
                                chosen = Some(item.action);
                                *open = false;
                            }
                            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                                ui.label(
                                    RichText::new(item.category)
                                        .size(10.0)
                                        .color(colors::on_surface_dim()),
                                );
                            });
                        });
                    }
                });
        });

    if close_hit {
        *open = false;
    }
    if chosen.is_some() {
        query.clear();
    }
    chosen
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn filter_items_matches_title_and_category() {
        assert!(!filter_items("9:16").is_empty());
        assert!(!filter_items("history").is_empty());
        assert!(filter_items("zzzz_nonexistent_cmd").is_empty());
        assert_eq!(filter_items("").len(), all_items().len());
    }
}
