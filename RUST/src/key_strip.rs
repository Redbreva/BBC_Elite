//! Function key label strip for BBC Elite.
//! Emulates the authentic BBC Micro keyboard template strip with modern clickability.

use eframe::egui::{self, Align2, Color32, CornerRadius, FontFamily, FontId, Pos2, Rect, Stroke, StrokeKind};

pub struct FunctionKeyStrip;

impl FunctionKeyStrip {
    pub const STRIP_HEIGHT: f32 = 64.0;
    pub const NUM_BUTTONS: usize = 12;

    pub fn get_button_specs(docked: bool, hires_mode: bool) -> Vec<(&'static str, &'static str, Vec<&'static str>)> {
        let (b0, b1, b2, b3) = if docked {
            (
                ("F0", "1", vec!["Launch"]),
                ("F1", "2", vec!["Buy", "Cargo"]),
                ("F2", "3", vec!["Sell", "Cargo"]),
                ("F3", "4", vec!["Equip", "Ship"]),
            )
        } else {
            (
                ("F0", "1", vec!["Front", "View"]),
                ("F1", "2", vec!["Rear", "View"]),
                ("F2", "3", vec!["Left", "View"]),
                ("F3", "4", vec!["Right", "View"]),
            )
        };

        let target_mode = if hires_mode { "BBC Mode" } else { "Hi-Res" };

        vec![
            b0,
            b1,
            b2,
            b3,
            ("F4", "5", vec!["Long Range", "Chart"]),
            ("F5", "6", vec!["Short Range", "Chart"]),
            ("F6", "7", vec!["Data On", "System"]),
            ("F7", "8", vec!["Market", "Prices"]),
            ("F8", "9", vec!["Status", "Mode"]),
            ("F9", "0", vec!["Inventory"]),
            ("TAB", "", vec!["Ship", "Lab"]),
            ("F12", "", vec![target_mode]),
        ]
    }

    pub fn get_active_button_idx(screen_mode: &str, view_dir: &str) -> Option<usize> {
        match screen_mode {
            "LAB" => Some(10),
            "FLIGHT" => match view_dir {
                "FRONT" => Some(0),
                "REAR" => Some(1),
                "LEFT" => Some(2),
                "RIGHT" => Some(3),
                _ => Some(0),
            },
            "BUY" => Some(1),
            "SELL" => Some(2),
            "EQUIP" => Some(3),
            "LONG_CHART" => Some(4),
            "SHORT_CHART" => Some(5),
            "SYSTEM_DATA" => Some(6),
            "MARKET_PRICES" => Some(7),
            "STATUS" => Some(8),
            "INVENTORY" => Some(9),
            _ => None,
        }
    }

    pub fn get_button_at(lx: f32, ly: f32) -> Option<usize> {
        if !(0.0..=1024.0).contains(&lx) || !(992.0..=(992.0 + Self::STRIP_HEIGHT)).contains(&ly) {
            return None;
        }
        let btn_w = 1024.0 / Self::NUM_BUTTONS as f32;
        let idx = (lx / btn_w).floor() as usize;
        if idx < Self::NUM_BUTTONS {
            Some(idx)
        } else {
            None
        }
    }

    /// Renders the 12-button function key strip in screen coordinates inside `strip_rect`.
    pub fn render(
        painter: &egui::Painter,
        strip_rect: Rect,
        scale: f32,
        docked: bool,
        screen_mode: &str,
        view_dir: &str,
        hires_mode: bool,
        hover_idx: Option<usize>,
    ) {
        // Dark charcoal bezel background
        painter.rect_filled(strip_rect, 0.0, Color32::from_rgb(16, 17, 22));
        // Top border accent line separating from the game screen
        painter.line_segment(
            [strip_rect.left_top(), strip_rect.right_top()],
            Stroke::new(1.0 * scale, Color32::from_rgb(70, 75, 95)),
        );

        let specs = Self::get_button_specs(docked, hires_mode);
        let active_idx = Self::get_active_button_idx(screen_mode, view_dir);
        let btn_w = strip_rect.width() / Self::NUM_BUTTONS as f32;

        for (i, (f_k, n_k, lines)) in specs.iter().enumerate() {
            let bx = strip_rect.left() + i as f32 * btn_w;
            let bw = (strip_rect.left() + (i + 1) as f32 * btn_w) - bx;
            let btn_r = Rect::from_min_size(
                Pos2::new(bx + 1.0 * scale, strip_rect.top() + 3.0 * scale),
                egui::vec2(bw - 2.0 * scale, strip_rect.height() - 6.0 * scale),
            );

            let is_active = Some(i) == active_idx;
            let is_hover = Some(i) == hover_idx;

            let (bg_col, border_col) = if is_active {
                (Color32::from_rgb(34, 38, 52), Color32::from_rgb(235, 195, 65))
            } else if is_hover {
                (Color32::from_rgb(28, 30, 42), Color32::from_rgb(130, 140, 170))
            } else {
                (Color32::from_rgb(21, 22, 29), Color32::from_rgb(46, 49, 62))
            };

            let cr = CornerRadius::same((3.0 * scale).round() as u8);
            painter.rect_filled(btn_r, cr, bg_col);
            painter.rect_stroke(btn_r, cr, Stroke::new(1.0 * scale, border_col), StrokeKind::Inside);

            // Header: Faint Fx + Normal Number Key
            let f_col = if f_k.starts_with('F') {
                Color32::from_rgb(175, 80, 80)
            } else {
                Color32::from_rgb(110, 130, 170)
            };
            let f_font = FontId::new(12.0 * scale, FontFamily::Monospace);
            let header_pos = Pos2::new(btn_r.left() + 5.0 * scale, btn_r.top() + 4.0 * scale);
            let f_rect = painter.text(header_pos, Align2::LEFT_TOP, *f_k, f_font.clone(), f_col);

            if !n_k.is_empty() {
                let sep_pos = Pos2::new(f_rect.right() + 2.0 * scale, btn_r.top() + 4.0 * scale);
                let sep_rect = painter.text(
                    sep_pos,
                    Align2::LEFT_TOP,
                    "/",
                    f_font.clone(),
                    Color32::from_rgb(80, 85, 105),
                );
                let n_col = if is_active {
                    Color32::from_rgb(255, 235, 100)
                } else {
                    Color32::from_rgb(230, 230, 240)
                };
                let n_pos = Pos2::new(sep_rect.right() + 2.0 * scale, btn_r.top() + 4.0 * scale);
                painter.text(n_pos, Align2::LEFT_TOP, *n_k, f_font, n_col);
            }

            // Action labels (1 or 2 lines)
            let lbl_col = if is_active {
                Color32::from_rgb(255, 235, 120)
            } else if is_hover {
                Color32::WHITE
            } else {
                Color32::from_rgb(220, 220, 230)
            };
            let lbl_font = FontId::new(11.5 * scale, FontFamily::Monospace);
            let line_spacing = 13.0 * scale;
            let total_h = lines.len() as f32 * line_spacing;
            let start_y = btn_r.top() + 20.0 * scale + ((btn_r.height() - 20.0 * scale) - total_h) * 0.5;

            for (j, line) in lines.iter().enumerate() {
                let cy = start_y + (j as f32 + 0.5) * line_spacing;
                painter.text(
                    Pos2::new(btn_r.center().x, cy),
                    Align2::CENTER_CENTER,
                    *line,
                    lbl_font.clone(),
                    lbl_col,
                );
            }
        }
    }
}
