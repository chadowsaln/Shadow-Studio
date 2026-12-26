//! Read-only specialist role browser reading `ai_bridge_py/team_catalog/roles_catalog.json`.

use std::fs;
use std::path::Path;

use eframe::egui::{self, RichText, Rounding, Stroke};

use crate::theme::colors;

#[derive(Debug, Clone)]
pub struct SpecialistRoleEntry {
    pub role_name: String,
    pub department: String,
    pub runtime_lane: String,
    pub description: String,
}

/// Load the 56 specialist role profiles lazily from disk (returns empty vec if absent).
pub fn load_team_roles() -> Vec<SpecialistRoleEntry> {
    let candidates = [
        "ai_bridge_py/team_catalog/roles_catalog.json",
        "../../ai_bridge_py/team_catalog/roles_catalog.json",
    ];
    for rel in candidates {
        let p = Path::new(rel);
        if p.exists() {
            if let Ok(raw) = fs::read_to_string(p) {
                if let Ok(root) = serde_json::from_str::<serde_json::Value>(&raw) {
                    if let Some(items) = root.get("roles").and_then(|v| v.as_array()) {
                        return items
                            .iter()
                            .filter_map(|item| {
                                Some(SpecialistRoleEntry {
                                    role_name: item.get("role_name")?.as_str()?.to_string(),
                                    department: item.get("department")?.as_str()?.to_string(),
                                    runtime_lane: item.get("runtime_lane")?.as_str()?.to_string(),
                                    description: item
                                        .get("description")
                                        .and_then(|v| v.as_str())
                                        .unwrap_or("")
                                        .to_string(),
                                })
                            })
                            .collect();
                    }
                }
            }
        }
    }
    Vec::new()
}

/// Render a compact searchable 56-role specialist directory inside the SaaS panel.
pub fn render_team_directory_card(
    ui: &mut egui::Ui,
    roles: &[SpecialistRoleEntry],
    search_query: &mut String,
) {
    egui::Frame::none()
        .fill(colors::surface_base())
        .stroke(Stroke::new(1.0_f32, colors::border_crisp()))
        .rounding(Rounding::same(6.0))
        .inner_margin(egui::Margin::same(10.0))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            egui::CollapsingHeader::new(
                RichText::new(format!("Specialist team ({} roles)", roles.len()))
                    .strong()
                    .size(11.0),
            )
            .id_salt("kadr_team_dir_hdr")
            .default_open(false)
            .show(ui, |ui| {
                if roles.is_empty() {
                    ui.label(
                        RichText::new("roles_catalog.json not found in workspace.")
                            .size(10.0)
                            .color(colors::on_surface_dim()),
                    );
                    return;
                }
                ui.add(
                    egui::TextEdit::singleline(search_query)
                        .hint_text("Search role or department...")
                        .desired_width(f32::INFINITY),
                );
                ui.add_space(4.0);
                let q = search_query.trim().to_ascii_lowercase();
                let mut shown = 0usize;
                for r in roles {
                    if !q.is_empty()
                        && !r.role_name.to_ascii_lowercase().contains(&q)
                        && !r.department.to_ascii_lowercase().contains(&q)
                        && !r.runtime_lane.to_ascii_lowercase().contains(&q)
                    {
                        continue;
                    }
                    shown += 1;
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new(&r.role_name)
                                .size(10.5)
                                .color(colors::on_surface()),
                        )
                        .on_hover_text(&r.description);
                        ui.label(
                            RichText::new(format!("[{}]", r.runtime_lane))
                                .monospace()
                                .size(9.5)
                                .color(colors::on_surface_dim()),
                        );
                    });
                    if shown >= 20 && q.is_empty() {
                        ui.label(
                            RichText::new(format!(
                                "Showing 20 of {} — type to filter",
                                roles.len()
                            ))
                            .size(9.5)
                            .color(colors::on_surface_dim()),
                        );
                        break;
                    }
                }
                if shown == 0 {
                    ui.label(
                        RichText::new("No matching roles.")
                            .size(10.0)
                            .color(colors::on_surface_dim()),
                    );
                }
            });
        });
}
