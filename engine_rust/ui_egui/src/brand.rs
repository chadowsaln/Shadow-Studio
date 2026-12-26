//! Reusable KADR brand mark & wordmark renderer (shared across views).

use eframe::egui::{self, Color32, Pos2, RichText, Stroke};

use crate::theme::colors;

/// Paint the signature KADR 4-corner cinema viewfinder mark + Tally Red focal dot.
pub fn paint_kadr_logo(ui: &mut egui::Ui, busy: bool) {
    let dot_color = if busy {
        colors::warning()
    } else {
        colors::tally_red()
    };
    let (logo_rect, _) = ui.allocate_exact_size(egui::vec2(22.0, 22.0), egui::Sense::hover());
    paint_viewfinder_mark(ui.painter(), logo_rect, colors::on_surface(), dot_color);
    ui.label(
        RichText::new("KADR")
            .strong()
            .size(16.0)
            .color(colors::on_surface()),
    );
}

/// Low-level vector painter matching `docs/brand/kadr_mark_*.svg`.
pub fn paint_viewfinder_mark(
    painter: &egui::Painter,
    rect: egui::Rect,
    bracket_color: Color32,
    dot_color: Color32,
) {
    let stroke = Stroke::new(1.9_f32, bracket_color);
    let r = rect.shrink(2.0);
    let b = (r.width().min(r.height()) * 0.28).max(4.0);
    painter.line_segment([r.left_top(), Pos2::new(r.left() + b, r.top())], stroke);
    painter.line_segment([r.left_top(), Pos2::new(r.left(), r.top() + b)], stroke);
    painter.line_segment([r.right_top(), Pos2::new(r.right() - b, r.top())], stroke);
    painter.line_segment([r.right_top(), Pos2::new(r.right(), r.top() + b)], stroke);
    painter.line_segment([r.left_bottom(), Pos2::new(r.left() + b, r.bottom())], stroke);
    painter.line_segment([r.left_bottom(), Pos2::new(r.left(), r.bottom() - b)], stroke);
    painter.line_segment([r.right_bottom(), Pos2::new(r.right() - b, r.bottom())], stroke);
    painter.line_segment([r.right_bottom(), Pos2::new(r.right(), r.bottom() - b)], stroke);
    painter.circle_filled(r.center(), (r.width() * 0.14).max(2.6), dot_color);
}
