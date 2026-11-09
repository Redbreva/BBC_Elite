//! Main Game Loop & State Controller for Acornsoft BBC Model B Disc Elite (1984).

use crate::commander::{
    ensure_default_saves, Commander, EQUIPMENT_CATALOG, VIEW_MOUNTS,
};
use crate::controller::InputController;
use crate::flight::SpaceBubble;
use crate::galaxy::{
    build_galaxy, distance_between, generate_market, PlanetarySystem, COMMODITIES,
};
use crate::key_strip::FunctionKeyStrip;
use crate::math3d::Orientation;
use crate::renderer::BBCRenderer;
use crate::ships_data::{create_blueprints, ShipBlueprint, ALL_SHIP_KEYS, TITLE_PARADE_SHIPS};
use crate::sound::BBCSoundSystem;
use eframe::egui::{self, Color32, CursorIcon, Event, Key, Pos2, Rect, Ui};
use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::time::{Duration, Instant};

pub struct EliteGame {
    pub saves_dir: PathBuf,
    pub save_files: Vec<String>,
    pub blueprints: HashMap<&'static str, ShipBlueprint>,

    pub show_key_strip: bool,
    pub hover_strip_btn: Option<usize>,

    pub renderer: BBCRenderer,
    pub sound: BBCSoundSystem,
    pub input: InputController,

    pub cmdr: Commander,
    pub galaxy: Vec<PlanetarySystem>,
    pub docked: bool,
    pub bubble: SpaceBubble,
    pub market_quantities: Vec<i32>,

    pub screen_mode: String,
    pub view_dir: String,

    pub title_ship_idx: usize,
    pub title_ship_orient: Orientation,
    pub title_ship_z: f64,
    pub title_timer: f64,

    pub menu_cursor: usize,
    pub pending_laser_key: Option<String>,
    pub chart_cursor_x: f64,
    pub chart_cursor_y: f64,
    pub chart_search_active: bool,
    pub chart_search_text: String,
    pub save_status_msg: String,

    pub firing_laser_frames: i32,
    pub laser_cooldown: f64,
    pub banner_message: String,
    pub banner_timer: f64,
    pub hyperspace_timer: f64,
    pub hyperspace_galactic: bool,
    pub hyperspace_rings: Vec<(f64, f64, f64)>,

    pub mission_title: String,
    pub mission_lines: Vec<String>,
    pub mission_ship_code: Option<&'static str>,

    pub lab_ship_idx: usize,
    pub lab_cursor: usize,
    pub lab_orient: Orientation,
    pub authentic_bbc_fps: bool,

    last_frame_instant: Instant,
    rng: fastrand::Rng,
}

impl EliteGame {
    pub fn new(base_dir: PathBuf) -> Self {
        let saves_dir = base_dir
            .parent()
            .map(|p| p.join("saves"))
            .unwrap_or_else(|| base_dir.join("saves"));
        let save_files = ensure_default_saves(&saves_dir);
        let blueprints = create_blueprints();

        let cmdr = Commander::default();
        let galaxy = build_galaxy(cmdr.galaxy_num);
        let curr_sys = galaxy[cmdr.curr_system].clone();
        let (_, market_quantities) = generate_market(&curr_sys, cmdr.market_fluct);
        let bubble = SpaceBubble::new(&cmdr, curr_sys.clone(), false, &blueprints);

        Self {
            saves_dir,
            save_files,
            blueprints,
            show_key_strip: true,
            hover_strip_btn: None,
            renderer: BBCRenderer::new(),
            sound: BBCSoundSystem::new(true),
            input: InputController::new(),
            cmdr,
            galaxy,
            docked: true,
            bubble,
            market_quantities,
            screen_mode: "TITLE".to_string(),
            view_dir: "FRONT".to_string(),
            title_ship_idx: 0,
            title_ship_orient: Orientation::default(),
            title_ship_z: 420.0,
            title_timer: 0.0,
            menu_cursor: 0,
            pending_laser_key: None,
            chart_cursor_x: curr_sys.x as f64,
            chart_cursor_y: curr_sys.y as f64,
            chart_search_active: false,
            chart_search_text: String::new(),
            save_status_msg: String::new(),
            firing_laser_frames: 0,
            laser_cooldown: 0.0,
            banner_message: String::new(),
            banner_timer: 0.0,
            hyperspace_timer: 0.0,
            hyperspace_galactic: false,
            hyperspace_rings: Vec::new(),
            mission_title: String::new(),
            mission_lines: Vec::new(),
            mission_ship_code: None,
            lab_ship_idx: 0,
            lab_cursor: 0,
            lab_orient: Orientation::default(),
            authentic_bbc_fps: false,
            last_frame_instant: Instant::now(),
            rng: fastrand::Rng::new(),
        }
    }

    pub fn current_system(&self) -> PlanetarySystem {
        self.galaxy[self.cmdr.curr_system].clone()
    }

    pub fn target_system(&self) -> PlanetarySystem {
        self.galaxy[self.cmdr.target_system].clone()
    }

    pub fn show_message(&mut self, text: impl Into<String>, duration: f64) {
        self.banner_message = text.into();
        self.banner_timer = duration;
    }

    fn trigger_function_key(&mut self, index: usize) {
        if self.screen_mode == "TITLE" {
            match index {
                0 => {
                    self.launch_from_station();
                    return;
                }
                9 => {
                    self.sound.play("beep");
                    self.save_files = ensure_default_saves(&self.saves_dir);
                    self.menu_cursor = 0;
                    self.screen_mode = "SAVE_LOAD".to_string();
                    return;
                }
                10 => {
                    self.sound.play("beep");
                    self.screen_mode = "LAB".to_string();
                    return;
                }
                11 => {
                    self.renderer.hires_mode = !self.renderer.hires_mode;
                    let mode_str = if self.renderer.hires_mode {
                        "HI-RES VECTOR"
                    } else {
                        "BBC 1984 (256x248)"
                    };
                    self.show_message(format!("GRAPHICS: {}", mode_str), 2.6);
                    self.sound.play("beep");
                    return;
                }
                _ => {}
            }
        }

        if self.screen_mode == "MISSION" {
            self.sound.play("beep");
            self.screen_mode = "STATUS".to_string();
            return;
        }

        match index {
            0 => {
                if self.docked {
                    self.launch_from_station();
                } else {
                    self.screen_mode = "FLIGHT".to_string();
                    self.view_dir = "FRONT".to_string();
                    self.sound.play("beep");
                }
            }
            1 => {
                if self.docked {
                    self.screen_mode = "BUY".to_string();
                    self.menu_cursor = 0;
                } else {
                    self.screen_mode = "FLIGHT".to_string();
                    self.view_dir = "REAR".to_string();
                }
                self.sound.play("beep");
            }
            2 => {
                if self.docked {
                    self.screen_mode = "SELL".to_string();
                    self.menu_cursor = 0;
                } else {
                    self.screen_mode = "FLIGHT".to_string();
                    self.view_dir = "LEFT".to_string();
                }
                self.sound.play("beep");
            }
            3 => {
                if self.docked {
                    self.screen_mode = "EQUIP".to_string();
                    self.menu_cursor = 0;
                    self.pending_laser_key = None;
                } else {
                    self.screen_mode = "FLIGHT".to_string();
                    self.view_dir = "RIGHT".to_string();
                }
                self.sound.play("beep");
            }
            4 => {
                let ts = self.target_system();
                self.screen_mode = "LONG_CHART".to_string();
                self.chart_cursor_x = ts.x as f64;
                self.chart_cursor_y = ts.y as f64;
                self.sound.play("beep");
            }
            5 => {
                let ts = self.target_system();
                self.screen_mode = "SHORT_CHART".to_string();
                self.chart_cursor_x = ts.x as f64;
                self.chart_cursor_y = ts.y as f64;
                self.sound.play("beep");
            }
            6 => {
                self.screen_mode = "SYSTEM_DATA".to_string();
                self.sound.play("beep");
            }
            7 => {
                self.screen_mode = "MARKET_PRICES".to_string();
                self.sound.play("beep");
            }
            8 => {
                self.screen_mode = "STATUS".to_string();
                self.sound.play("beep");
            }
            9 => {
                self.screen_mode = "INVENTORY".to_string();
                self.sound.play("beep");
            }
            10 => {
                self.sound.play("beep");
                if self.screen_mode == "LAB" {
                    self.screen_mode = if self.docked {
                        "STATUS".to_string()
                    } else {
                        "FLIGHT".to_string()
                    };
                } else {
                    self.screen_mode = "LAB".to_string();
                }
            }
            11 => {
                self.renderer.hires_mode = !self.renderer.hires_mode;
                let mode_str = if self.renderer.hires_mode {
                    "HI-RES VECTOR"
                } else {
                    "BBC 1984 (256x248)"
                };
                self.show_message(format!("GRAPHICS: {}", mode_str), 2.6);
                self.sound.play("beep");
            }
            _ => {}
        }
    }

    fn handle_key_press(&mut self, key: Key, shift: bool) {
        if key == Key::Backtick {
            self.show_key_strip = !self.show_key_strip;
            let tag = if self.show_key_strip { "ON" } else { "OFF" };
            self.show_message(format!("FUNCTION STRIP: {}", tag), 2.6);
            self.sound.play("beep");
            return;
        }

        if self.screen_mode == "LONG_CHART" && self.chart_search_active {
            match key {
                Key::Enter => {
                    self.execute_planet_search();
                    self.chart_search_active = false;
                }
                Key::Escape => {
                    self.chart_search_active = false;
                    self.chart_search_text.clear();
                }
                Key::Backspace => {
                    self.chart_search_text.pop();
                }
                _ => {}
            }
            return;
        }

        if key == Key::Tab {
            self.trigger_function_key(10);
            return;
        }

        if key == Key::F12 {
            self.trigger_function_key(11);
            return;
        }

        if self.screen_mode == "TITLE" {
            if matches!(key, Key::Y | Key::F10 | Key::Num0) {
                self.sound.play("beep");
                self.save_files = ensure_default_saves(&self.saves_dir);
                self.menu_cursor = 0;
                self.screen_mode = "SAVE_LOAD".to_string();
            } else if matches!(key, Key::Space | Key::Enter | Key::A | Key::Num1 | Key::F1) {
                self.launch_from_station();
            }
            return;
        }

        if self.screen_mode == "MISSION" {
            if matches!(key, Key::Space | Key::Enter) {
                self.sound.play("beep");
                self.screen_mode = "STATUS".to_string();
            }
            return;
        }

        // BBC Function Keys f0..f9
        if matches!(key, Key::F1 | Key::Num1) && self.pending_laser_key.is_none() {
            self.trigger_function_key(0);
            return;
        }
        if matches!(key, Key::F2 | Key::Num2) && self.pending_laser_key.is_none() {
            self.trigger_function_key(1);
            return;
        }
        if matches!(key, Key::F3 | Key::Num3) && self.pending_laser_key.is_none() {
            self.trigger_function_key(2);
            return;
        }
        if matches!(key, Key::F4 | Key::Num4) && self.pending_laser_key.is_none() {
            self.trigger_function_key(3);
            return;
        }
        if matches!(key, Key::F5 | Key::Num5) {
            self.trigger_function_key(4);
            return;
        }
        if matches!(key, Key::F6 | Key::Num6) {
            self.trigger_function_key(5);
            return;
        }
        if matches!(key, Key::F7 | Key::Num7) {
            self.trigger_function_key(6);
            return;
        }
        if matches!(key, Key::F8 | Key::Num8) {
            self.trigger_function_key(7);
            return;
        }
        if matches!(key, Key::F9 | Key::Num9) {
            self.trigger_function_key(8);
            return;
        }
        if matches!(key, Key::F10 | Key::Num0) {
            if shift {
                self.save_files = ensure_default_saves(&self.saves_dir);
                self.menu_cursor = 0;
                self.save_status_msg.clear();
                self.screen_mode = "SAVE_LOAD".to_string();
                self.sound.play("beep");
            } else {
                self.trigger_function_key(9);
            }
            return;
        }
        if key == Key::F11 {
            self.save_files = ensure_default_saves(&self.saves_dir);
            self.menu_cursor = 0;
            self.save_status_msg.clear();
            self.screen_mode = "SAVE_LOAD".to_string();
            self.sound.play("beep");
            return;
        }

        if self.screen_mode == "BUY" || self.screen_mode == "SELL" {
            match key {
                Key::ArrowUp => {
                    self.menu_cursor = (self.menu_cursor + COMMODITIES.len() - 1) % COMMODITIES.len();
                    self.sound.play("beep");
                }
                Key::ArrowDown => {
                    self.menu_cursor = (self.menu_cursor + 1) % COMMODITIES.len();
                    self.sound.play("beep");
                }
                Key::Enter | Key::ArrowRight | Key::Space => {
                    if self.screen_mode == "BUY" {
                        self.buy_commodity(self.menu_cursor);
                    } else {
                        self.sell_commodity(self.menu_cursor, true);
                    }
                }
                Key::ArrowLeft => {
                    self.sell_commodity(self.menu_cursor, false);
                }
                _ => {}
            }
            return;
        }

        if self.screen_mode == "EQUIP" {
            self.handle_equip_key(key);
            return;
        }

        if self.screen_mode == "SAVE_LOAD" {
            self.handle_save_load_key(key);
            return;
        }

        if self.screen_mode == "LAB" {
            self.handle_lab_key(key);
            return;
        }

        if self.screen_mode == "LONG_CHART" && key == Key::O {
            self.chart_search_active = true;
            self.chart_search_text.clear();
            self.sound.play("beep");
            return;
        }

        if !self.docked {
            match key {
                Key::T => {
                    if self.cmdr.missiles > 0 {
                        self.bubble.missile_state = "SEEKING";
                        self.show_message("MISSILE ARMED - SEEKING TARGET", 2.6);
                        self.sound.play("beep");
                    } else {
                        self.sound.play("boop");
                    }
                }
                Key::U => {
                    self.bubble.missile_state = "NONE";
                    self.bubble.missile_target_uid = None;
                    self.show_message("MISSILE UNARMED", 2.6);
                    self.sound.play("boop");
                }
                Key::M => {
                    if let Some(target) = self.bubble.launch_player_missile(&mut self.cmdr, &self.blueprints) {
                        self.sound.play("missile");
                        self.input.rumble(0.5, 0.7, 160);
                        self.show_message(
                            format!("MISSILE LAUNCHED AT {}", target.blueprint.name.to_uppercase()),
                            2.6,
                        );
                    } else {
                        self.sound.play("boop");
                    }
                }
                Key::E => {
                    if self.cmdr.ecm_system && self.bubble.energy > 25.0 {
                        self.bubble.ecm_timer = 2.2;
                        self.sound.play("ecm");
                        self.show_message("E.C.M. SYSTEM ACTIVE", 2.6);
                    } else {
                        self.sound.play("boop");
                    }
                }
                Key::B => {
                    if self.cmdr.energy_bomb {
                        self.cmdr.energy_bomb = false;
                        let destroyed = self.bubble.trigger_energy_bomb();
                        self.sound.play("explosion");
                        self.input.rumble(0.9, 1.0, 350);
                        for (_, bounty) in destroyed {
                            self.cmdr.credits_tenths += bounty;
                            self.cmdr.score_kills += 1;
                        }
                        self.show_message("ENERGY BOMB DETONATED!", 2.6);
                    } else {
                        self.sound.play("boop");
                    }
                }
                Key::C => {
                    if self.cmdr.docking_computer {
                        if self.bubble.in_safe_zone() {
                            if self.bubble.docking_computer_on {
                                self.complete_docking();
                            } else {
                                self.bubble.docking_computer_on = true;
                                self.sound.play("dock");
                                self.show_message("DOCKING COMPUTER ENGAGED (PRESS C FOR INSTANT)", 2.6);
                            }
                        } else {
                            self.sound.play("boop");
                            self.show_message("MUST BE IN STATION SAFE ZONE (S)", 2.6);
                        }
                    } else {
                        self.sound.play("boop");
                        self.show_message("NO DOCKING COMPUTER FITTED", 2.6);
                    }
                }
                Key::P => {
                    self.bubble.docking_computer_on = false;
                    self.sound.play("boop");
                    self.show_message("DOCKING COMPUTER OFF", 2.6);
                }
                Key::J => {
                    self.screen_mode = "FLIGHT".to_string();
                    if let Some(msg) = self.bubble.perform_torus_jump(&self.cmdr, &self.blueprints) {
                        self.show_message(msg, 1.5);
                        self.sound.play("boop");
                    } else {
                        self.sound.play("beep");
                    }
                }
                Key::H => {
                    self.start_hyperspace(false);
                }
                Key::G => {
                    self.start_hyperspace(true);
                }
                Key::Escape => {
                    if self.cmdr.escape_capsule {
                        self.cmdr.escape_capsule = false;
                        self.cmdr.cargo = vec![0; 17];
                        self.sound.play("hyperspace");
                        self.complete_docking();
                        self.show_message("ESCAPE CAPSULE DEPLOYED", 2.6);
                    }
                }
                _ => {}
            }
        }
    }

    fn handle_joybutton(&mut self, button: usize) {
        if self.screen_mode == "TITLE" {
            if matches!(button, 0 | 6 | 15) {
                self.launch_from_station();
            } else if matches!(button, 2 | 3) {
                self.screen_mode = "SAVE_LOAD".to_string();
            }
            return;
        }

        if self.screen_mode == "MISSION" {
            if matches!(button, 0 | 1 | 6) {
                self.screen_mode = "STATUS".to_string();
            }
            return;
        }

        if button == 6 {
            self.handle_key_press(Key::Tab, false);
            return;
        }

        if matches!(button, 4 | 15) {
            let cycle_docked = [
                "STATUS", "BUY", "SELL", "EQUIP", "SHORT_CHART", "LONG_CHART",
                "SYSTEM_DATA", "MARKET_PRICES", "INVENTORY", "SAVE_LOAD",
            ];
            let cycle_flight = [
                "FLIGHT", "SHORT_CHART", "LONG_CHART", "SYSTEM_DATA",
                "MARKET_PRICES", "STATUS", "INVENTORY",
            ];
            let seq: &[&str] = if self.docked { &cycle_docked } else { &cycle_flight };
            let idx = seq
                .iter()
                .position(|&s| s == self.screen_mode)
                .map(|i| (i + 1) % seq.len())
                .unwrap_or(0);
            self.screen_mode = seq[idx].to_string();
            self.menu_cursor = 0;
            self.sound.play("beep");
            return;
        }

        if matches!(button, 11 | 12 | 13 | 14) {
            let dx = if button == 13 { -1 } else if button == 14 { 1 } else { 0 };
            let dy = if button == 11 { -1 } else if button == 12 { 1 } else { 0 };
            self.handle_dpad_direction(dx, dy);
            return;
        }

        if matches!(self.screen_mode.as_str(), "BUY" | "SELL" | "EQUIP" | "SAVE_LOAD" | "LAB") {
            match button {
                0 => self.handle_key_press(Key::Enter, false),
                1 => {
                    if self.screen_mode == "BUY" || self.screen_mode == "SELL" {
                        self.sell_commodity(self.menu_cursor, false);
                    } else {
                        self.screen_mode = if self.docked {
                            "STATUS".to_string()
                        } else {
                            "FLIGHT".to_string()
                        };
                        self.sound.play("beep");
                    }
                }
                2 if self.screen_mode == "SAVE_LOAD" => {
                    self.handle_key_press(Key::S, false);
                }
                3 if self.docked => {
                    self.launch_from_station();
                }
                _ => {}
            }
            return;
        }

        if !self.docked {
            match button {
                2 => self.handle_key_press(Key::T, false),
                3 => {
                    if self.bubble.missile_state == "LOCKED" {
                        self.handle_key_press(Key::M, false);
                    } else {
                        self.start_hyperspace(false);
                    }
                }
                1 => {
                    if self.bubble.ships.iter().any(|s| s.role() == "missile" && s.hostile)
                        && self.cmdr.ecm_system
                    {
                        self.handle_key_press(Key::E, false);
                    } else {
                        self.handle_key_press(Key::U, false);
                    }
                }
                7 => self.handle_key_press(Key::C, false),
                8 => self.handle_key_press(Key::J, false),
                _ => {}
            }
        }
    }

    fn handle_dpad_direction(&mut self, dx: i32, dy: i32) {
        if self.screen_mode == "EQUIP" && self.pending_laser_key.is_some() {
            if dy < 0 {
                self.mount_pending_laser("FRONT");
            } else if dy > 0 {
                self.mount_pending_laser("REAR");
            } else if dx < 0 {
                self.mount_pending_laser("LEFT");
            } else if dx > 0 {
                self.mount_pending_laser("RIGHT");
            }
            return;
        }

        if matches!(self.screen_mode.as_str(), "BUY" | "SELL" | "EQUIP" | "SAVE_LOAD" | "LAB") {
            if dy < 0 {
                self.handle_key_press(Key::ArrowUp, false);
            } else if dy > 0 {
                self.handle_key_press(Key::ArrowDown, false);
            } else if dx < 0 {
                self.handle_key_press(Key::ArrowLeft, false);
            } else if dx > 0 {
                self.handle_key_press(Key::ArrowRight, false);
            }
            return;
        }

        if !self.docked && self.screen_mode == "FLIGHT" {
            if dy < 0 {
                self.view_dir = "FRONT".to_string();
            } else if dy > 0 {
                self.view_dir = "REAR".to_string();
            } else if dx < 0 {
                self.view_dir = "LEFT".to_string();
            } else if dx > 0 {
                self.view_dir = "RIGHT".to_string();
            }
            self.sound.play("beep");
        }
    }

    pub fn buy_commodity(&mut self, idx: usize) {
        let sys = self.current_system();
        let (prices, _) = generate_market(&sys, self.cmdr.market_fluct);
        let good = &COMMODITIES[idx];
        if self.market_quantities[idx] <= 0 || self.cmdr.credits_tenths < prices[idx] {
            self.sound.play("boop");
            return;
        }
        let item_grams: i64 = match good.units {
            0 => 1_000_000,
            1 => 1_000,
            _ => 1,
        };
        if self.cmdr.cargo_grams_free() < item_grams {
            self.sound.play("boop");
            return;
        }
        self.cmdr.credits_tenths -= prices[idx];
        self.cmdr.cargo[idx] += 1;
        self.market_quantities[idx] -= 1;
        self.sound.play("beep");
    }

    pub fn sell_commodity(&mut self, idx: usize, all_units: bool) {
        if self.cmdr.cargo[idx] <= 0 {
            self.sound.play("boop");
            return;
        }
        let sys = self.current_system();
        let (prices, _) = generate_market(&sys, self.cmdr.market_fluct);
        let qty = if all_units { self.cmdr.cargo[idx] } else { 1 };
        self.cmdr.cargo[idx] -= qty;
        self.market_quantities[idx] = (self.market_quantities[idx] + qty).min(63);
        self.cmdr.credits_tenths += prices[idx] * qty;
        self.sound.play("beep");
    }

    fn handle_equip_key(&mut self, key: Key) {
        let sys_tl = self.current_system().display_tech_level();
        let avail_items: Vec<_> = EQUIPMENT_CATALOG
            .iter()
            .filter(|item| item.tech_level <= sys_tl || item.key == "FUEL" || item.key == "MISSILE")
            .collect();
        if avail_items.is_empty() {
            return;
        }

        if self.pending_laser_key.is_some() {
            match key {
                Key::Num1 | Key::ArrowUp => self.mount_pending_laser("FRONT"),
                Key::Num2 | Key::ArrowDown => self.mount_pending_laser("REAR"),
                Key::Num3 | Key::ArrowLeft => self.mount_pending_laser("LEFT"),
                Key::Num4 | Key::ArrowRight => self.mount_pending_laser("RIGHT"),
                Key::Escape => self.pending_laser_key = None,
                _ => {}
            }
            return;
        }

        match key {
            Key::ArrowUp => {
                self.menu_cursor = (self.menu_cursor + avail_items.len() - 1) % avail_items.len();
                self.sound.play("beep");
            }
            Key::ArrowDown => {
                self.menu_cursor = (self.menu_cursor + 1) % avail_items.len();
                self.sound.play("beep");
            }
            Key::Enter | Key::Space | Key::ArrowRight => {
                let item = avail_items[self.menu_cursor];
                self.purchase_equipment(item.key, item.price);
            }
            _ => {}
        }
    }

    fn purchase_equipment(&mut self, key: &str, price: i32) {
        if key == "FUEL" {
            let needed = (self.cmdr.max_fuel_tenths - self.cmdr.fuel_tenths).max(0);
            let cost = needed * price;
            if needed <= 0 || self.cmdr.credits_tenths < cost {
                self.sound.play("boop");
                return;
            }
            self.cmdr.credits_tenths -= cost;
            self.cmdr.fuel_tenths = self.cmdr.max_fuel_tenths;
            self.bubble.front_shield = 255.0;
            self.bubble.aft_shield = 255.0;
            self.bubble.energy = 255.0;
            self.sound.play("beep");
            return;
        }

        if self.cmdr.credits_tenths < price {
            self.sound.play("boop");
            return;
        }

        match key {
            "MISSILE" if self.cmdr.missiles < 4 => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.missiles += 1;
                self.sound.play("beep");
            }
            "LARGE_CARGO" if !self.cmdr.large_cargo_bay => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.large_cargo_bay = true;
                self.cmdr.cargo_capacity = 35;
                self.sound.play("beep");
            }
            "ECM" if !self.cmdr.ecm_system => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.ecm_system = true;
                self.sound.play("beep");
            }
            "FUEL_SCOOPS" if !self.cmdr.fuel_scoops => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.fuel_scoops = true;
                self.sound.play("beep");
            }
            "ESCAPE_CAPSULE" if !self.cmdr.escape_capsule => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.escape_capsule = true;
                self.sound.play("beep");
            }
            "ENERGY_BOMB" if !self.cmdr.energy_bomb => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.energy_bomb = true;
                self.sound.play("beep");
            }
            "ENERGY_UNIT" if !self.cmdr.extra_energy_unit => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.extra_energy_unit = true;
                self.sound.play("beep");
            }
            "DOCKING_COMP" if !self.cmdr.docking_computer => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.docking_computer = true;
                self.sound.play("beep");
            }
            "GAL_HYPERDRIVE" if !self.cmdr.galactic_hyperdrive => {
                self.cmdr.credits_tenths -= price;
                self.cmdr.galactic_hyperdrive = true;
                self.sound.play("beep");
            }
            "PULSE_LASER" | "BEAM_LASER" | "MINING_LASER" | "MILITARY_LASER" => {
                self.pending_laser_key = Some(key.to_string());
                self.sound.play("beep");
            }
            _ => {
                self.sound.play("boop");
            }
        }
    }

    fn mount_pending_laser(&mut self, view_mount: &str) {
        let Some(ref pending_key) = self.pending_laser_key.clone() else {
            return;
        };
        if !VIEW_MOUNTS.contains(&view_mount) {
            return;
        }
        let Some(item) = EQUIPMENT_CATALOG.iter().find(|i| i.key == pending_key) else {
            self.pending_laser_key = None;
            return;
        };
        let old_key = self.cmdr.get_laser(view_mount);
        let refund = EQUIPMENT_CATALOG
            .iter()
            .find(|i| i.key == old_key)
            .map(|i| i.price)
            .unwrap_or(0);
        let net_cost = item.price - refund;
        if self.cmdr.credits_tenths < net_cost {
            self.sound.play("boop");
            self.pending_laser_key = None;
            return;
        }
        self.cmdr.credits_tenths -= net_cost;
        self.cmdr.lasers.insert(view_mount.to_string(), pending_key.clone());
        self.pending_laser_key = None;
        self.sound.play("beep");
    }

    fn handle_save_load_key(&mut self, key: Key) {
        match key {
            Key::ArrowUp if !self.save_files.is_empty() => {
                self.menu_cursor = (self.menu_cursor + self.save_files.len() - 1) % self.save_files.len();
                self.sound.play("beep");
            }
            Key::ArrowDown if !self.save_files.is_empty() => {
                self.menu_cursor = (self.menu_cursor + 1) % self.save_files.len();
                self.sound.play("beep");
            }
            Key::Enter | Key::Space if !self.save_files.is_empty() => {
                let fname = self.save_files[self.menu_cursor].clone();
                let path = self.saves_dir.join(&fname);
                if let Ok(content) = fs::read_to_string(&path) {
                    if let Ok(loaded) = serde_json::from_str::<Commander>(&content) {
                        self.cmdr = loaded;
                        self.galaxy = build_galaxy(self.cmdr.galaxy_num);
                        self.docked = true;
                        let cs = self.current_system();
                        self.market_quantities = generate_market(&cs, self.cmdr.market_fluct).1;
                        self.bubble = SpaceBubble::new(&self.cmdr, cs, false, &self.blueprints);
                        self.save_status_msg = format!("LOADED {}", fname);
                        self.sound.play("dock");
                        self.screen_mode = "STATUS".to_string();
                        return;
                    }
                }
                self.save_status_msg = "ERROR LOADING FILE".to_string();
                self.sound.play("boop");
            }
            Key::S => {
                let fname = format!("{}.cmdr", self.cmdr.name.to_uppercase());
                let path = self.saves_dir.join(&fname);
                if let Ok(json) = serde_json::to_string_pretty(&self.cmdr) {
                    let _ = fs::write(&path, json);
                }
                self.save_files = ensure_default_saves(&self.saves_dir);
                self.save_status_msg = format!("SAVED TO {}", fname);
                self.sound.play("dock");
            }
            Key::N => {
                self.cmdr = Commander::default();
                self.galaxy = build_galaxy(1);
                self.docked = true;
                let cs = self.current_system();
                self.market_quantities = generate_market(&cs, self.cmdr.market_fluct).1;
                self.bubble = SpaceBubble::new(&self.cmdr, cs, false, &self.blueprints);
                self.save_status_msg = "NEW COMMANDER JAMESON READY".to_string();
                self.sound.play("beep");
            }
            _ => {}
        }
    }

    fn handle_lab_key(&mut self, key: Key) {
        match key {
            Key::ArrowUp => {
                self.lab_cursor = (self.lab_cursor + 9) % 10;
                self.sound.play("beep");
            }
            Key::ArrowDown => {
                self.lab_cursor = (self.lab_cursor + 1) % 10;
                self.sound.play("beep");
            }
            Key::ArrowLeft => {
                self.lab_ship_idx = (self.lab_ship_idx + ALL_SHIP_KEYS.len() - 1) % ALL_SHIP_KEYS.len();
                self.sound.play("beep");
            }
            Key::ArrowRight => {
                self.lab_ship_idx = (self.lab_ship_idx + 1) % ALL_SHIP_KEYS.len();
                self.sound.play("beep");
            }
            Key::Enter | Key::Space => {
                let code = ALL_SHIP_KEYS[self.lab_ship_idx];
                match self.lab_cursor {
                    0 => {
                        self.lab_ship_idx = (self.lab_ship_idx + 1) % ALL_SHIP_KEYS.len();
                    }
                    1 => {
                        if self.docked {
                            self.launch_from_station();
                        }
                        self.bubble.spawn_ship(
                            code,
                            Some((0.0, 0.0, 520.0)),
                            None,
                            None,
                            &self.cmdr,
                            &self.blueprints,
                        );
                        self.screen_mode = "FLIGHT".to_string();
                        let name = self.blueprints[code].name;
                        self.show_message(format!("SPAWNED {}", name.to_uppercase()), 2.6);
                    }
                    2 => {
                        self.cmdr.credits_tenths += 50000;
                        self.cmdr.large_cargo_bay = true;
                        self.cmdr.cargo_capacity = 35;
                        self.cmdr.ecm_system = true;
                        self.cmdr.fuel_scoops = true;
                        self.cmdr.escape_capsule = true;
                        self.cmdr.energy_bomb = true;
                        self.cmdr.extra_energy_unit = true;
                        self.cmdr.docking_computer = true;
                        self.cmdr.galactic_hyperdrive = true;
                        self.cmdr.missiles = 4;
                        self.cmdr.lasers.insert("FRONT".to_string(), "MILITARY_LASER".to_string());
                        self.cmdr.lasers.insert("REAR".to_string(), "MILITARY_LASER".to_string());
                    }
                    3 => {
                        self.cmdr.fuel_tenths = self.cmdr.max_fuel_tenths;
                        self.bubble.front_shield = 255.0;
                        self.bubble.aft_shield = 255.0;
                        self.bubble.energy = 255.0;
                        self.bubble.laser_temp = 0.0;
                    }
                    4 => {
                        self.renderer.backface_culling = !self.renderer.backface_culling;
                    }
                    5 => {
                        self.authentic_bbc_fps = !self.authentic_bbc_fps;
                    }
                    6 => {
                        let modes = ["CLASSIC", "GREEN", "AMBER"];
                        let idx = modes
                            .iter()
                            .position(|&m| m == self.renderer.phosphor_mode)
                            .map(|i| (i + 1) % modes.len())
                            .unwrap_or(0);
                        self.renderer.phosphor_mode = modes[idx].to_string();
                    }
                    7 => {
                        self.renderer.hires_mode = !self.renderer.hires_mode;
                    }
                    8 => {
                        self.docked = false;
                        let cs = self.current_system();
                        self.bubble = SpaceBubble::new(&self.cmdr, cs, true, &self.blueprints);
                        self.screen_mode = "FLIGHT".to_string();
                        self.show_message("WITCHSPACE DRIVE MALFUNCTION!", 2.6);
                    }
                    9 => {
                        self.complete_docking();
                    }
                    _ => {}
                }
                self.sound.play("beep");
            }
            _ => {}
        }
    }

    pub fn launch_from_station(&mut self) {
        self.docked = false;
        self.screen_mode = "FLIGHT".to_string();
        self.view_dir = "FRONT".to_string();
        let cs = self.current_system();
        self.bubble = SpaceBubble::new(&self.cmdr, cs.clone(), false, &self.blueprints);
        self.sound.play("hyperspace");
        self.input.rumble(0.3, 0.5, 180);
        self.show_message(format!("LAUNCHED FROM {} STATION", cs.name.to_uppercase()), 2.6);
    }

    fn complete_docking(&mut self) {
        self.docked = true;
        self.bubble.docking_computer_on = false;
        self.bubble.front_shield = 255.0;
        self.bubble.aft_shield = 255.0;
        self.bubble.energy = 255.0;
        self.bubble.laser_temp = 0.0;
        self.bubble.cabin_temp = 30.0;
        self.bubble.missile_state = "NONE";
        self.cmdr.market_fluct = self.rng.u8(0..=255);
        if self.cmdr.legal_status > 0 && self.cmdr.legal_status < 50 {
            self.cmdr.legal_status -= 1;
        }
        self.sound.play("dock");
        self.input.rumble(0.25, 0.4, 150);

        if self.check_disc_missions() {
            self.screen_mode = "MISSION".to_string();
        } else {
            self.screen_mode = "STATUS".to_string();
        }
    }

    fn check_disc_missions(&mut self) -> bool {
        if self.cmdr.mission1_stage == 0
            && self.cmdr.score_kills >= 128
            && (self.cmdr.galaxy_num == 1 || self.cmdr.galaxy_num == 2)
        {
            self.cmdr.mission1_stage = 1;
            self.mission_title = "INCOMING NAVAL MESSAGE".to_string();
            self.mission_ship_code = Some("CONSTRICTOR");
            self.mission_lines = vec![
                "Greetings Commander! I am Captain Curruthers of Her Majesty's Space Navy.".to_string(),
                "The prototype stealth ship CONSTRICTOR was stolen from our top secret yard.".to_string(),
                "It was last tracked heading toward REESDICE. Destroy it with Military Lasers!".to_string(),
            ];
            return true;
        }

        if self.cmdr.mission1_stage == 3 {
            self.cmdr.mission1_stage = 4;
            self.cmdr.credits_tenths += 50000;
            self.cmdr.score_kills += 256;
            self.mission_title = "CONSTRICTOR DESTROYED!".to_string();
            self.mission_ship_code = Some("CONSTRICTOR");
            self.mission_lines = vec![
                "Splendid work Commander! The Constrictor menace has been eliminated.".to_string(),
                "Her Majesty's Space Navy has transferred 5000.0 Cr to your account.".to_string(),
            ];
            return true;
        }

        if self.cmdr.mission1_stage == 4
            && self.cmdr.mission2_stage == 0
            && self.cmdr.score_kills >= 650
        {
            self.cmdr.mission2_stage = 1;
            self.mission_title = "SECRET NAVAL BRIEFING".to_string();
            self.mission_ship_code = Some("THARGOID");
            self.mission_lines = vec![
                "Attention Commander: We have recovered Thargoid Battle Plans.".to_string(),
                "Deliver them safely and you will be fitted with an experimental Naval Energy Unit!".to_string(),
            ];
            return true;
        }

        if self.cmdr.mission2_stage == 1 && self.cmdr.curr_system == 31 {
            self.cmdr.mission2_stage = 2;
            self.cmdr.naval_energy_unit = true;
            self.mission_title = "NAVAL ENERGY UNIT FITTED".to_string();
            self.mission_ship_code = Some("VIPER");
            self.mission_lines = vec![
                "The Thargoid plans have been decoded by Naval Intelligence.".to_string(),
                "Your Cobra Mk III is now equipped with the Naval Energy Unit!".to_string(),
            ];
            return true;
        }

        false
    }

    fn start_hyperspace(&mut self, galactic: bool) {
        if self.docked || self.hyperspace_timer > 0.0 {
            return;
        }
        if galactic {
            if !self.cmdr.galactic_hyperdrive {
                self.sound.play("boop");
                self.show_message("NO GALACTIC HYPERDRIVE FITTED", 2.6);
                return;
            }
            self.hyperspace_galactic = true;
            self.hyperspace_timer = 2.8;
            self.hyperspace_rings = (10..95)
                .step_by(16)
                .map(|r| (128.0, 96.0, r as f64))
                .collect();
            self.sound.play("hyperspace");
            self.input.rumble(0.7, 0.9, 450);
            self.show_message(
                format!("GALACTIC HYPERDRIVE TO GALAXY {}", (self.cmdr.galaxy_num % 8) + 1),
                2.6,
            );
            return;
        }

        let cs = self.current_system();
        let ts = self.target_system();
        let dist = distance_between(&cs, &ts);
        if dist == 0 && !self.bubble.witchspace {
            self.sound.play("boop");
            self.show_message("SELECT A TARGET SYSTEM ON CHART", 2.6);
            return;
        }
        if dist > self.cmdr.fuel_tenths {
            self.sound.play("boop");
            self.show_message("INSUFFICIENT FUEL FOR JUMP", 2.6);
            return;
        }

        self.hyperspace_galactic = false;
        self.hyperspace_timer = 2.5;
        self.hyperspace_rings = (10..95)
            .step_by(16)
            .map(|r| (128.0, 96.0, r as f64))
            .collect();
        self.sound.play("hyperspace");
        self.input.rumble(0.6, 0.8, 350);
        self.show_message(format!("HYPERSPACE TO {}", ts.name.to_uppercase()), 2.6);
    }

    fn complete_hyperspace(&mut self) {
        if self.hyperspace_galactic {
            self.cmdr.galactic_hyperdrive = false;
            self.cmdr.galaxy_num = (self.cmdr.galaxy_num % 8) + 1;
            self.galaxy = build_galaxy(self.cmdr.galaxy_num);
            self.cmdr.curr_system = 0;
            self.cmdr.target_system = 0;
            let cs = self.current_system();
            self.market_quantities = generate_market(&cs, self.cmdr.market_fluct).1;
            self.bubble = SpaceBubble::new(&self.cmdr, cs, false, &self.blueprints);
            self.bubble.setup_arrival_from_hyperspace(&self.cmdr, &self.blueprints);
            self.screen_mode = "FLIGHT".to_string();
            self.view_dir = "FRONT".to_string();
            return;
        }

        let cs = self.current_system();
        let ts = self.target_system();
        let dist = distance_between(&cs, &ts);
        self.cmdr.fuel_tenths = (self.cmdr.fuel_tenths - dist).max(0);
        self.cmdr.curr_system = self.cmdr.target_system;
        self.cmdr.market_fluct = self.rng.u8(0..=255);
        let new_cs = self.current_system();
        self.market_quantities = generate_market(&new_cs, self.cmdr.market_fluct).1;
        self.chart_cursor_x = new_cs.x as f64;
        self.chart_cursor_y = new_cs.y as f64;

        let enter_witchspace = self.rng.f64() < 0.03;
        self.bubble = SpaceBubble::new(&self.cmdr, new_cs.clone(), enter_witchspace, &self.blueprints);
        if !enter_witchspace {
            self.bubble.setup_arrival_from_hyperspace(&self.cmdr, &self.blueprints);
            self.show_message(format!("ARRIVED AT {}", new_cs.name.to_uppercase()), 2.6);
        } else {
            self.show_message("DRIVE MALFUNCTION - WITCHSPACE!", 2.6);
        }
        self.screen_mode = "FLIGHT".to_string();
        self.view_dir = "FRONT".to_string();
    }

    fn execute_planet_search(&mut self) {
        let query = self.chart_search_text.trim().to_uppercase();
        if query.is_empty() {
            return;
        }
        for sys_obj in &self.galaxy {
            let name_up = sys_obj.name.to_uppercase();
            if name_up == query || name_up.starts_with(&query) {
                self.cmdr.target_system = sys_obj.index;
                self.chart_cursor_x = sys_obj.x as f64;
                self.chart_cursor_y = sys_obj.y as f64;
                self.sound.play("beep");
                return;
            }
        }
        self.sound.play("boop");
    }

    fn update_simulation(&mut self, ctx: &egui::Context, dt: f64) {
        if self.banner_timer > 0.0 {
            self.banner_timer = (self.banner_timer - dt).max(0.0);
            if self.banner_timer == 0.0 {
                self.banner_message.clear();
            }
        }

        if self.screen_mode == "TITLE" {
            self.title_ship_orient.rotate_local(0.95 * dt, 1.35 * dt, 0.35 * dt);
            self.title_timer += dt;
            if self.title_timer < 2.2 {
                self.title_ship_z = (420.0 - self.title_timer * 110.0).max(185.0);
            } else if self.title_timer > 6.5 {
                self.title_timer = 0.0;
                self.title_ship_idx = (self.title_ship_idx + 1) % TITLE_PARADE_SHIPS.len();
                self.title_ship_z = 420.0;
            }
            return;
        }

        if self.screen_mode == "LAB" || self.screen_mode == "MISSION" {
            self.lab_orient.rotate_local(0.8 * dt, 1.2 * dt, 0.25 * dt);
            return;
        }

        if (self.screen_mode == "SHORT_CHART" || self.screen_mode == "LONG_CHART")
            && !self.chart_search_active
        {
            let (dx, dy) = self.input.get_chart_cursor_delta(ctx);
            if dx.abs() > 0.01 || dy.abs() > 0.01 {
                let speed = if self.screen_mode == "SHORT_CHART" { 28.0 } else { 68.0 };
                self.chart_cursor_x = (self.chart_cursor_x + dx * speed * dt).clamp(0.0, 255.0);
                self.chart_cursor_y = (self.chart_cursor_y + dy * speed * dt).clamp(0.0, 255.0);
                if let Some(best_sys) = self.galaxy.iter().min_by(|a, b| {
                    let da = (a.x as f64 - self.chart_cursor_x).powi(2)
                        + (a.y as f64 - self.chart_cursor_y).powi(2);
                    let db = (b.x as f64 - self.chart_cursor_x).powi(2)
                        + (b.y as f64 - self.chart_cursor_y).powi(2);
                    da.partial_cmp(&db).unwrap_or(std::cmp::Ordering::Equal)
                }) {
                    self.cmdr.target_system = best_sys.index;
                }
            }
        }

        if self.docked {
            return;
        }

        if self.hyperspace_timer > 0.0 {
            self.hyperspace_timer -= dt;
            for (i, ring) in self.hyperspace_rings.iter_mut().enumerate() {
                let mut nr = ring.2 + 95.0 * dt;
                if nr > 110.0 {
                    nr -= 100.0;
                }
                ring.0 = 128.0 + (self.hyperspace_timer * 6.0 + i as f64).sin() * 14.0;
                ring.1 = 96.0 + (self.hyperspace_timer * 5.0 + i as f64).cos() * 14.0;
                ring.2 = nr;
            }
            if self.hyperspace_timer <= 0.0 {
                self.hyperspace_rings.clear();
                self.complete_hyperspace();
            }
            return;
        }

        let ctrl = self.input.poll_flight_controls(ctx);

        if self.laser_cooldown > 0.0 {
            self.laser_cooldown = (self.laser_cooldown - dt).max(0.0);
        }
        if self.firing_laser_frames > 0 {
            self.firing_laser_frames -= 1;
        }

        if ctrl.fire_laser && self.laser_cooldown <= 0.0 && self.screen_mode == "FLIGHT" {
            let view_dir = self.view_dir.clone();
            let (fired, hit_ship, destroyed) =
                self.bubble.fire_player_laser(&view_dir, &mut self.cmdr, &self.blueprints);
            if fired {
                let ltype = self.cmdr.get_laser(&view_dir).to_string();
                self.laser_cooldown = if ltype != "BEAM_LASER" { 0.14 } else { 0.09 };
                self.firing_laser_frames = 3;
                let snd = match ltype.as_str() {
                    "BEAM_LASER" => "laser_beam",
                    "MILITARY_LASER" => "laser_military",
                    "MINING_LASER" => "laser_mining",
                    _ => "laser_pulse",
                };
                self.sound.play(snd);

                if destroyed {
                    if let Some(ship) = hit_ship {
                        self.sound.play("explosion");
                        self.input.rumble(0.7, 0.9, 240);
                        self.cmdr.score_kills += 1;
                        if ship.blueprint.bounty > 0 {
                            self.cmdr.credits_tenths += ship.blueprint.bounty;
                            let b_str = format!("{:.1} Cr", ship.blueprint.bounty as f64 / 10.0);
                            self.show_message(
                                format!("{} DESTROYED (+{})", ship.blueprint.name.to_uppercase(), b_str),
                                2.6,
                            );
                        }
                        if self.cmdr.score_kills % 256 == 0 {
                            self.show_message("RIGHT ON COMMANDER!", 2.6);
                        }
                    }
                } else if hit_ship.is_some() {
                    self.sound.play("hit_enemy");
                    self.input.rumble(0.2, 0.35, 65);
                }
            }
        }

        let events = self.bubble.update(
            dt,
            ctrl.roll,
            ctrl.pitch,
            ctrl.speed_delta,
            &mut self.cmdr,
            &self.blueprints,
        );

        if events.docked {
            self.complete_docking();
            return;
        }

        if events.player_died {
            self.sound.play("explosion");
            self.input.rumble(1.0, 1.0, 600);
            self.docked = true;
            self.screen_mode = "TITLE".to_string();
            self.cmdr = Commander::default();
            self.galaxy = build_galaxy(1);
            let cs = self.current_system();
            self.market_quantities = generate_market(&cs, self.cmdr.market_fluct).1;
            self.bubble = SpaceBubble::new(&self.cmdr, cs, false, &self.blueprints);
            self.show_message("GAME OVER - PRESS SPACE OR X", 2.6);
            return;
        }

        if events.shield_hit {
            self.sound.play("shield_hit");
            self.input.rumble(0.55, 0.75, 110);
        }

        if let Some(scooped) = events.scooped {
            self.sound.play("scoop");
            self.input.rumble(0.25, 0.4, 90);
            self.show_message(scooped, 2.6);
        }

        if events.destroyed_name.is_some() {
            self.sound.play("explosion");
            self.input.rumble(0.65, 0.85, 220);
            if events.bounty_earned > 0 {
                self.show_message(format!("BOUNTY: {:.1} Cr", events.bounty_earned as f64 / 10.0), 2.6);
            }
        }

        if let Some(msg) = events.message {
            self.sound.play("warning");
            self.show_message(msg, 2.6);
        }
    }

    fn render_all(&mut self, ctx: &egui::Context, painter: &egui::Painter, game_rect: Rect) {
        let cs = self.current_system();
        let ts = self.target_system();

        match self.screen_mode.as_str() {
            "TITLE" => {
                let ship_key = TITLE_PARADE_SHIPS[self.title_ship_idx];
                let bp = self.blueprints[ship_key].clone();
                let z = self.title_ship_z.max(bp.size_radius * 2.1);
                let cname = self.input.connected_name.clone();
                let bmsg = self.banner_message.clone();
                self.renderer.render_title_screen(
                    painter,
                    game_rect,
                    &bp,
                    (0.0, 0.0, z),
                    self.title_ship_orient,
                    &cname,
                    &bmsg,
                );
            }
            "FLIGHT" => {
                let rings = if self.hyperspace_timer > 0.0 {
                    Some(self.hyperspace_rings.as_slice())
                } else {
                    None
                };
                self.renderer.render_space_view(
                    painter,
                    game_rect,
                    &self.bubble,
                    &self.cmdr,
                    &self.view_dir,
                    self.firing_laser_frames,
                    rings,
                );
            }
            "STATUS" => {
                let cond = if self.docked {
                    "DOCKED"
                } else {
                    self.bubble.condition_status()
                };
                self.renderer
                    .render_commander_status(painter, game_rect, &self.cmdr, &cs, &ts, cond);
            }
            "BUY" => {
                self.renderer.render_market_screen(
                    painter,
                    game_rect,
                    &cs,
                    &self.cmdr,
                    "BUY",
                    self.menu_cursor,
                    &self.market_quantities,
                );
            }
            "SELL" => {
                self.renderer.render_market_screen(
                    painter,
                    game_rect,
                    &cs,
                    &self.cmdr,
                    "SELL",
                    self.menu_cursor,
                    &self.market_quantities,
                );
            }
            "MARKET_PRICES" => {
                self.renderer.render_market_screen(
                    painter,
                    game_rect,
                    &cs,
                    &self.cmdr,
                    "PRICES",
                    0,
                    &self.market_quantities,
                );
            }
            "INVENTORY" => {
                self.renderer.render_inventory(painter, game_rect, &self.cmdr);
            }
            "EQUIP" => {
                self.renderer.render_equip_ship(
                    painter,
                    game_rect,
                    &cs,
                    &self.cmdr,
                    self.menu_cursor,
                    self.pending_laser_key.as_deref(),
                );
            }
            "SYSTEM_DATA" => {
                self.renderer.render_system_data(painter, game_rect, &ts);
            }
            "SHORT_CHART" => {
                self.renderer.render_short_range_chart(
                    painter,
                    game_rect,
                    &self.galaxy,
                    &self.cmdr,
                    self.chart_cursor_x,
                    self.chart_cursor_y,
                );
            }
            "LONG_CHART" => {
                let q = if self.chart_search_active {
                    self.chart_search_text.as_str()
                } else {
                    ""
                };
                self.renderer.render_long_range_chart(
                    painter,
                    game_rect,
                    &self.galaxy,
                    &self.cmdr,
                    self.chart_cursor_x,
                    self.chart_cursor_y,
                    q,
                );
            }
            "SAVE_LOAD" => {
                self.renderer.render_save_load_menu(
                    painter,
                    game_rect,
                    &self.save_files,
                    self.menu_cursor,
                    &self.save_status_msg,
                );
            }
            "MISSION" => {
                let bp = self.mission_ship_code.map(|c| self.blueprints[c].clone());
                self.renderer.render_mission_briefing(
                    painter,
                    game_rect,
                    &self.mission_title,
                    &self.mission_lines,
                    bp.as_ref(),
                    self.lab_orient,
                );
            }
            "LAB" => {
                let fps_str = if self.authentic_bbc_fps {
                    "BBC 2MHz (15 FPS)"
                } else {
                    "Modern 60fps"
                };
                let code = ALL_SHIP_KEYS[self.lab_ship_idx];
                let cname = self.input.connected_name.clone();
                self.renderer.render_lab_overlay(
                    painter,
                    game_rect,
                    self.lab_cursor,
                    code,
                    self.lab_orient,
                    fps_str,
                    &cname,
                    &self.blueprints,
                );
            }
            _ => {}
        }

        if !self.banner_message.is_empty() && self.screen_mode != "TITLE" {
            let bmsg = self.banner_message.clone();
            self.renderer.render_in_flight_banner(painter, game_rect, &bmsg);
        }

        self.renderer
            .render_dashboard(painter, game_rect, &self.bubble, &self.cmdr);

        // If in BBC 1984 mode, blit the 256x248 software framebuffer into game_rect
        self.renderer.present_bbc_framebuffer(ctx, painter, game_rect);
    }
}

impl eframe::App for EliteGame {
    fn ui(&mut self, ui: &mut Ui, _frame: &mut eframe::Frame) {
        let ctx = ui.ctx().clone();
        let now = Instant::now();
        let dt = now
            .duration_since(self.last_frame_instant)
            .as_secs_f64()
            .min(0.08);
        self.last_frame_instant = now;

        // Poll gamepad hotplug & button events
        let (hotplug_msg, joy_buttons) = self.input.poll_gamepad_events();
        if let Some(msg) = hotplug_msg {
            self.show_message(msg, 3.0);
            self.sound.play("beep");
        }
        for b in joy_buttons {
            self.handle_joybutton(b);
        }

        // Compute layout rectangles inside the window
        let win_rect = ui.max_rect();
        ui.painter().rect_filled(win_rect, 0.0, Color32::BLACK);

        let strip_h = if self.show_key_strip {
            FunctionKeyStrip::STRIP_HEIGHT
        } else {
            0.0
        };
        let logical_w = 1024.0;
        let logical_h = 992.0 + strip_h;
        let scale = (win_rect.width() / logical_w)
            .min(win_rect.height() / logical_h)
            .max(0.1);

        let target_w = logical_w * scale;
        let target_h = logical_h * scale;
        let ox = win_rect.left() + (win_rect.width() - target_w) * 0.5;
        let oy = win_rect.top() + (win_rect.height() - target_h) * 0.5;

        let game_rect = Rect::from_min_size(Pos2::new(ox, oy), egui::vec2(1024.0 * scale, 992.0 * scale));
        let strip_rect = Rect::from_min_size(
            Pos2::new(ox, oy + 992.0 * scale),
            egui::vec2(1024.0 * scale, strip_h * scale),
        );

        // Handle keyboard & mouse events
        let mut key_events = Vec::new();
        let mut text_events = Vec::new();
        let mut pointer_pos: Option<Pos2> = None;
        let mut primary_clicked = false;

        ctx.input(|i| {
            pointer_pos = i.pointer.hover_pos();
            primary_clicked = i.pointer.primary_clicked();
            for ev in &i.events {
                match ev {
                    Event::Key {
                        key,
                        pressed: true,
                        repeat: false,
                        modifiers,
                        ..
                    } => {
                        key_events.push((*key, modifiers.shift));
                    }
                    Event::Text(t) => {
                        text_events.push(t.clone());
                    }
                    _ => {}
                }
            }
        });

        if self.screen_mode == "LONG_CHART" && self.chart_search_active {
            for t in text_events {
                for ch in t.chars() {
                    if ch.is_ascii_alphabetic() && self.chart_search_text.len() < 12 {
                        self.chart_search_text.push(ch.to_ascii_uppercase());
                    }
                }
            }
        }

        for (key, shift) in key_events {
            self.handle_key_press(key, shift);
        }

        // Mouse hover & click on Function Key Strip
        if self.show_key_strip {
            if let Some(pos) = pointer_pos {
                let lx = (pos.x - ox) / scale;
                let ly = (pos.y - oy) / scale;
                self.hover_strip_btn = FunctionKeyStrip::get_button_at(lx, ly);
                if self.hover_strip_btn.is_some() {
                    ctx.set_cursor_icon(CursorIcon::PointingHand);
                }
                if primary_clicked {
                    if let Some(btn_idx) = self.hover_strip_btn {
                        self.trigger_function_key(btn_idx);
                    }
                }
            } else {
                self.hover_strip_btn = None;
            }
        }

        // Step simulation & render
        self.update_simulation(&ctx, dt);
        let painter = ui.painter().clone();
        self.render_all(&ctx, &painter, game_rect);

        if self.show_key_strip {
            FunctionKeyStrip::render(
                &painter,
                strip_rect,
                scale,
                self.docked,
                &self.screen_mode,
                &self.view_dir,
                self.renderer.hires_mode,
                self.hover_strip_btn,
            );
        }

        let target_fps = if self.authentic_bbc_fps { 15 } else { 60 };
        ctx.request_repaint_after(Duration::from_millis(1000 / target_fps));
    }
}
