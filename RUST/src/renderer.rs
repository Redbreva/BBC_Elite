//! Authentic 1984 BBC Model B Split-Screen Mode 4 / Mode 5 Renderer
//! AND Native High-Resolution Vector Mode (1024x992).

use crate::commander::{laser_display_name, Commander, EQUIPMENT_CATALOG};
use crate::flight::SpaceBubble;
use crate::font::bbc_glyph_8x8;
use crate::galaxy::{distance_between, generate_market, PlanetarySystem, COMMODITIES};
use crate::math3d::{project_ship_edges, transform_for_view, Orientation, Vec3};
use crate::ships_data::ShipBlueprint;
use eframe::egui::{
    self, Align2, Color32, ColorImage, FontFamily, FontId, Pos2, Rect, Shape, Stroke, StrokeKind,
    TextureHandle, TextureOptions,
};
use std::collections::HashMap;
use std::f64::consts::PI;

pub const COL_BLACK: (u8, u8, u8) = (0, 0, 0);
pub const COL_WHITE: (u8, u8, u8) = (255, 255, 255);
pub const COL_RED: (u8, u8, u8) = (245, 28, 28);
pub const COL_DARK_RED: (u8, u8, u8) = (180, 30, 30);
pub const COL_YELLOW: (u8, u8, u8) = (252, 244, 32);
pub const COL_GREEN: (u8, u8, u8) = (32, 240, 40);
pub const COL_CYAN: (u8, u8, u8) = (40, 235, 235);
pub const COL_DIM_GRAY: (u8, u8, u8) = (85, 85, 85);

/// Software 256x248 pixel framebuffer for Authentic 1984 BBC Mode 4 / Mode 5.
pub struct PixelBuffer {
    pub width: i32,
    pub height: i32,
    pub pixels: Vec<(u8, u8, u8)>,
    pub clip: Option<(i32, i32, i32, i32)>, // (x, y, w, h)
}

impl PixelBuffer {
    pub fn new(width: i32, height: i32) -> Self {
        Self {
            width,
            height,
            pixels: vec![COL_BLACK; (width * height) as usize],
            clip: None,
        }
    }

    pub fn clear(&mut self, col: (u8, u8, u8)) {
        self.pixels.fill(col);
    }

    pub fn set_clip(&mut self, rect: Option<(i32, i32, i32, i32)>) {
        self.clip = rect;
    }

    #[inline]
    pub fn set_at(&mut self, x: i32, y: i32, col: (u8, u8, u8)) {
        if x < 0 || x >= self.width || y < 0 || y >= self.height {
            return;
        }
        if let Some((cx, cy, cw, ch)) = self.clip {
            if x < cx || x >= cx + cw || y < cy || y >= cy + ch {
                return;
            }
        }
        self.pixels[(y * self.width + x) as usize] = col;
    }

    pub fn draw_line(&mut self, x0: i32, y0: i32, x1: i32, y1: i32, col: (u8, u8, u8)) {
        let mut x = x0;
        let mut y = y0;
        let dx = (x1 - x0).abs();
        let sx = if x0 < x1 { 1 } else { -1 };
        let dy = -(y1 - y0).abs();
        let sy = if y0 < y1 { 1 } else { -1 };
        let mut err = dx + dy;

        loop {
            self.set_at(x, y, col);
            if x == x1 && y == y1 {
                break;
            }
            let e2 = 2 * err;
            if e2 >= dy {
                err += dy;
                x += sx;
            }
            if e2 <= dx {
                err += dx;
                y += sy;
            }
        }
    }

    pub fn fill_rect(&mut self, rx: i32, ry: i32, rw: i32, rh: i32, col: (u8, u8, u8)) {
        for y in ry..(ry + rh) {
            for x in rx..(rx + rw) {
                self.set_at(x, y, col);
            }
        }
    }

    pub fn stroke_rect(&mut self, rx: i32, ry: i32, rw: i32, rh: i32, col: (u8, u8, u8)) {
        if rw <= 0 || rh <= 0 {
            return;
        }
        self.draw_line(rx, ry, rx + rw - 1, ry, col);
        self.draw_line(rx, ry + rh - 1, rx + rw - 1, ry + rh - 1, col);
        self.draw_line(rx, ry, rx, ry + rh - 1, col);
        self.draw_line(rx + rw - 1, ry, rx + rw - 1, ry + rh - 1, col);
    }

    pub fn draw_circle(&mut self, cx: i32, cy: i32, r: i32, col: (u8, u8, u8), filled: bool) {
        if r <= 0 {
            self.set_at(cx, cy, col);
            return;
        }
        if filled {
            for dy in -r..=r {
                let hw = ((r * r - dy * dy) as f64).sqrt() as i32;
                for dx in -hw..=hw {
                    self.set_at(cx + dx, cy + dy, col);
                }
            }
            return;
        }
        let mut x = r;
        let mut y = 0;
        let mut err = 1 - x;
        while x >= y {
            self.set_at(cx + x, cy + y, col);
            self.set_at(cx + y, cy + x, col);
            self.set_at(cx - y, cy + x, col);
            self.set_at(cx - x, cy + y, col);
            self.set_at(cx - x, cy - y, col);
            self.set_at(cx - y, cy - x, col);
            self.set_at(cx + y, cy - x, col);
            self.set_at(cx + x, cy - y, col);
            y += 1;
            if err < 0 {
                err += 2 * y + 1;
            } else {
                x -= 1;
                err += 2 * (y - x) + 1;
            }
        }
    }

    pub fn draw_ellipse(&mut self, cx: i32, cy: i32, rx: i32, ry: i32, col: (u8, u8, u8)) {
        let steps = 72;
        let mut prev: Option<(i32, i32)> = None;
        for i in 0..=steps {
            let ang = (i as f64) * 2.0 * PI / (steps as f64);
            let px = (cx as f64 + (rx as f64) * ang.cos()).round() as i32;
            let py = (cy as f64 + (ry as f64) * ang.sin()).round() as i32;
            if let Some((ox, oy)) = prev {
                self.draw_line(ox, oy, px, py, col);
            }
            prev = Some((px, py));
        }
    }

    pub fn draw_lower_arc(&mut self, cx: i32, cy: i32, rx: i32, ry: i32, col: (u8, u8, u8)) {
        let steps = 36;
        let mut prev: Option<(i32, i32)> = None;
        for i in 0..=steps {
            let ang = (i as f64) * PI / (steps as f64);
            let px = (cx as f64 + (rx as f64) * ang.cos()).round() as i32;
            let py = (cy as f64 + (ry as f64) * ang.sin()).round() as i32;
            if let Some((ox, oy)) = prev {
                self.draw_line(ox, oy, px, py, col);
            }
            prev = Some((px, py));
        }
    }

    pub fn draw_text(&mut self, text: &str, mut x: i32, y: i32, col: (u8, u8, u8), center_x: bool) {
        let char_count = text.chars().count() as i32;
        if center_x {
            x -= (char_count * 8) / 2;
        }
        let mut cx = x;
        for ch in text.chars() {
            if ch != ' ' {
                let rows = bbc_glyph_8x8(ch);
                for (ry, &row_byte) in rows.iter().enumerate() {
                    if row_byte == 0 {
                        continue;
                    }
                    for rx in 0..8 {
                        if (row_byte & (0x80 >> rx)) != 0 {
                            self.set_at(cx + rx, y + ry as i32, col);
                        }
                    }
                }
            }
            cx += 8;
        }
    }
}

pub struct BBCRenderer {
    pub fb: PixelBuffer,
    pub scanlines_enabled: bool,
    pub backface_culling: bool,
    pub phosphor_mode: String, // "CLASSIC", "GREEN", "AMBER"
    pub hires_mode: bool,
    bbc_texture: Option<TextureHandle>,
}

impl BBCRenderer {
    pub const LOGICAL_W: i32 = 256;
    pub const LOGICAL_H: i32 = 248;
    pub const VIEW_W: i32 = 256;
    pub const VIEW_H: i32 = 192;
    pub const DASH_Y: i32 = 192;
    pub const DASH_H: i32 = 56;

    pub const HI_SCALE: f32 = 4.0;
    pub const HI_W: f32 = 1024.0;
    pub const HI_H: f32 = 992.0;
    pub const HI_VIEW_W: f32 = 1024.0;
    pub const HI_VIEW_H: f32 = 768.0;
    pub const HI_DASH_Y: f32 = 768.0;
    pub const HI_DASH_H: f32 = 224.0;

    pub fn new() -> Self {
        Self {
            fb: PixelBuffer::new(Self::LOGICAL_W, Self::LOGICAL_H),
            scanlines_enabled: true,
            backface_culling: true,
            phosphor_mode: "CLASSIC".to_string(),
            hires_mode: false,
            bbc_texture: None,
        }
    }

    #[inline]
    fn tint_rgb(&self, col: (u8, u8, u8)) -> Color32 {
        match self.phosphor_mode.as_str() {
            "GREEN" => Color32::from_rgb(
                ((col.0 as u16 * 60) / 255) as u8,
                col.1,
                ((col.2 as u16 * 90) / 255) as u8,
            ),
            "AMBER" => Color32::from_rgb(
                col.0,
                ((col.1 as u16 * 185) / 255) as u8,
                ((col.2 as u16 * 45) / 255) as u8,
            ),
            _ => Color32::from_rgb(col.0, col.1, col.2),
        }
    }

    #[inline]
    fn map_pt(&self, game_rect: Rect, hx: f32, hy: f32) -> Pos2 {
        let s = game_rect.width() / Self::HI_W;
        Pos2::new(game_rect.left() + hx * s, game_rect.top() + hy * s)
    }

    #[inline]
    fn map_rect(&self, game_rect: Rect, hx: f32, hy: f32, hw: f32, hh: f32) -> Rect {
        let s = game_rect.width() / Self::HI_W;
        Rect::from_min_size(
            Pos2::new(game_rect.left() + hx * s, game_rect.top() + hy * s),
            egui::vec2(hw * s, hh * s),
        )
    }

    fn draw_text_dual(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        text: &str,
        x: i32,
        y: i32,
        col: (u8, u8, u8),
        center_x: bool,
    ) {
        if self.hires_mode {
            let s = game_rect.width() / Self::HI_W;
            let font = FontId::new(22.0 * s, FontFamily::Monospace);
            let c32 = self.tint_rgb(col);
            let hx = (x as f32) * 4.0;
            let hy = (y as f32) * 4.0;
            let pos = self.map_pt(game_rect, hx, hy);
            if center_x {
                painter.text(pos, Align2::CENTER_TOP, text, font, c32);
            } else {
                painter.text(pos, Align2::LEFT_TOP, text, font, c32);
            }
        } else {
            self.fb.draw_text(text, x, y, col, center_x);
        }
    }

    fn draw_text_hi(
        &self,
        painter: &egui::Painter,
        game_rect: Rect,
        text: &str,
        hx: f32,
        hy: f32,
        col: (u8, u8, u8),
        center_x: bool,
    ) {
        let s = game_rect.width() / Self::HI_W;
        let font = FontId::new(22.0 * s, FontFamily::Monospace);
        let c32 = self.tint_rgb(col);
        let pos = self.map_pt(game_rect, hx, hy);
        if center_x {
            painter.text(pos, Align2::CENTER_TOP, text, font, c32);
        } else {
            painter.text(pos, Align2::LEFT_TOP, text, font, c32);
        }
    }

    fn draw_wrapped_dual(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        text: &str,
        x: i32,
        y: i32,
        max_cols: usize,
        col: (u8, u8, u8),
        line_height: i32,
    ) -> i32 {
        let mut line = String::new();
        let mut cy = y;
        for word in text.split(' ') {
            let candidate = if line.is_empty() {
                word.to_string()
            } else {
                format!("{} {}", line, word)
            };
            if candidate.chars().count() <= max_cols {
                line = candidate;
            } else {
                self.draw_text_dual(painter, game_rect, &line, x, cy, col, false);
                cy += line_height;
                line = word.to_string();
            }
        }
        if !line.is_empty() {
            self.draw_text_dual(painter, game_rect, &line, x, cy, col, false);
            cy += line_height;
        }
        cy
    }

    fn draw_line_dual(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        x0: f32,
        y0: f32,
        x1: f32,
        y1: f32,
        col: (u8, u8, u8),
    ) {
        if self.hires_mode {
            let s = game_rect.width() / Self::HI_W;
            let p0 = self.map_pt(game_rect, x0 * 4.0, y0 * 4.0);
            let p1 = self.map_pt(game_rect, x1 * 4.0, y1 * 4.0);
            painter.line_segment([p0, p1], Stroke::new((1.5 * s).max(1.0), self.tint_rgb(col)));
        } else {
            self.fb.draw_line(x0 as i32, y0 as i32, x1 as i32, y1 as i32, col);
        }
    }

    fn draw_rect_dual(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        rx: i32,
        ry: i32,
        rw: i32,
        rh: i32,
        col: (u8, u8, u8),
        filled: bool,
    ) {
        if self.hires_mode {
            let s = game_rect.width() / Self::HI_W;
            let r = self.map_rect(
                game_rect,
                rx as f32 * 4.0,
                ry as f32 * 4.0,
                rw as f32 * 4.0,
                rh as f32 * 4.0,
            );
            if filled {
                painter.rect_filled(r, 0.0, self.tint_rgb(col));
            } else {
                painter.rect_stroke(
                    r,
                    0.0,
                    Stroke::new((1.5 * s).max(1.0), self.tint_rgb(col)),
                    StrokeKind::Inside,
                );
            }
        } else if filled {
            self.fb.fill_rect(rx, ry, rw, rh, col);
        } else {
            self.fb.stroke_rect(rx, ry, rw, rh, col);
        }
    }

    fn draw_circle_dual(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        cx: f32,
        cy: f32,
        r: f32,
        col: (u8, u8, u8),
        filled: bool,
    ) {
        if self.hires_mode {
            let s = game_rect.width() / Self::HI_W;
            let center = self.map_pt(game_rect, cx * 4.0, cy * 4.0);
            let rad = r * 4.0 * s;
            if filled {
                painter.circle_filled(center, rad, self.tint_rgb(col));
            } else {
                painter.circle_stroke(center, rad, Stroke::new((1.5 * s).max(1.0), self.tint_rgb(col)));
            }
        } else {
            self.fb
                .draw_circle(cx as i32, cy as i32, r as i32, col, filled);
        }
    }

    pub fn clear_viewport(&mut self, painter: &egui::Painter, game_rect: Rect) {
        if self.hires_mode {
            let s = game_rect.width() / Self::HI_W;
            let vr = self.map_rect(game_rect, 0.0, 0.0, Self::HI_VIEW_W, Self::HI_VIEW_H);
            painter.rect_filled(vr, 0.0, Color32::BLACK);
            painter.rect_stroke(
                vr,
                0.0,
                Stroke::new((1.5 * s).max(1.0), self.tint_rgb(COL_WHITE)),
                StrokeKind::Inside,
            );
        } else {
            self.fb.clear(COL_BLACK);
            self.fb.stroke_rect(0, 0, Self::LOGICAL_W, Self::VIEW_H, COL_WHITE);
        }
    }

    fn draw_menu_header(&mut self, painter: &egui::Painter, game_rect: Rect, title: &str) {
        self.clear_viewport(painter, game_rect);
        self.draw_text_dual(painter, game_rect, title, 128, 4, COL_YELLOW, true);
        self.draw_line_dual(painter, game_rect, 1.0, 14.0, 254.0, 14.0, COL_WHITE);
    }

    // ------------------------------------------------------------------
    // UPPER VIEWPORT: 3D SPACE FLIGHT
    // ------------------------------------------------------------------
    pub fn render_space_view(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        bubble: &SpaceBubble,
        cmdr: &Commander,
        view_dir: &str,
        firing_laser_frames: i32,
        hyperspace_rings: Option<&[(f64, f64, f64)]>,
    ) {
        self.clear_viewport(painter, game_rect);

        if self.hires_mode {
            let s = game_rect.width() / Self::HI_W;
            let clip_r = self.map_rect(game_rect, 2.0, 2.0, Self::HI_VIEW_W - 4.0, Self::HI_VIEW_H - 4.0);
            let vp = painter.with_clip_rect(clip_r);
            let white = self.tint_rgb(COL_WHITE);

            if bubble.energy_bomb_flash > 0.0 && ((bubble.energy_bomb_flash * 30.0) as i32) % 2 == 0 {
                vp.rect_filled(clip_r, 0.0, white);
            }

            let cx = 512.0;
            let cy = 384.0;
            let fov = 512.0;

            // 1. Stardust
            for &star in &bubble.stars {
                let (spos, _) = transform_for_view(star, Orientation::default(), view_dir);
                if spos.2 > 12.0 {
                    let sx = (cx + (spos.0 * fov) / spos.2) as f32;
                    let sy = (cy - (spos.1 * fov) / spos.2) as f32;
                    if sx > 2.0 && sx < Self::HI_VIEW_W - 2.0 && sy > 2.0 && sy < Self::HI_VIEW_H - 2.0 {
                        let sz = if spos.2 < 110.0 { 2.5 } else { 1.5 };
                        let r = self.map_rect(game_rect, sx, sy, sz, sz);
                        vp.rect_filled(r, 0.0, white);
                    }
                }
            }

            // 2. Sun & Planet
            if !bubble.witchspace {
                self.draw_celestial_body_hi(&vp, game_rect, bubble.sun_pos, bubble.sun_radius, view_dir, true);
                self.draw_celestial_body_hi(&vp, game_rect, bubble.planet_pos, bubble.planet_radius, view_dir, false);
            }

            // 3. Ships back-to-front
            let mut sorted_ships = bubble.ships.clone();
            sorted_ships.sort_by(|a, b| {
                let da = a.pos.0 * a.pos.0 + a.pos.1 * a.pos.1 + a.pos.2 * a.pos.2;
                let db = b.pos.0 * b.pos.0 + b.pos.1 * b.pos.1 + b.pos.2 * b.pos.2;
                db.partial_cmp(&da).unwrap_or(std::cmp::Ordering::Equal)
            });

            for ship in &sorted_ships {
                let (vpos, vorient) = transform_for_view(ship.pos, ship.orient, view_dir);
                let segments = project_ship_edges(
                    &ship.blueprint,
                    vpos,
                    vorient,
                    fov,
                    cx,
                    cy,
                    self.backface_culling,
                );
                for (x0, y0, x1, y1) in segments {
                    let p0 = self.map_pt(game_rect, x0 as f32, y0 as f32);
                    let p1 = self.map_pt(game_rect, x1 as f32, y1 as f32);
                    vp.line_segment([p0, p1], Stroke::new((1.4 * s).max(1.0), white));
                }

                if ship.firing_laser_timer > 0.0 && vpos.2 > 20.0 {
                    let gun_local = ship.blueprint.vertices[ship.blueprint.gun_vertex];
                    let gun_world = vorient.local_to_world(gun_local);
                    let gx = vpos.0 + gun_world.0;
                    let gy = vpos.1 + gun_world.1;
                    let gz = (vpos.2 + gun_world.2).max(20.0);
                    let sx = (cx + (gx * fov) / gz) as f32;
                    let sy = (cy - (gy * fov) / gz) as f32;
                    let tx = if sx < cx as f32 { 80.0 } else { 1024.0 - 80.0 };
                    let ty = if sy > cy as f32 { 740.0 } else { 40.0 };
                    let p0 = self.map_pt(game_rect, sx, sy);
                    let p1 = self.map_pt(game_rect, tx, ty);
                    vp.line_segment([p0, p1], Stroke::new((1.5 * s).max(1.0), white));
                }
            }

            // 4. Explosions
            for exp in &bubble.explosions {
                let (epos, _) = transform_for_view(exp.pos, Orientation::default(), view_dir);
                if epos.2 <= 20.0 {
                    continue;
                }
                for &(offset, vel) in &exp.particles {
                    let px = epos.0 + offset.0 + vel.0 * exp.age;
                    let py = epos.1 + offset.1 + vel.1 * exp.age;
                    let pz = epos.2 + offset.2 + vel.2 * exp.age;
                    if pz > 20.0 {
                        let sx = (cx + (px * fov) / pz) as f32;
                        let sy = (cy - (py * fov) / pz) as f32;
                        if sx > 2.0 && sx < Self::HI_VIEW_W - 2.0 && sy > 2.0 && sy < Self::HI_VIEW_H - 2.0 {
                            let r = self.map_rect(game_rect, sx, sy, 2.0, 2.0);
                            vp.rect_filled(r, 0.0, white);
                        }
                    }
                }
            }

            // 5. Hyperspace rings
            if let Some(rings) = hyperspace_rings {
                for &(rx, ry, rr) in rings {
                    if rr > 2.0 {
                        let center = self.map_pt(game_rect, (rx * 4.0) as f32, (ry * 4.0) as f32);
                        vp.circle_stroke(
                            center,
                            (rr * 4.0) as f32 * s,
                            Stroke::new((1.5 * s).max(1.0), white),
                        );
                    }
                }
            }

            // 6. Crosshairs & Player Lasers
            self.draw_crosshairs_hi(&vp, game_rect, view_dir);
            if firing_laser_frames > 0 {
                self.draw_player_laser_beams_hi(&vp, game_rect, cmdr.get_laser(view_dir));
            }
        } else {
            // BBC 256x192 Viewport
            self.fb.set_clip(Some((1, 1, Self::VIEW_W - 2, Self::VIEW_H - 2)));
            if bubble.energy_bomb_flash > 0.0 && ((bubble.energy_bomb_flash * 30.0) as i32) % 2 == 0 {
                self.fb.fill_rect(1, 1, Self::VIEW_W - 2, Self::VIEW_H - 2, COL_WHITE);
            }

            let cx = 128.0;
            let cy = 96.0;
            let fov = 128.0;

            for &star in &bubble.stars {
                let (spos, _) = transform_for_view(star, Orientation::default(), view_dir);
                if spos.2 > 12.0 {
                    let sx = (cx + (spos.0 * fov) / spos.2) as i32;
                    let sy = (cy - (spos.1 * fov) / spos.2) as i32;
                    self.fb.set_at(sx, sy, COL_WHITE);
                    if spos.2 < 110.0 {
                        self.fb.set_at(sx + 1, sy, COL_WHITE);
                    }
                }
            }

            if !bubble.witchspace {
                self.draw_celestial_body_bbc(bubble.sun_pos, bubble.sun_radius, view_dir, true);
                self.draw_celestial_body_bbc(bubble.planet_pos, bubble.planet_radius, view_dir, false);
            }

            let mut sorted_ships = bubble.ships.clone();
            sorted_ships.sort_by(|a, b| {
                let da = a.pos.0 * a.pos.0 + a.pos.1 * a.pos.1 + a.pos.2 * a.pos.2;
                let db = b.pos.0 * b.pos.0 + b.pos.1 * b.pos.1 + b.pos.2 * b.pos.2;
                db.partial_cmp(&da).unwrap_or(std::cmp::Ordering::Equal)
            });

            for ship in &sorted_ships {
                let (vpos, vorient) = transform_for_view(ship.pos, ship.orient, view_dir);
                let segments = project_ship_edges(
                    &ship.blueprint,
                    vpos,
                    vorient,
                    fov,
                    cx,
                    cy,
                    self.backface_culling,
                );
                for (x0, y0, x1, y1) in segments {
                    self.fb.draw_line(x0 as i32, y0 as i32, x1 as i32, y1 as i32, COL_WHITE);
                }

                if ship.firing_laser_timer > 0.0 && vpos.2 > 20.0 {
                    let gun_local = ship.blueprint.vertices[ship.blueprint.gun_vertex];
                    let gun_world = vorient.local_to_world(gun_local);
                    let gx = vpos.0 + gun_world.0;
                    let gy = vpos.1 + gun_world.1;
                    let gz = (vpos.2 + gun_world.2).max(20.0);
                    let sx = (cx + (gx * fov) / gz) as i32;
                    let sy = (cy - (gy * fov) / gz) as i32;
                    let tx = if sx < 128 { 20 } else { 236 };
                    let ty = if sy > 96 { 185 } else { 10 };
                    self.fb.draw_line(sx, sy, tx, ty, COL_WHITE);
                }
            }

            for exp in &bubble.explosions {
                let (epos, _) = transform_for_view(exp.pos, Orientation::default(), view_dir);
                if epos.2 <= 20.0 {
                    continue;
                }
                for &(offset, vel) in &exp.particles {
                    let px = epos.0 + offset.0 + vel.0 * exp.age;
                    let py = epos.1 + offset.1 + vel.1 * exp.age;
                    let pz = epos.2 + offset.2 + vel.2 * exp.age;
                    if pz > 20.0 {
                        let sx = (cx + (px * fov) / pz) as i32;
                        let sy = (cy - (py * fov) / pz) as i32;
                        self.fb.set_at(sx, sy, COL_WHITE);
                    }
                }
            }

            if let Some(rings) = hyperspace_rings {
                for &(rx, ry, rr) in rings {
                    if rr > 2.0 {
                        self.fb.draw_circle(rx as i32, ry as i32, rr as i32, COL_WHITE, false);
                    }
                }
            }

            self.draw_crosshairs_bbc(view_dir);
            if firing_laser_frames > 0 {
                self.draw_player_laser_beams_bbc(cmdr.get_laser(view_dir));
            }
            self.fb.set_clip(None);
        }

        if view_dir != "FRONT" {
            let label = match view_dir {
                "REAR" => "REAR VIEW",
                "LEFT" => "LEFT VIEW",
                "RIGHT" => "RIGHT VIEW",
                _ => "FRONT VIEW",
            };
            self.draw_text_dual(painter, game_rect, label, 128, 6, COL_WHITE, true);
        }
    }

    fn draw_celestial_body_bbc(&mut self, pos: Vec3, radius: f64, view_dir: &str, is_sun: bool) {
        let (vpos, _) = transform_for_view(pos, Orientation::default(), view_dir);
        if vpos.2 <= 120.0 {
            return;
        }
        let isx = (128.0 + (vpos.0 * 128.0) / vpos.2) as i32;
        let isy = (96.0 - (vpos.1 * 128.0) / vpos.2) as i32;
        let isr = ((radius * 128.0) / vpos.2) as i32;
        if !(2..=600).contains(&isr) {
            return;
        }
        if isx + isr < 0 || isx - isr > 256 || isy + isr < 0 || isy - isr > 192 {
            return;
        }
        if is_sun {
            for dy in -isr..=isr {
                let py = isy + dy;
                if py < 1 || py >= 191 {
                    continue;
                }
                let half_w = ((isr * isr - dy * dy).max(0) as f64).sqrt() as i32;
                let fringe = (py * 37) & 3;
                let x0 = (isx - half_w - fringe).max(1);
                let x1 = (isx + half_w + fringe).min(254);
                self.fb.draw_line(x0, py, x1, py, COL_WHITE);
            }
        } else {
            self.fb.draw_circle(isx, isy, isr, COL_WHITE, false);
            if isr >= 12 {
                self.fb.draw_lower_arc(isx, isy, isr, isr / 3, COL_WHITE);
            }
        }
    }

    fn draw_celestial_body_hi(
        &self,
        vp: &egui::Painter,
        game_rect: Rect,
        pos: Vec3,
        radius: f64,
        view_dir: &str,
        is_sun: bool,
    ) {
        let (vpos, _) = transform_for_view(pos, Orientation::default(), view_dir);
        if vpos.2 <= 120.0 {
            return;
        }
        let sx = (512.0 + (vpos.0 * 512.0) / vpos.2) as f32;
        let sy = (384.0 - (vpos.1 * 512.0) / vpos.2) as f32;
        let sr = ((radius * 512.0) / vpos.2) as f32;
        if !(8.0..=2400.0).contains(&sr) {
            return;
        }
        if sx + sr < 0.0 || sx - sr > 1024.0 || sy + sr < 0.0 || sy - sr > 768.0 {
            return;
        }
        let s = game_rect.width() / Self::HI_W;
        let white = self.tint_rgb(COL_WHITE);

        if is_sun {
            let isy = sy as i32;
            let isr = sr as i32;
            for dy in -isr..=isr {
                let py = isy + dy;
                if py < 2 || py >= 766 {
                    continue;
                }
                let half_w = ((isr * isr - dy * dy).max(0) as f64).sqrt() as f32;
                let fringe = (((py / 4) * 37) & 3) as f32 * 4.0;
                let x0 = (sx - half_w - fringe).max(2.0);
                let x1 = (sx + half_w + fringe).min(1022.0);
                let p0 = self.map_pt(game_rect, x0, py as f32);
                let p1 = self.map_pt(game_rect, x1, py as f32);
                vp.line_segment([p0, p1], Stroke::new((1.2 * s).max(1.0), white));
            }
        } else {
            let center = self.map_pt(game_rect, sx, sy);
            vp.circle_stroke(center, sr * s, Stroke::new((1.5 * s).max(1.0), white));
            if sr >= 48.0 {
                let steps = 48;
                let mut prev: Option<Pos2> = None;
                for i in 0..=steps {
                    let ang = (i as f64) * PI / (steps as f64);
                    let px = sx + sr * (ang.cos() as f32);
                    let py = sy + (sr / 3.0) * (ang.sin() as f32);
                    let pt = self.map_pt(game_rect, px, py);
                    if let Some(p0) = prev {
                        vp.line_segment([p0, pt], Stroke::new((1.3 * s).max(1.0), white));
                    }
                    prev = Some(pt);
                }
            }
        }
    }

    fn draw_crosshairs_bbc(&mut self, view_dir: &str) {
        let (icx, icy) = (128, 96);
        match view_dir {
            "FRONT" => {
                self.fb.draw_line(icx - 12, icy, icx - 4, icy, COL_WHITE);
                self.fb.draw_line(icx + 4, icy, icx + 12, icy, COL_WHITE);
                self.fb.draw_line(icx, icy - 12, icx, icy - 4, COL_WHITE);
                self.fb.draw_line(icx, icy + 4, icx, icy + 12, COL_WHITE);
            }
            "REAR" => {
                self.fb.draw_line(icx - 10, icy - 6, icx - 4, icy, COL_WHITE);
                self.fb.draw_line(icx - 10, icy + 6, icx - 4, icy, COL_WHITE);
                self.fb.draw_line(icx + 10, icy - 6, icx + 4, icy, COL_WHITE);
                self.fb.draw_line(icx + 10, icy + 6, icx + 4, icy, COL_WHITE);
            }
            _ => {
                self.fb.stroke_rect(icx - 7, icy - 7, 15, 15, COL_WHITE);
                self.fb.draw_line(icx - 13, icy, icx - 7, icy, COL_WHITE);
                self.fb.draw_line(icx + 7, icy, icx + 13, icy, COL_WHITE);
            }
        }
    }

    fn draw_crosshairs_hi(&self, vp: &egui::Painter, game_rect: Rect, view_dir: &str) {
        let s = game_rect.width() / Self::HI_W;
        let stroke = Stroke::new((1.5 * s).max(1.0), self.tint_rgb(COL_WHITE));
        let (cx, cy) = (512.0, 384.0);
        match view_dir {
            "FRONT" => {
                vp.line_segment([self.map_pt(game_rect, cx - 48.0, cy), self.map_pt(game_rect, cx - 16.0, cy)], stroke);
                vp.line_segment([self.map_pt(game_rect, cx + 16.0, cy), self.map_pt(game_rect, cx + 48.0, cy)], stroke);
                vp.line_segment([self.map_pt(game_rect, cx, cy - 48.0), self.map_pt(game_rect, cx, cy - 16.0)], stroke);
                vp.line_segment([self.map_pt(game_rect, cx, cy + 16.0), self.map_pt(game_rect, cx, cy + 48.0)], stroke);
            }
            "REAR" => {
                vp.line_segment([self.map_pt(game_rect, cx - 40.0, cy - 24.0), self.map_pt(game_rect, cx - 16.0, cy)], stroke);
                vp.line_segment([self.map_pt(game_rect, cx - 40.0, cy + 24.0), self.map_pt(game_rect, cx - 16.0, cy)], stroke);
                vp.line_segment([self.map_pt(game_rect, cx + 40.0, cy - 24.0), self.map_pt(game_rect, cx + 16.0, cy)], stroke);
                vp.line_segment([self.map_pt(game_rect, cx + 40.0, cy + 24.0), self.map_pt(game_rect, cx + 16.0, cy)], stroke);
            }
            _ => {
                let r = self.map_rect(game_rect, cx - 28.0, cy - 28.0, 60.0, 60.0);
                vp.rect_stroke(r, 0.0, stroke, StrokeKind::Inside);
                vp.line_segment([self.map_pt(game_rect, cx - 52.0, cy), self.map_pt(game_rect, cx - 28.0, cy)], stroke);
                vp.line_segment([self.map_pt(game_rect, cx + 28.0, cy), self.map_pt(game_rect, cx + 52.0, cy)], stroke);
            }
        }
    }

    fn draw_player_laser_beams_bbc(&mut self, laser_type: &str) {
        let (icx, icy) = (128, 96);
        self.fb.draw_line(6, 189, icx - 2, icy + 1, COL_WHITE);
        self.fb.draw_line(250, 189, icx + 2, icy + 1, COL_WHITE);
        if matches!(laser_type, "BEAM_LASER" | "MILITARY_LASER" | "MINING_LASER") {
            self.fb.draw_line(18, 189, icx - 1, icy + 2, COL_WHITE);
            self.fb.draw_line(238, 189, icx + 1, icy + 2, COL_WHITE);
        }
    }

    fn draw_player_laser_beams_hi(&self, vp: &egui::Painter, game_rect: Rect, laser_type: &str) {
        let s = game_rect.width() / Self::HI_W;
        let stroke = Stroke::new((1.6 * s).max(1.0), self.tint_rgb(COL_WHITE));
        let (cx, cy) = (512.0, 384.0);
        let y_bot = 756.0;
        vp.line_segment([self.map_pt(game_rect, 24.0, y_bot), self.map_pt(game_rect, cx - 8.0, cy + 4.0)], stroke);
        vp.line_segment([self.map_pt(game_rect, 1000.0, y_bot), self.map_pt(game_rect, cx + 8.0, cy + 4.0)], stroke);
        if matches!(laser_type, "BEAM_LASER" | "MILITARY_LASER" | "MINING_LASER") {
            vp.line_segment([self.map_pt(game_rect, 72.0, y_bot), self.map_pt(game_rect, cx - 4.0, cy + 8.0)], stroke);
            vp.line_segment([self.map_pt(game_rect, 952.0, y_bot), self.map_pt(game_rect, cx + 4.0, cy + 8.0)], stroke);
        }
    }

    // ------------------------------------------------------------------
    // LOWER DASHBOARD: AUTHENTIC 4-COLOUR BBC MODE 5 HUD & HI-RES HUD
    // ------------------------------------------------------------------
    pub fn render_dashboard(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        bubble: &SpaceBubble,
        cmdr: &Commander,
    ) {
        if self.hires_mode {
            self.render_dashboard_hires(painter, game_rect, bubble, cmdr);
        } else {
            self.render_dashboard_bbc(bubble, cmdr);
        }
    }

    fn render_dashboard_bbc(&mut self, bubble: &SpaceBubble, cmdr: &Commander) {
        let y0 = Self::DASH_Y;
        self.fb.fill_rect(0, y0, Self::LOGICAL_W, Self::DASH_H, COL_BLACK);
        self.fb.stroke_rect(0, y0, Self::LOGICAL_W, Self::DASH_H, COL_WHITE);
        self.fb.draw_line(64, y0, 64, y0 + Self::DASH_H - 1, COL_WHITE);
        self.fb.draw_line(191, y0, 191, y0 + Self::DASH_H - 1, COL_WHITE);

        self.draw_bar_gauge_bbc("FS", y0 + 4, bubble.front_shield / 255.0, true, true, false, None);
        self.draw_bar_gauge_bbc("AS", y0 + 11, bubble.aft_shield / 255.0, true, true, false, None);
        self.draw_bar_gauge_bbc("FU", y0 + 18, cmdr.fuel_tenths as f64 / 70.0, true, false, false, Some(COL_YELLOW));
        self.draw_bar_gauge_bbc("CT", y0 + 25, bubble.cabin_temp / 255.0, true, false, true, None);
        self.draw_bar_gauge_bbc("LT", y0 + 32, bubble.laser_temp / 255.0, true, false, true, None);
        self.draw_bar_gauge_bbc("AL", y0 + 39, bubble.altitude / 255.0, true, true, false, None);

        self.fb.draw_text("M", 4, y0 + 46, COL_YELLOW, false);
        for m_idx in 0..4 {
            let mx = 18 + m_idx * 11;
            let my = y0 + 47;
            if m_idx < cmdr.missiles {
                let m_col = if m_idx == cmdr.missiles - 1 && bubble.missile_state == "LOCKED" {
                    COL_RED
                } else if m_idx == cmdr.missiles - 1 && bubble.missile_state == "SEEKING" {
                    COL_YELLOW
                } else {
                    COL_GREEN
                };
                self.fb.fill_rect(mx, my, 8, 6, m_col);
            } else {
                self.fb.stroke_rect(mx, my, 8, 6, COL_RED);
            }
        }

        if bubble.ecm_timer > 0.0 {
            self.fb.draw_text("E", 68, y0 + 4, COL_YELLOW, false);
        }
        if bubble.in_safe_zone() {
            self.fb.draw_text("S", 68, y0 + 44, COL_GREEN, false);
        } else if bubble.docking_computer_on {
            self.fb.draw_text("C", 68, y0 + 44, COL_YELLOW, false);
        }

        let (comp_cx, comp_cy, comp_r) = (179, y0 + 11, 8);
        self.fb.draw_circle(comp_cx, comp_cy, comp_r, COL_WHITE, false);
        let compass_target = bubble
            .get_station()
            .map(|st| st.pos)
            .unwrap_or(bubble.planet_pos);
        let t_norm = Self::normalize_safe(compass_target);
        let dot_x = (comp_cx as f64 + t_norm.0 * ((comp_r - 2) as f64)) as i32;
        let dot_y = (comp_cy as f64 - t_norm.1 * ((comp_r - 2) as f64)) as i32;
        if t_norm.2 >= 0.0 {
            self.fb.fill_rect(dot_x - 1, dot_y - 1, 3, 3, COL_YELLOW);
        } else {
            self.fb.stroke_rect(dot_x - 2, dot_y - 2, 4, 4, COL_GREEN);
        }

        let (sc_cx, sc_cy, sc_rx, sc_ry) = (128, y0 + 31, 54, 19);
        self.fb.draw_ellipse(sc_cx, sc_cy, sc_rx, sc_ry, COL_RED);
        let fov_x = (sc_rx as f64 * 0.6) as i32;
        let fov_y = (sc_ry as f64 * 0.8) as i32;
        self.fb.draw_line(sc_cx, sc_cy, sc_cx - fov_x, sc_cy - fov_y, COL_RED);
        self.fb.draw_line(sc_cx, sc_cy, sc_cx + fov_x, sc_cy - fov_y, COL_RED);
        self.fb.draw_line(sc_cx - sc_rx, sc_cy, sc_cx + sc_rx, sc_cy, COL_RED);

        let max_scan_range = 2800.0;
        for ship in &bubble.ships {
            let mut sx_norm = (ship.pos.0 / max_scan_range).clamp(-1.0, 1.0);
            let mut sz_norm = (ship.pos.2 / max_scan_range).clamp(-1.0, 1.0);
            let sy_norm = (ship.pos.1 / (max_scan_range * 0.6)).clamp(-1.0, 1.0);

            let mag_xz = sx_norm.hypot(sz_norm);
            if mag_xz > 0.95 {
                sx_norm = (sx_norm / mag_xz) * 0.95;
                sz_norm = (sz_norm / mag_xz) * 0.95;
            }

            let base_x = (sc_cx as f64 + sx_norm * ((sc_rx - 4) as f64)) as i32;
            let base_y = (sc_cy as f64 - sz_norm * ((sc_ry - 3) as f64)) as i32;
            let stalk_h = (sy_norm * 14.0) as i32;
            let head_y = (base_y - stalk_h).clamp(y0 + 3, y0 + Self::DASH_H - 4);

            let col = if ship.role() == "station" {
                COL_GREEN
            } else if ship.role() == "missile" {
                COL_RED
            } else if ship.hostile {
                COL_YELLOW
            } else {
                COL_WHITE
            };

            self.fb.draw_line(base_x, base_y, base_x, head_y, col);
            self.fb.fill_rect(base_x - 1, head_y - 1, 3, 2, col);
        }

        self.draw_bar_gauge_bbc("SP", y0 + 4, bubble.speed / SpaceBubble::MAX_SPEED, false, false, false, None);
        self.draw_center_tick_gauge_bbc("RL", y0 + 11, bubble.roll_rate);
        self.draw_center_tick_gauge_bbc("DC", y0 + 18, bubble.pitch_rate);

        for bank_idx in 0..4 {
            let bank_num = bank_idx + 1;
            let by = y0 + 26 + bank_idx * 7;
            let threshold_low = (3 - bank_idx) as f64 * 64.0;
            let fill = ((bubble.energy - threshold_low) / 64.0).clamp(0.0, 1.0);
            self.fb.draw_text(&bank_num.to_string(), 194, by - 1, COL_RED, false);
            self.fb.stroke_rect(204, by, 48, 5, COL_RED);
            let bar_w = (fill * 46.0) as i32;
            if bar_w > 0 {
                let col = if bank_idx < 3 || fill > 0.35 {
                    COL_YELLOW
                } else {
                    COL_RED
                };
                self.fb.fill_rect(205, by + 1, bar_w, 3, col);
            }
        }
    }

    fn draw_bar_gauge_bbc(
        &mut self,
        label: &str,
        y: i32,
        ratio: f64,
        left_side: bool,
        warn_low: bool,
        warn_high: bool,
        fixed_col: Option<(u8, u8, u8)>,
    ) {
        let ratio = ratio.clamp(0.0, 1.0);
        let lx = if left_side { 3 } else { 194 };
        let bx = if left_side { 21 } else { 212 };
        let bw = 40;

        self.fb.draw_text(label, lx, y - 1, COL_RED, false);
        self.fb.fill_rect(bx, y, bw, 5, COL_BLACK);
        let fill_w = (ratio * bw as f64) as i32;
        if fill_w > 0 {
            let col = if let Some(fc) = fixed_col {
                fc
            } else if warn_low && ratio < 0.28 {
                COL_RED
            } else if warn_high && ratio > 0.75 {
                COL_RED
            } else {
                COL_YELLOW
            };
            self.fb.fill_rect(bx, y, fill_w, 5, col);
        }
    }

    fn draw_center_tick_gauge_bbc(&mut self, label: &str, y: i32, val: f64) {
        let val = val.clamp(-1.0, 1.0);
        self.fb.draw_text(label, 194, y - 1, COL_RED, false);
        let (bx, bw) = (212, 40);
        let center_x = bx + bw / 2;
        self.fb.draw_line(bx, y + 2, bx + bw, y + 2, COL_RED);
        self.fb.draw_line(center_x, y, center_x, y + 4, COL_RED);
        let tick_x = center_x + (val * ((bw / 2 - 2) as f64)) as i32;
        self.fb.draw_line(tick_x, y, tick_x, y + 4, COL_YELLOW);
        self.fb.draw_line(tick_x + 1, y, tick_x + 1, y + 4, COL_YELLOW);
    }

    fn render_dashboard_hires(
        &self,
        painter: &egui::Painter,
        game_rect: Rect,
        bubble: &SpaceBubble,
        cmdr: &Commander,
    ) {
        let s = game_rect.width() / Self::HI_W;
        let y0 = Self::HI_DASH_Y;
        let w = Self::HI_W;
        let h = Self::HI_DASH_H;

        let dash_r = self.map_rect(game_rect, 0.0, y0, w, h);
        painter.rect_filled(dash_r, 0.0, Color32::BLACK);
        painter.rect_stroke(
            dash_r,
            0.0,
            Stroke::new((2.0 * s).max(1.0), self.tint_rgb(COL_WHITE)),
            StrokeKind::Inside,
        );

        // Vertical dividers
        painter.line_segment(
            [self.map_pt(game_rect, 256.0, y0), self.map_pt(game_rect, 256.0, y0 + h)],
            Stroke::new((2.0 * s).max(1.0), self.tint_rgb(COL_WHITE)),
        );
        painter.line_segment(
            [self.map_pt(game_rect, 768.0, y0), self.map_pt(game_rect, 768.0, y0 + h)],
            Stroke::new((2.0 * s).max(1.0), self.tint_rgb(COL_WHITE)),
        );

        let left_specs: [(&str, f32, f64, bool, bool, Option<(u8, u8, u8)>); 6] = [
            ("FS", y0 + 14.0, bubble.front_shield / 255.0, true, false, None),
            ("AS", y0 + 42.0, bubble.aft_shield / 255.0, true, false, None),
            ("FU", y0 + 70.0, cmdr.fuel_tenths as f64 / 70.0, false, false, Some(COL_YELLOW)),
            ("CT", y0 + 98.0, bubble.cabin_temp / 255.0, false, true, None),
            ("LT", y0 + 126.0, bubble.laser_temp / 255.0, false, true, None),
            ("AL", y0 + 154.0, bubble.altitude / 255.0, true, false, None),
        ];

        for (label, gy, val, warn_low, warn_high, fixed_col) in left_specs {
            self.draw_text_hi(painter, game_rect, label, 16.0, gy - 2.0, COL_RED, false);
            let ratio = val.clamp(0.0, 1.0) as f32;
            let box_r = self.map_rect(game_rect, 64.0, gy, 176.0, 18.0);
            painter.rect_stroke(
                box_r,
                0.0,
                Stroke::new((1.0 * s).max(1.0), self.tint_rgb(COL_DARK_RED)),
                StrokeKind::Inside,
            );
            let fill_w = ratio * 172.0;
            if fill_w > 0.5 {
                let col = if let Some(fc) = fixed_col {
                    fc
                } else if warn_low && ratio < 0.28 {
                    COL_RED
                } else if warn_high && ratio > 0.75 {
                    COL_RED
                } else {
                    COL_YELLOW
                };
                let fill_r = self.map_rect(game_rect, 66.0, gy + 2.0, fill_w, 14.0);
                painter.rect_filled(fill_r, 0.0, self.tint_rgb(col));
            }
        }

        // 4 Missile Bays
        self.draw_text_hi(painter, game_rect, "M", 18.0, y0 + 182.0, COL_YELLOW, false);
        for m_idx in 0..4 {
            let mx = 64.0 + m_idx as f32 * 44.0;
            let my = y0 + 184.0;
            let br = self.map_rect(game_rect, mx, my, 36.0, 22.0);
            painter.rect_stroke(
                br,
                0.0,
                Stroke::new((1.0 * s).max(1.0), self.tint_rgb(COL_DARK_RED)),
                StrokeKind::Inside,
            );
            if m_idx < cmdr.missiles {
                let m_col = if m_idx == cmdr.missiles - 1 && bubble.missile_state == "LOCKED" {
                    COL_RED
                } else if m_idx == cmdr.missiles - 1 && bubble.missile_state == "SEEKING" {
                    COL_YELLOW
                } else {
                    COL_GREEN
                };
                let fr = self.map_rect(game_rect, mx + 2.0, my + 2.0, 32.0, 18.0);
                painter.rect_filled(fr, 0.0, self.tint_rgb(m_col));
            }
        }

        // Center: S / E / C indicators
        if bubble.ecm_timer > 0.0 {
            self.draw_text_hi(painter, game_rect, "E", 272.0, y0 + 14.0, COL_YELLOW, false);
        }
        if bubble.in_safe_zone() {
            self.draw_text_hi(painter, game_rect, "S", 272.0, y0 + 180.0, COL_GREEN, false);
        } else if bubble.docking_computer_on {
            self.draw_text_hi(painter, game_rect, "C", 272.0, y0 + 180.0, COL_YELLOW, false);
        }

        // 3D Compass
        let (comp_cx, comp_cy, comp_r) = (716.0, y0 + 44.0, 28.0);
        painter.circle_stroke(
            self.map_pt(game_rect, comp_cx, comp_cy),
            comp_r * s,
            Stroke::new((1.4 * s).max(1.0), self.tint_rgb(COL_WHITE)),
        );
        let tick_col = self.tint_rgb((100, 100, 100));
        painter.line_segment(
            [self.map_pt(game_rect, comp_cx - 4.0, comp_cy), self.map_pt(game_rect, comp_cx + 4.0, comp_cy)],
            Stroke::new((1.0 * s).max(1.0), tick_col),
        );
        painter.line_segment(
            [self.map_pt(game_rect, comp_cx, comp_cy - 4.0), self.map_pt(game_rect, comp_cx, comp_cy + 4.0)],
            Stroke::new((1.0 * s).max(1.0), tick_col),
        );

        let compass_target = bubble
            .get_station()
            .map(|st| st.pos)
            .unwrap_or(bubble.planet_pos);
        let t_norm = Self::normalize_safe(compass_target);
        let dot_x = comp_cx + (t_norm.0 as f32) * (comp_r - 6.0);
        let dot_y = comp_cy - (t_norm.1 as f32) * (comp_r - 6.0);
        let dot_pt = self.map_pt(game_rect, dot_x, dot_y);
        if t_norm.2 >= 0.0 {
            painter.circle_filled(dot_pt, 4.0 * s, self.tint_rgb(COL_YELLOW));
        } else {
            painter.circle_stroke(dot_pt, 5.0 * s, Stroke::new((2.0 * s).max(1.0), self.tint_rgb(COL_GREEN)));
        }

        // 3D Elliptical Radar Scanner
        let (sc_cx, sc_cy) = (512.0, y0 + 124.0);
        let (sc_rx, sc_ry) = (216.0, 76.0);
        let red_stroke = Stroke::new((1.4 * s).max(1.0), self.tint_rgb(COL_RED));
        let steps = 96;
        for i in 0..steps {
            let a0 = (i as f32) * std::f32::consts::TAU / (steps as f32);
            let a1 = ((i + 1) as f32) * std::f32::consts::TAU / (steps as f32);
            let p0 = self.map_pt(game_rect, sc_cx + sc_rx * a0.cos(), sc_cy + sc_ry * a0.sin());
            let p1 = self.map_pt(game_rect, sc_cx + sc_rx * a1.cos(), sc_cy + sc_ry * a1.sin());
            painter.line_segment([p0, p1], red_stroke);
        }

        // Exact FOV intersection lines (0.6^2 + 0.8^2 == 1.0)
        let (fov_sin, fov_cos) = (0.6, 0.8);
        painter.line_segment(
            [
                self.map_pt(game_rect, sc_cx, sc_cy),
                self.map_pt(game_rect, sc_cx - sc_rx * fov_sin, sc_cy - sc_ry * fov_cos),
            ],
            red_stroke,
        );
        painter.line_segment(
            [
                self.map_pt(game_rect, sc_cx, sc_cy),
                self.map_pt(game_rect, sc_cx + sc_rx * fov_sin, sc_cy - sc_ry * fov_cos),
            ],
            red_stroke,
        );
        painter.line_segment(
            [
                self.map_pt(game_rect, sc_cx - sc_rx, sc_cy),
                self.map_pt(game_rect, sc_cx + sc_rx, sc_cy),
            ],
            red_stroke,
        );

        let max_scan_range = 2800.0;
        for ship in &bubble.ships {
            let mut sx_norm = (ship.pos.0 / max_scan_range).clamp(-1.0, 1.0);
            let mut sz_norm = (ship.pos.2 / max_scan_range).clamp(-1.0, 1.0);
            let sy_norm = (ship.pos.1 / (max_scan_range * 0.6)).clamp(-1.0, 1.0);

            let mag_xz = sx_norm.hypot(sz_norm);
            if mag_xz > 0.95 {
                sx_norm = (sx_norm / mag_xz) * 0.95;
                sz_norm = (sz_norm / mag_xz) * 0.95;
            }

            let base_x = sc_cx + (sx_norm as f32) * (sc_rx - 16.0);
            let base_y = sc_cy - (sz_norm as f32) * (sc_ry - 12.0);
            let stalk_h = (sy_norm as f32) * 54.0;
            let head_y = (base_y - stalk_h).clamp(y0 + 12.0, y0 + h - 12.0);

            let col = if ship.role() == "station" {
                self.tint_rgb(COL_GREEN)
            } else if ship.role() == "missile" {
                self.tint_rgb(COL_RED)
            } else if ship.hostile {
                self.tint_rgb(COL_YELLOW)
            } else {
                self.tint_rgb(COL_WHITE)
            };

            painter.line_segment(
                [self.map_pt(game_rect, base_x, base_y), self.map_pt(game_rect, base_x, head_y)],
                Stroke::new((1.5 * s).max(1.0), col),
            );
            painter.rect_filled(self.map_rect(game_rect, base_x - 1.5, base_y - 1.5, 3.0, 3.0), 0.0, col);

            if ship.role() == "station" {
                let pts = vec![
                    self.map_pt(game_rect, base_x, head_y - 6.0),
                    self.map_pt(game_rect, base_x + 6.0, head_y),
                    self.map_pt(game_rect, base_x, head_y + 6.0),
                    self.map_pt(game_rect, base_x - 6.0, head_y),
                ];
                painter.add(Shape::convex_polygon(pts, col, Stroke::NONE));
            } else {
                painter.rect_filled(self.map_rect(game_rect, base_x - 3.5, head_y - 2.5, 7.0, 5.0), 0.0, col);
            }
        }

        // Right Gauges: SP, RL, DC, Energy Banks 1..4
        self.draw_text_hi(painter, game_rect, "SP", 780.0, y0 + 14.0, COL_RED, false);
        painter.rect_stroke(
            self.map_rect(game_rect, 830.0, y0 + 16.0, 170.0, 18.0),
            0.0,
            Stroke::new((1.0 * s).max(1.0), self.tint_rgb(COL_DARK_RED)),
            StrokeKind::Inside,
        );
        let sp_ratio = (bubble.speed / SpaceBubble::MAX_SPEED).clamp(0.0, 1.0) as f32;
        if sp_ratio * 166.0 > 0.5 {
            painter.rect_filled(
                self.map_rect(game_rect, 832.0, y0 + 18.0, sp_ratio * 166.0, 14.0),
                0.0,
                self.tint_rgb(COL_YELLOW),
            );
        }

        // RL
        self.draw_text_hi(painter, game_rect, "RL", 780.0, y0 + 42.0, COL_RED, false);
        painter.line_segment(
            [self.map_pt(game_rect, 830.0, y0 + 53.0), self.map_pt(game_rect, 1000.0, y0 + 53.0)],
            Stroke::new((2.0 * s).max(1.0), self.tint_rgb(COL_DARK_RED)),
        );
        painter.line_segment(
            [self.map_pt(game_rect, 915.0, y0 + 46.0), self.map_pt(game_rect, 915.0, y0 + 60.0)],
            Stroke::new((2.0 * s).max(1.0), self.tint_rgb(COL_DARK_RED)),
        );
        let rl_x = 915.0 + (bubble.roll_rate.clamp(-1.0, 1.0) as f32) * 78.0;
        painter.line_segment(
            [self.map_pt(game_rect, rl_x, y0 + 45.0), self.map_pt(game_rect, rl_x, y0 + 61.0)],
            Stroke::new((3.0 * s).max(1.5), self.tint_rgb(COL_YELLOW)),
        );

        // DC
        self.draw_text_hi(painter, game_rect, "DC", 780.0, y0 + 70.0, COL_RED, false);
        painter.line_segment(
            [self.map_pt(game_rect, 830.0, y0 + 81.0), self.map_pt(game_rect, 1000.0, y0 + 81.0)],
            Stroke::new((2.0 * s).max(1.0), self.tint_rgb(COL_DARK_RED)),
        );
        painter.line_segment(
            [self.map_pt(game_rect, 915.0, y0 + 74.0), self.map_pt(game_rect, 915.0, y0 + 88.0)],
            Stroke::new((2.0 * s).max(1.0), self.tint_rgb(COL_DARK_RED)),
        );
        let dc_x = 915.0 + (bubble.pitch_rate.clamp(-1.0, 1.0) as f32) * 78.0;
        painter.line_segment(
            [self.map_pt(game_rect, dc_x, y0 + 73.0), self.map_pt(game_rect, dc_x, y0 + 89.0)],
            Stroke::new((3.0 * s).max(1.5), self.tint_rgb(COL_YELLOW)),
        );

        // 4 Energy Banks
        for bank_idx in 0..4 {
            let bank_num = bank_idx + 1;
            let by = y0 + 104.0 + bank_idx as f32 * 28.0;
            let threshold_low = (3 - bank_idx) as f64 * 64.0;
            let fill = ((bubble.energy - threshold_low) / 64.0).clamp(0.0, 1.0) as f32;
            self.draw_text_hi(painter, game_rect, &bank_num.to_string(), 784.0, by + 1.0, COL_RED, false);
            painter.rect_stroke(
                self.map_rect(game_rect, 830.0, by, 170.0, 20.0),
                0.0,
                Stroke::new((1.0 * s).max(1.0), self.tint_rgb(COL_DARK_RED)),
                StrokeKind::Inside,
            );
            if fill * 166.0 > 0.5 {
                let col = if bank_idx < 3 || fill > 0.35 {
                    COL_YELLOW
                } else {
                    COL_RED
                };
                painter.rect_filled(
                    self.map_rect(game_rect, 832.0, by + 2.0, fill * 166.0, 16.0),
                    0.0,
                    self.tint_rgb(col),
                );
            }
        }
    }

    fn normalize_safe(v: Vec3) -> Vec3 {
        let mag = (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).sqrt();
        if mag < 1e-6 {
            (0.0, 0.0, 1.0)
        } else {
            (v.0 / mag, v.1 / mag, v.2 / mag)
        }
    }

    // ------------------------------------------------------------------
    // MENU SCREENS
    // ------------------------------------------------------------------
    pub fn render_title_screen(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        blueprint: &ShipBlueprint,
        ship_pos: Vec3,
        ship_orient: Orientation,
        controller_name: &str,
        banner_msg: &str,
    ) {
        self.clear_viewport(painter, game_rect);
        self.draw_text_dual(painter, game_rect, "--- E L I T E ---", 128, 5, COL_YELLOW, true);
        self.draw_line_dual(painter, game_rect, 1.0, 15.0, 254.0, 15.0, COL_WHITE);

        if self.hires_mode {
            let s = game_rect.width() / Self::HI_W;
            let clip_r = self.map_rect(game_rect, 4.0, 64.0, Self::HI_VIEW_W - 8.0, 480.0);
            let vp = painter.with_clip_rect(clip_r);
            let segments = project_ship_edges(
                blueprint,
                ship_pos,
                ship_orient,
                512.0,
                512.0,
                360.0,
                self.backface_culling,
            );
            let white = self.tint_rgb(COL_WHITE);
            for (x0, y0, x1, y1) in segments {
                let p0 = self.map_pt(game_rect, x0 as f32, y0 as f32);
                let p1 = self.map_pt(game_rect, x1 as f32, y1 as f32);
                vp.line_segment([p0, p1], Stroke::new((1.5 * s).max(1.0), white));
            }
        } else {
            self.fb.set_clip(Some((1, 16, Self::LOGICAL_W - 2, Self::VIEW_H - 18)));
            let segments = project_ship_edges(
                blueprint,
                ship_pos,
                ship_orient,
                128.0,
                128.0,
                90.0,
                self.backface_culling,
            );
            for (x0, y0, x1, y1) in segments {
                self.fb.draw_line(x0 as i32, y0 as i32, x1 as i32, y1 as i32, COL_WHITE);
            }
            self.fb.set_clip(None);
        }

        self.draw_text_dual(painter, game_rect, &blueprint.name.to_uppercase(), 128, 138, COL_GREEN, true);
        self.draw_text_dual(painter, game_rect, "ACORNSOFT 1984 BELL & BRABEN", 128, 150, COL_WHITE, true);
        if !controller_name.is_empty() {
            if controller_name.to_lowercase().contains("xbox") {
                self.draw_text_dual(painter, game_rect, "XBOX CONTROLLER READY - PRESS A", 128, 162, COL_YELLOW, true);
            } else {
                self.draw_text_dual(painter, game_rect, "PS5 CONTROLLER READY - PRESS X", 128, 162, COL_YELLOW, true);
            }
        } else {
            self.draw_text_dual(painter, game_rect, "PRESS SPACE/FIRE OR Y TO LOAD", 128, 162, COL_YELLOW, true);
        }
        if !banner_msg.is_empty() {
            self.draw_text_dual(painter, game_rect, banner_msg, 128, 176, COL_YELLOW, true);
        } else {
            let mode_tag = if self.hires_mode { "F12: BBC" } else { "F12: HI-RES" };
            let line = format!("TAB: LAB  F10: LOAD  {}", mode_tag);
            self.draw_text_dual(painter, game_rect, &line, 128, 176, COL_CYAN, true);
        }
    }

    pub fn render_commander_status(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        cmdr: &Commander,
        system: &PlanetarySystem,
        target_sys: &PlanetarySystem,
        condition: &str,
    ) {
        self.draw_menu_header(painter, game_rect, &format!("COMMANDER {}", cmdr.name));
        let mut y = 20;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Present System  : {}", Self::cap_str(&system.name)),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 10;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Hyperspace Syst : {}", Self::cap_str(&target_sys.name)),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 10;
        let cond_col = if condition == "DOCKED" || condition == "GREEN" {
            COL_GREEN
        } else if condition == "YELLOW" {
            COL_YELLOW
        } else {
            COL_RED
        };
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Condition       : {}", Self::cap_str(condition)),
            6,
            y,
            cond_col,
            false,
        );
        y += 10;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Fuel            : {:.1} Light Years", cmdr.fuel_tenths as f64 / 10.0),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 10;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Cash            : {} Cr", cmdr.format_credits()),
            6,
            y,
            COL_YELLOW,
            false,
        );
        y += 10;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Legal Status    : {}", cmdr.legal_string()),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 10;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Rating          : {}", cmdr.rating_string()),
            6,
            y,
            COL_GREEN,
            false,
        );
        y += 13;

        self.draw_text_dual(painter, game_rect, "EQUIPMENT:", 6, y, COL_YELLOW, false);
        y += 10;

        let mut eq_lines = Vec::new();
        for view in ["FRONT", "REAR", "LEFT", "RIGHT"] {
            let ltype = cmdr.get_laser(view);
            if ltype != "NONE" {
                eq_lines.push(format!(
                    "{} {} Laser",
                    Self::cap_str(view),
                    laser_display_name(ltype)
                ));
            }
        }
        if cmdr.large_cargo_bay {
            eq_lines.push("Large Cargo Bay".to_string());
        }
        if cmdr.ecm_system {
            eq_lines.push("E.C.M. System".to_string());
        }
        if cmdr.fuel_scoops {
            eq_lines.push("Fuel Scoops".to_string());
        }
        if cmdr.escape_capsule {
            eq_lines.push("Escape Capsule".to_string());
        }
        if cmdr.energy_bomb {
            eq_lines.push("Energy Bomb".to_string());
        }
        if cmdr.naval_energy_unit {
            eq_lines.push("Naval Energy Unit".to_string());
        } else if cmdr.extra_energy_unit {
            eq_lines.push("Extra Energy Unit".to_string());
        }
        if cmdr.docking_computer {
            eq_lines.push("Docking Computers".to_string());
        }
        if cmdr.galactic_hyperdrive {
            eq_lines.push("Galactic Hyperdrive".to_string());
        }

        for line in eq_lines.iter().take(7) {
            self.draw_text_dual(painter, game_rect, &format!(" - {}", line), 8, y, COL_WHITE, false);
            y += 9;
        }
    }

    pub fn render_system_data(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        system: &PlanetarySystem,
    ) {
        self.draw_menu_header(painter, game_rect, &format!("DATA ON {}", system.name));
        let mut y = 22;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Economy   : {}", system.economy_name()),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 12;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Government: {}", system.government_name()),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 12;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Tech.Level: {}", system.display_tech_level()),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 12;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Population: {:.1} Billion", system.population as f64 / 10.0),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 12;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("          ({})", system.species),
            6,
            y,
            COL_YELLOW,
            false,
        );
        y += 12;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Gross Prod: {} M CR", system.productivity),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 12;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Av.Radius : {} km", system.radius),
            6,
            y,
            COL_WHITE,
            false,
        );
        y += 16;

        self.draw_wrapped_dual(painter, game_rect, &system.description, 6, y, 30, COL_GREEN, 10);
    }

    #[allow(clippy::too_many_arguments)]
    pub fn render_market_screen(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        system: &PlanetarySystem,
        cmdr: &Commander,
        mode: &str,
        selected_idx: usize,
        quantities: &[i32],
    ) {
        let title = if self.hires_mode {
            match mode {
                "BUY" => format!(
                    "BUY CARGO (CASH: {} Cr  FREE: {}t)",
                    cmdr.format_credits(),
                    cmdr.cargo_tonnes_free()
                ),
                "SELL" => format!(
                    "SELL CARGO (CASH: {} Cr  FREE: {}t)",
                    cmdr.format_credits(),
                    cmdr.cargo_tonnes_free()
                ),
                _ => format!("{} MARKET PRICES", system.name),
            }
        } else {
            match mode {
                "BUY" => format!("BUY CARGO ({} Cr)", cmdr.format_credits()),
                "SELL" => format!("SELL CARGO (FREE: {}t)", cmdr.cargo_tonnes_free()),
                _ => format!("{} MARKET PRICES", system.name),
            }
        };

        self.draw_menu_header(painter, game_rect, &title);
        self.draw_text_dual(
            painter,
            game_rect,
            "COMMODITY     PRICE  AVAIL HOLD",
            4,
            17,
            COL_YELLOW,
            false,
        );

        let (prices, _) = generate_market(system, cmdr.market_fluct);
        let mut y = 27;
        for (idx, item) in COMMODITIES.iter().enumerate() {
            let is_sel = (mode == "BUY" || mode == "SELL") && (idx == selected_idx);
            let row_col = if is_sel { COL_GREEN } else { COL_WHITE };
            if is_sel {
                self.draw_rect_dual(painter, game_rect, 2, y - 1, 252, 9, (35, 35, 35), true);
            }

            let p_str = format!("{:5.1}", prices[idx] as f64 / 10.0);
            let q_str = if quantities[idx] > 0 {
                format!("{:2}{:<2}", quantities[idx], item.unit_str())
            } else {
                "  - ".to_string()
            };
            let h_str = if cmdr.cargo[idx] > 0 {
                format!("{:2}{}", cmdr.cargo[idx], item.unit_str())
            } else {
                " -".to_string()
            };
            let prefix = if is_sel { ">" } else { " " };
            let line = format!("{}{:<12}{}  {}  {}", prefix, item.name, p_str, q_str, h_str);
            let truncated: String = line.chars().take(31).collect();
            self.draw_text_dual(painter, game_rect, &truncated, 3, y, row_col, false);
            y += 9;
        }

        if mode == "BUY" || mode == "SELL" {
            let action_hint = if mode == "BUY" {
                "X/RET/RIGHT: BUY 1  LEFT: SELL"
            } else {
                "X/RET: SELL ALL  LEFT: SELL 1"
            };
            self.draw_text_dual(painter, game_rect, action_hint, 128, 182, COL_YELLOW, true);
        }
    }

    pub fn render_inventory(&mut self, painter: &egui::Painter, game_rect: Rect, cmdr: &Commander) {
        self.draw_menu_header(painter, game_rect, "INVENTORY");
        let mut y = 22;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Fuel : {:.1} Light Years", cmdr.fuel_tenths as f64 / 10.0),
            8,
            y,
            COL_WHITE,
            false,
        );
        y += 11;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Cash : {} Cr", cmdr.format_credits()),
            8,
            y,
            COL_YELLOW,
            false,
        );
        y += 14;
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("Cargo Bay ({}/{}t used):", cmdr.cargo_tonnes_used(), cmdr.cargo_capacity),
            8,
            y,
            COL_GREEN,
            false,
        );
        y += 12;

        let mut any_cargo = false;
        for (idx, &qty) in cmdr.cargo.iter().enumerate() {
            if qty > 0 {
                any_cargo = true;
                let good = &COMMODITIES[idx];
                self.draw_text_dual(
                    painter,
                    game_rect,
                    &format!(" {:<15} {:3} {}", good.name, qty, good.unit_str()),
                    10,
                    y,
                    COL_WHITE,
                    false,
                );
                y += 10;
            }
        }
        if !any_cargo {
            self.draw_text_dual(painter, game_rect, " None", 10, y, COL_WHITE, false);
        }
    }

    pub fn render_equip_ship(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        system: &PlanetarySystem,
        cmdr: &Commander,
        selected_idx: usize,
        laser_mount_prompt: Option<&str>,
    ) {
        self.draw_menu_header(
            painter,
            game_rect,
            &format!("EQUIP SHIP (CASH: {} Cr)", cmdr.format_credits()),
        );
        let avail_items: Vec<_> = EQUIPMENT_CATALOG
            .iter()
            .filter(|item| {
                item.tech_level <= system.display_tech_level()
                    || item.key == "FUEL"
                    || item.key == "MISSILE"
            })
            .collect();

        let mut y = 20;
        for (idx, item) in avail_items.iter().enumerate() {
            let is_sel = idx == selected_idx;
            if is_sel {
                self.draw_rect_dual(painter, game_rect, 2, y - 1, 252, 10, (35, 35, 35), true);
            }
            let col = if is_sel { COL_GREEN } else { COL_WHITE };
            let (label, cost_str) = if item.key == "FUEL" {
                let needed = (cmdr.max_fuel_tenths - cmdr.fuel_tenths).max(0);
                (
                    format!("Fuel (+{:.1} LY)", needed as f64 / 10.0),
                    format!("{:6.1}", (needed * item.price) as f64 / 10.0),
                )
            } else {
                (item.name.to_string(), format!("{:6.1}", item.price as f64 / 10.0))
            };
            let prefix = if is_sel { ">" } else { " " };
            self.draw_text_dual(
                painter,
                game_rect,
                &format!("{}{:<21}{} Cr", prefix, label, cost_str),
                4,
                y,
                col,
                false,
            );
            y += 11;
        }

        if let Some(prompt) = laser_mount_prompt {
            self.draw_rect_dual(painter, game_rect, 14, 148, 228, 36, COL_BLACK, true);
            self.draw_rect_dual(painter, game_rect, 14, 148, 228, 36, COL_YELLOW, false);
            self.draw_text_dual(
                painter,
                game_rect,
                &format!("MOUNT {}:", prompt),
                128,
                154,
                COL_YELLOW,
                true,
            );
            self.draw_text_dual(
                painter,
                game_rect,
                "D-PAD / 1:FR 2:RR 3:LF 4:RT",
                128,
                168,
                COL_WHITE,
                true,
            );
        } else {
            self.draw_text_dual(
                painter,
                game_rect,
                "UP/DN: SELECT  X/RETURN: FIT",
                128,
                181,
                COL_YELLOW,
                true,
            );
        }
    }

    pub fn render_short_range_chart(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        galaxy: &[PlanetarySystem],
        cmdr: &Commander,
        cursor_x: f64,
        cursor_y: f64,
    ) {
        self.draw_menu_header(painter, game_rect, "SHORT RANGE CHART");
        let curr = &galaxy[cmdr.curr_system];
        let target = &galaxy[cmdr.target_system];

        let (cx_center, cy_center) = (128.0_f32, 94.0_f32);
        let (scale_x, scale_y) = (3.2_f32, 1.6_f32);

        if !self.hires_mode {
            self.fb.set_clip(Some((2, 16, 252, 156)));
        }

        let fuel_px = (cmdr.fuel_tenths as f32 / 4.0) * scale_x;
        if fuel_px > 2.0 {
            self.draw_circle_dual(painter, game_rect, cx_center, cy_center, fuel_px, COL_GREEN, false);
        }

        for sys_obj in galaxy {
            let dx = sys_obj.x as i32 - curr.x as i32;
            let dy = sys_obj.y as i32 - curr.y as i32;
            if dx.abs() <= 38 && dy.abs() <= 46 {
                let sx = cx_center + (dx as f32) * scale_x;
                let sy = cy_center + (dy as f32) * scale_y;
                let dot_r = if sys_obj.economy <= 2 { 2.0 } else { 1.0 };
                self.draw_circle_dual(painter, game_rect, sx, sy, dot_r, COL_YELLOW, true);
                self.draw_text_dual(
                    painter,
                    game_rect,
                    &Self::cap_str(&sys_obj.name),
                    sx as i32 + 4,
                    sy as i32 - 4,
                    COL_WHITE,
                    false,
                );
            }
        }

        self.draw_line_dual(painter, game_rect, cx_center - 5.0, cy_center, cx_center + 5.0, cy_center, COL_RED);
        self.draw_line_dual(painter, game_rect, cx_center, cy_center - 5.0, cx_center, cy_center + 5.0, COL_RED);

        let tx = cx_center + ((cursor_x - curr.x as f64) as f32) * scale_x;
        let ty = cy_center + ((cursor_y - curr.y as f64) as f32) * scale_y;
        self.draw_line_dual(painter, game_rect, tx - 7.0, ty, tx + 7.0, ty, COL_WHITE);
        self.draw_line_dual(painter, game_rect, tx, ty - 7.0, tx, ty + 7.0, COL_WHITE);

        if !self.hires_mode {
            self.fb.set_clip(None);
        }

        let dist = distance_between(curr, target);
        self.draw_line_dual(painter, game_rect, 1.0, 173.0, 254.0, 173.0, COL_WHITE);
        self.draw_text_dual(
            painter,
            game_rect,
            &format!("{}  Distance: {:.1} LY", Self::cap_str(&target.name), dist as f64 / 10.0),
            8,
            178,
            COL_YELLOW,
            false,
        );
    }

    pub fn render_long_range_chart(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        galaxy: &[PlanetarySystem],
        cmdr: &Commander,
        cursor_x: f64,
        cursor_y: f64,
        search_query: &str,
    ) {
        self.draw_menu_header(painter, game_rect, &format!("GALACTIC CHART {}", cmdr.galaxy_num));
        let curr = &galaxy[cmdr.curr_system];
        let target = &galaxy[cmdr.target_system];

        let chart_y0 = 18;
        for sys_obj in galaxy {
            let sx = sys_obj.x as i32;
            let sy = chart_y0 + (sys_obj.y as i32 / 2);
            if self.hires_mode {
                let r = self.map_rect(game_rect, sx as f32 * 4.0, sy as f32 * 4.0, 2.5, 2.5);
                painter.rect_filled(r, 0.0, self.tint_rgb(COL_WHITE));
            } else {
                self.fb.set_at(sx, sy, COL_WHITE);
            }
        }

        let curr_sx = curr.x as f32;
        let curr_sy = (chart_y0 + (curr.y as i32 / 2)) as f32;
        let fuel_r = cmdr.fuel_tenths as f32 / 4.0;
        if fuel_r > 1.0 {
            self.draw_circle_dual(painter, game_rect, curr_sx, curr_sy, fuel_r, COL_GREEN, false);
        }

        let tx = cursor_x.clamp(2.0, 253.0) as f32;
        let ty = chart_y0 as f32 + (cursor_y / 2.0).clamp(0.0, 127.0) as f32;
        self.draw_line_dual(painter, game_rect, tx - 5.0, ty, tx + 5.0, ty, COL_YELLOW);
        self.draw_line_dual(painter, game_rect, tx, ty - 5.0, tx, ty + 5.0, COL_YELLOW);

        self.draw_line_dual(painter, game_rect, 1.0, 150.0, 254.0, 150.0, COL_WHITE);
        let dist = distance_between(curr, target);
        self.draw_text_dual(
            painter,
            game_rect,
            &format!(
                "{} ({:.1} LY) TL:{}",
                Self::cap_str(&target.name),
                dist as f64 / 10.0,
                target.display_tech_level()
            ),
            6,
            155,
            COL_YELLOW,
            false,
        );
        if !search_query.is_empty() {
            self.draw_text_dual(
                painter,
                game_rect,
                &format!("FIND PLANET: {}_", search_query),
                6,
                170,
                COL_GREEN,
                false,
            );
        } else {
            self.draw_text_dual(
                painter,
                game_rect,
                "STICK/ARROWS: MOVE  O: FIND",
                6,
                170,
                COL_WHITE,
                false,
            );
        }
    }

    pub fn render_save_load_menu(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        saves: &[String],
        selected_idx: usize,
        status_msg: &str,
    ) {
        self.draw_menu_header(painter, game_rect, "COMMANDER DISC CATALOGUE");
        let mut y = 22;
        self.draw_text_dual(
            painter,
            game_rect,
            "SELECT COMMANDER TO LOAD/SAVE:",
            8,
            y,
            COL_YELLOW,
            false,
        );
        y += 14;

        for (idx, fname) in saves.iter().enumerate() {
            let is_sel = idx == selected_idx;
            if is_sel {
                self.draw_rect_dual(painter, game_rect, 4, y - 1, 248, 11, (35, 35, 35), true);
            }
            let col = if is_sel { COL_GREEN } else { COL_WHITE };
            let prefix = if is_sel { "> " } else { "  " };
            self.draw_text_dual(painter, game_rect, &format!("{}{}", prefix, fname), 8, y, col, false);
            y += 12;
        }

        self.draw_text_dual(
            painter,
            game_rect,
            "X/RETURN: LOAD   S: SAVE CURRENT",
            128,
            160,
            COL_YELLOW,
            true,
        );
        self.draw_text_dual(
            painter,
            game_rect,
            "N: RESET NEW JAMESON AT LAVE",
            128,
            172,
            COL_WHITE,
            true,
        );
        if !status_msg.is_empty() {
            self.draw_text_dual(painter, game_rect, status_msg, 128, 182, COL_GREEN, true);
        }
    }

    pub fn render_lab_overlay(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        selected_idx: usize,
        ship_code: &str,
        ship_orient: Orientation,
        fps_mode: &str,
        controller_name: &str,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) {
        self.draw_menu_header(painter, game_rect, "BBC ELITE EXPERIMENT LAB");
        let bp = &blueprints[ship_code];

        if self.hires_mode {
            let s = game_rect.width() / Self::HI_W;
            let clip_r = self.map_rect(game_rect, 480.0, 70.0, 520.0, 500.0);
            let vp = painter.with_clip_rect(clip_r);
            let segments = project_ship_edges(
                bp,
                (48.0, 12.0, (bp.size_radius * 2.2).max(190.0)),
                ship_orient,
                512.0,
                185.0 * 4.0,
                78.0 * 4.0,
                self.backface_culling,
            );
            let white = self.tint_rgb(COL_WHITE);
            for (x0, y0, x1, y1) in segments {
                let p0 = self.map_pt(game_rect, x0 as f32, y0 as f32);
                let p1 = self.map_pt(game_rect, x1 as f32, y1 as f32);
                vp.line_segment([p0, p1], Stroke::new((1.5 * s).max(1.0), white));
            }
        } else {
            let segments = project_ship_edges(
                bp,
                (48.0, 12.0, (bp.size_radius * 2.2).max(190.0)),
                ship_orient,
                128.0,
                185.0,
                78.0,
                self.backface_culling,
            );
            for (x0, y0, x1, y1) in segments {
                self.fb.draw_line(x0 as i32, y0 as i32, x1 as i32, y1 as i32, COL_WHITE);
            }
        }

        let options = [
            format!("1. Ship: {}", bp.name),
            "2. Spawn Ship Ahead".to_string(),
            "3. +5000 Cr & Full Kit".to_string(),
            "4. Refill Fuel/Shields".to_string(),
            format!("5. Hidden-Line: {}", if self.backface_culling { "ON" } else { "OFF" }),
            format!("6. Timing: {}", fps_mode),
            format!("7. Monitor: {}", self.phosphor_mode),
            format!(
                "8. Graphics: {}",
                if self.hires_mode {
                    "HI-RES VECTOR (F12)"
                } else {
                    "BBC 1984 (F12)"
                }
            ),
            "9. Jump to Witchspace".to_string(),
            "0. Dock Immediately".to_string(),
        ];

        let mut y = 20;
        for (idx, text) in options.iter().enumerate() {
            let is_sel = idx == selected_idx;
            let col = if is_sel {
                COL_GREEN
            } else if idx == 0 {
                COL_YELLOW
            } else {
                COL_WHITE
            };
            let prefix = if is_sel { ">" } else { " " };
            let truncated: String = text.chars().take(24).collect();
            self.draw_text_dual(painter, game_rect, &format!("{}{}", prefix, truncated), 4, y, col, false);
            y += 12;
        }

        self.draw_line_dual(painter, game_rect, 1.0, 146.0, 254.0, 146.0, COL_WHITE);
        self.draw_text_dual(
            painter,
            game_rect,
            &format!(
                "V:{} E:{} F:{} SPD:{}",
                bp.vertices.len(),
                bp.edges.len(),
                bp.faces.len(),
                bp.max_speed as i32
            ),
            6,
            151,
            COL_GREEN,
            false,
        );
        let pad_txt = if !controller_name.is_empty() {
            let short: String = controller_name.chars().take(22).collect();
            format!("PAD: {}", short)
        } else {
            "PAD: CONNECT PS5/XBOX PAD".to_string()
        };
        self.draw_text_dual(painter, game_rect, &pad_txt, 6, 164, COL_YELLOW, false);
        self.draw_text_dual(painter, game_rect, "L/R: CHANGE SHIP  X/RET: APPLY", 6, 177, COL_WHITE, false);
    }

    pub fn render_mission_briefing(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        title: &str,
        lines: &[String],
        ship_bp: Option<&ShipBlueprint>,
        ship_orient: Orientation,
    ) {
        self.draw_menu_header(painter, game_rect, title);
        if let Some(bp) = ship_bp {
            if self.hires_mode {
                let s = game_rect.width() / Self::HI_W;
                let segments = project_ship_edges(
                    bp,
                    (0.0, 26.0, 210.0),
                    ship_orient,
                    512.0,
                    512.0,
                    248.0,
                    self.backface_culling,
                );
                let white = self.tint_rgb(COL_WHITE);
                for (x0, y0, x1, y1) in segments {
                    let p0 = self.map_pt(game_rect, x0 as f32, y0 as f32);
                    let p1 = self.map_pt(game_rect, x1 as f32, y1 as f32);
                    painter.line_segment([p0, p1], Stroke::new((1.5 * s).max(1.0), white));
                }
            } else {
                let segments = project_ship_edges(
                    bp,
                    (0.0, 26.0, 210.0),
                    ship_orient,
                    128.0,
                    128.0,
                    62.0,
                    self.backface_culling,
                );
                for (x0, y0, x1, y1) in segments {
                    self.fb.draw_line(x0 as i32, y0 as i32, x1 as i32, y1 as i32, COL_WHITE);
                }
            }
        }

        let mut y = if ship_bp.is_some() { 96 } else { 26 };
        for line in lines {
            y = self.draw_wrapped_dual(painter, game_rect, line, 6, y, 30, COL_YELLOW, 10) + 2;
        }
        self.draw_text_dual(
            painter,
            game_rect,
            "PRESS SPACE OR X TO CONTINUE",
            128,
            180,
            COL_GREEN,
            true,
        );
    }

    pub fn render_in_flight_banner(
        &mut self,
        painter: &egui::Painter,
        game_rect: Rect,
        message: &str,
    ) {
        if message.is_empty() {
            return;
        }
        self.draw_text_dual(painter, game_rect, message, 128, 174, COL_YELLOW, true);
    }

    /// Presents the 256x248 BBC framebuffer (with optional CRT scanlines and phosphor tint)
    /// into `game_rect` when in BBC 1984 Mode.
    pub fn present_bbc_framebuffer(
        &mut self,
        ctx: &egui::Context,
        painter: &egui::Painter,
        game_rect: Rect,
    ) {
        if self.hires_mode {
            return;
        }
        let w = (Self::LOGICAL_W * 4) as usize;
        let h = (Self::LOGICAL_H * 4) as usize;
        let mut pixels = vec![Color32::BLACK; w * h];

        let scanline_col = Color32::from_rgb(12, 12, 12);
        for ly in 0..Self::LOGICAL_H as usize {
            for lx in 0..Self::LOGICAL_W as usize {
                let raw = self.fb.pixels[ly * Self::LOGICAL_W as usize + lx];
                let c32 = self.tint_rgb(raw);
                let base_y = ly * 4;
                let base_x = lx * 4;
                for dy in 0..4 {
                    let row_col = if self.scanlines_enabled && dy == 0 {
                        scanline_col
                    } else {
                        c32
                    };
                    let row_off = (base_y + dy) * w + base_x;
                    pixels[row_off] = row_col;
                    pixels[row_off + 1] = row_col;
                    pixels[row_off + 2] = row_col;
                    pixels[row_off + 3] = row_col;
                }
            }
        }

        let img = ColorImage {
            size: [w, h],
            source_size: egui::vec2(w as f32, h as f32),
            pixels,
        };

        if let Some(tex) = &mut self.bbc_texture {
            tex.set(img, TextureOptions::LINEAR);
        } else {
            self.bbc_texture = Some(ctx.load_texture("bbc_fb", img, TextureOptions::LINEAR));
        }

        if let Some(tex) = &self.bbc_texture {
            painter.image(
                tex.id(),
                game_rect,
                Rect::from_min_max(Pos2::ZERO, Pos2::new(1.0, 1.0)),
                Color32::WHITE,
            );
        }
    }

    fn cap_str(s: &str) -> String {
        let mut c = s.chars();
        match c.next() {
            None => String::new(),
            Some(f) => f.to_uppercase().collect::<String>() + &c.as_str().to_lowercase(),
        }
    }
}
