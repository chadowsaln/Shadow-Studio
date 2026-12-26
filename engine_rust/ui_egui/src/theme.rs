use std::sync::atomic::{AtomicBool, Ordering};

use eframe::egui::{self, Color32, Rounding, Stroke, Visuals};

/// Dual KADR v2 themes: daylight "Silver Room" and matte-carbon "Carbon Room".
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StudioTheme {
    SilverLight,
    CarbonDark,
}

impl StudioTheme {
    pub fn toggled(self) -> Self {
        match self {
            StudioTheme::SilverLight => StudioTheme::CarbonDark,
            StudioTheme::CarbonDark => StudioTheme::SilverLight,
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            StudioTheme::SilverLight => "Light",
            StudioTheme::CarbonDark => "Dark",
        }
    }
}

static IS_DARK: AtomicBool = AtomicBool::new(false);

pub fn is_dark() -> bool {
    IS_DARK.load(Ordering::Relaxed)
}

pub fn set_theme(theme: StudioTheme) {
    IS_DARK.store(theme == StudioTheme::CarbonDark, Ordering::Relaxed);
}

/// Dynamic theme-aware KADR v2 tokens ("Silver Room" light + "Carbon Room" dark).
#[allow(dead_code)]
pub mod colors {
    use super::{is_dark, Color32};

    macro_rules! token {
        ($name:ident, $light:expr, $dark:expr) => {
            #[inline]
            pub fn $name() -> Color32 {
                if is_dark() {
                    $dark
                } else {
                    $light
                }
            }
        };
    }

    token!(surface_base, Color32::from_rgb(0xEC, 0xEE, 0xF0), Color32::from_rgb(0x11, 0x12, 0x14));
    token!(surface_panel, Color32::from_rgb(0xFF, 0xFF, 0xFF), Color32::from_rgb(0x18, 0x19, 0x1C));
    token!(surface_elevated, Color32::from_rgb(0xF5, 0xF6, 0xF8), Color32::from_rgb(0x20, 0x22, 0x26));
    token!(surface_hover, Color32::from_rgb(0xE3, 0xE6, 0xEA), Color32::from_rgb(0x29, 0x2C, 0x31));
    token!(border_crisp, Color32::from_rgb(0xD2, 0xD6, 0xDC), Color32::from_rgb(0x2E, 0x31, 0x36));

    token!(stage_carbon, Color32::from_rgb(0x14, 0x15, 0x17), Color32::from_rgb(0x09, 0x09, 0x0B));
    token!(stage_line, Color32::from_rgb(0x2B, 0x2E, 0x33), Color32::from_rgb(0x23, 0x25, 0x29));
    token!(stage_ink, Color32::from_rgb(0xF1, 0xF5, 0xF9), Color32::from_rgb(0xF4, 0xF4, 0xF5));
    token!(stage_ink_muted, Color32::from_rgba_unmultiplied(241, 245, 249, 128), Color32::from_rgba_unmultiplied(244, 244, 245, 128));
    token!(stage_grid, Color32::from_rgba_unmultiplied(255, 255, 255, 11), Color32::from_rgba_unmultiplied(255, 255, 255, 9));
    token!(stage_frame, Color32::from_rgba_unmultiplied(255, 255, 255, 110), Color32::from_rgba_unmultiplied(255, 255, 255, 100));
    token!(stage_safe, Color32::from_rgba_unmultiplied(255, 255, 255, 38), Color32::from_rgba_unmultiplied(255, 255, 255, 34));
    token!(stage_meter_ok, Color32::from_rgb(0x34, 0xD3, 0x99), Color32::from_rgb(0x10, 0xB9, 0x81));

    token!(primary, Color32::from_rgb(0x14, 0x15, 0x17), Color32::from_rgb(0xF4, 0xF4, 0xF5));
    token!(on_primary, Color32::from_rgb(0xFF, 0xFF, 0xFF), Color32::from_rgb(0x11, 0x12, 0x14));
    token!(primary_container, Color32::from_rgb(0xE6, 0xE9, 0xEE), Color32::from_rgb(0x25, 0x27, 0x2C));
    token!(on_primary_container, Color32::from_rgb(0x14, 0x15, 0x17), Color32::from_rgb(0xF4, 0xF4, 0xF5));

    // One disciplined cinema focal accent in both modes: Tally Red
    token!(tally_red, Color32::from_rgb(0xE1, 0x1D, 0x48), Color32::from_rgb(0xE1, 0x1D, 0x48));

    token!(telemetry_green, Color32::from_rgb(0x05, 0x96, 0x69), Color32::from_rgb(0x10, 0xB9, 0x81));
    token!(telemetry_container, Color32::from_rgb(0xEC, 0xFD, 0xF5), Color32::from_rgb(0x09, 0x2B, 0x20));
    token!(on_telemetry_container, Color32::from_rgb(0x06, 0x5F, 0x46), Color32::from_rgb(0xA7, 0xF3, 0xD0));

    token!(video_accent, Color32::from_rgb(0x25, 0x63, 0xEB), Color32::from_rgb(0x3B, 0x82, 0xF6));
    token!(video_container, Color32::from_rgb(0xEF, 0xF6, 0xFF), Color32::from_rgb(0x11, 0x22, 0x40));

    token!(motion_accent, Color32::from_rgb(0x7C, 0x3A, 0xED), Color32::from_rgb(0x8B, 0x5C, 0xF6));
    token!(motion_container, Color32::from_rgb(0xF5, 0xF3, 0xFF), Color32::from_rgb(0x24, 0x14, 0x42));

    token!(on_surface, Color32::from_rgb(0x14, 0x15, 0x17), Color32::from_rgb(0xF4, 0xF4, 0xF5));
    token!(on_surface_muted, Color32::from_rgb(0x52, 0x58, 0x66), Color32::from_rgb(0xA1, 0xA1, 0xAA));
    token!(on_surface_dim, Color32::from_rgb(0x76, 0x7D, 0x8A), Color32::from_rgb(0x71, 0x71, 0x7A));

    token!(warning, Color32::from_rgb(0xD9, 0x77, 0x06), Color32::from_rgb(0xF5, 0x9E, 0x0B));
    token!(error, Color32::from_rgb(0xE1, 0x1D, 0x48), Color32::from_rgb(0xFB, 0x71, 0x85));
}

/// Apply the selected KADR v2 theme (`SilverLight` or `CarbonDark`) to egui.
pub fn apply_kadr_theme(ctx: &egui::Context, theme: StudioTheme) {
    set_theme(theme);

    let mut visuals = match theme {
        StudioTheme::SilverLight => Visuals::light(),
        StudioTheme::CarbonDark => Visuals::dark(),
    };
    visuals.panel_fill = colors::surface_panel();
    visuals.window_fill = colors::surface_panel();
    visuals.extreme_bg_color = colors::surface_elevated();
    visuals.faint_bg_color = colors::surface_base();
    visuals.override_text_color = Some(colors::on_surface());

    visuals.window_shadow = egui::epaint::Shadow::NONE;
    visuals.popup_shadow = egui::epaint::Shadow::NONE;

    let crisp_stroke = Stroke::new(1.0_f32, colors::border_crisp());
    let control_round = Rounding::same(6.0);

    visuals.window_rounding = Rounding::same(10.0);
    visuals.window_stroke = crisp_stroke;

    visuals.widgets.noninteractive.bg_fill = colors::surface_panel();
    visuals.widgets.noninteractive.bg_stroke = crisp_stroke;
    visuals.widgets.noninteractive.fg_stroke = Stroke::new(1.0_f32, colors::on_surface());
    visuals.widgets.noninteractive.rounding = control_round;

    visuals.widgets.inactive.bg_fill = colors::surface_elevated();
    visuals.widgets.inactive.bg_stroke = crisp_stroke;
    visuals.widgets.inactive.fg_stroke = Stroke::new(1.0_f32, colors::on_surface());
    visuals.widgets.inactive.rounding = control_round;

    visuals.widgets.hovered.bg_fill = colors::surface_hover();
    visuals.widgets.hovered.bg_stroke = Stroke::new(1.0_f32, colors::on_surface_dim());
    visuals.widgets.hovered.fg_stroke = Stroke::new(1.0_f32, colors::on_surface());
    visuals.widgets.hovered.rounding = control_round;

    visuals.widgets.active.bg_fill = colors::primary();
    visuals.widgets.active.bg_stroke = Stroke::new(1.0_f32, colors::primary());
    visuals.widgets.active.fg_stroke = Stroke::new(1.0_f32, colors::on_primary());
    visuals.widgets.active.rounding = control_round;

    visuals.selection.bg_fill = colors::primary_container();
    visuals.selection.stroke = Stroke::new(1.0_f32, colors::primary());

    ctx.set_visuals(visuals);

    let mut style = (*ctx.style()).clone();
    style.spacing.item_spacing = egui::vec2(8.0, 8.0);
    style.spacing.window_margin = egui::Margin::same(10.0);
    style.spacing.button_padding = egui::vec2(12.0, 6.0);
    style.animation_time = 0.1;
    ctx.set_style(style);
}

#[allow(dead_code)]
pub fn apply_kestrel_theme(ctx: &egui::Context) {
    apply_kadr_theme(ctx, StudioTheme::SilverLight);
}
