//! Sony PS5 DualSense Controller & BBC Model B Keyboard Input Manager.

use eframe::egui::{self, Key};
use std::ffi::CStr;

#[repr(C)]
#[derive(Clone, Copy)]
struct EliteGamepadRaw {
    connected: i32,
    name: [u8; 64],
    lx: f32,
    ly: f32,
    rx: f32,
    ry: f32,
    l2: f32,
    r2: f32,
    buttons: u32,
}

impl Default for EliteGamepadRaw {
    fn default() -> Self {
        Self {
            connected: 0,
            name: [0; 64],
            lx: 0.0,
            ly: 0.0,
            rx: 0.0,
            ry: 0.0,
            l2: 0.0,
            r2: 0.0,
            buttons: 0,
        }
    }
}

#[cfg(target_os = "macos")]
extern "C" {
    fn elite_poll_gamepad(out_state: *mut EliteGamepadRaw);
}

#[derive(Clone, Debug, Default)]
pub struct ControlState {
    pub roll: f64,
    pub pitch: f64,
    pub speed_delta: f64,
    pub fire_laser: bool,
    pub controller_name: String,
    pub controller_connected: bool,
}

pub struct InputController {
    pub invert_pitch_stick: bool,
    pub rumble_enabled: bool,
    prev_connected: bool,
    prev_buttons: u32,
    last_raw: EliteGamepadRaw,
    pub connected_name: String,
}

impl InputController {
    const DEADZONE: f64 = 0.14;

    pub fn new() -> Self {
        let mut ctrl = Self {
            invert_pitch_stick: false,
            rumble_enabled: true,
            prev_connected: false,
            prev_buttons: 0,
            last_raw: EliteGamepadRaw::default(),
            connected_name: String::new(),
        };
        let _ = ctrl.poll_gamepad_events();
        ctrl
    }

    fn apply_deadzone(&self, val: f64) -> f64 {
        if val.abs() < Self::DEADZONE {
            return 0.0;
        }
        let sign = if val > 0.0 { 1.0 } else { -1.0 };
        let norm = (val.abs() - Self::DEADZONE) / (1.0 - Self::DEADZONE);
        sign * norm.powf(1.35)
    }

    pub fn rumble(&self, _low_freq: f64, _high_freq: f64, _duration_ms: u32) {
        // Optional haptic hook
    }

    /// Polls the gamepad for hotplug messages and newly pressed buttons (0..15).
    pub fn poll_gamepad_events(&mut self) -> (Option<String>, Vec<usize>) {
        let mut raw = EliteGamepadRaw::default();
        #[cfg(target_os = "macos")]
        unsafe {
            elite_poll_gamepad(&mut raw);
        }

        let is_conn = raw.connected != 0;
        let mut hotplug_msg = None;

        if is_conn {
            let cstr = CStr::from_bytes_until_nul(&raw.name).unwrap_or_default();
            self.connected_name = cstr.to_string_lossy().into_owned();
        } else {
            self.connected_name.clear();
        }

        if is_conn && !self.prev_connected {
            hotplug_msg = Some(format!("CONTROLLER READY: {}", self.connected_name.to_uppercase()));
        } else if !is_conn && self.prev_connected {
            hotplug_msg = Some("CONTROLLER DISCONNECTED".to_string());
        }

        let mut pressed_buttons = Vec::new();
        if is_conn {
            let newly_pressed = raw.buttons & !self.prev_buttons;
            for b in 0..16 {
                if (newly_pressed & (1u32 << b)) != 0 {
                    pressed_buttons.push(b);
                }
            }
        }

        self.prev_connected = is_conn;
        self.prev_buttons = raw.buttons;
        self.last_raw = raw;

        (hotplug_msg, pressed_buttons)
    }

    pub fn poll_flight_controls(&self, ctx: &egui::Context) -> ControlState {
        let mut state = ControlState {
            controller_name: self.connected_name.clone(),
            controller_connected: self.prev_connected,
            ..Default::default()
        };

        ctx.input(|i| {
            // Roll: '<' (,) or Left, '>' (.) or Right
            if i.key_down(Key::Comma) || i.key_down(Key::ArrowLeft) {
                state.roll -= 1.0;
            }
            if i.key_down(Key::Period) || i.key_down(Key::ArrowRight) {
                state.roll += 1.0;
            }

            // Pitch: 'S' or Up = Dive, 'X' or Down = Climb
            if i.key_down(Key::S) || i.key_down(Key::ArrowUp) {
                state.pitch -= 1.0;
            }
            if i.key_down(Key::X) || i.key_down(Key::ArrowDown) {
                state.pitch += 1.0;
            }

            // Throttle: SPACE = Speed Up, '/' = Slow Down
            if i.key_down(Key::Space) {
                state.speed_delta += 1.0;
            }
            if i.key_down(Key::Slash) {
                state.speed_delta -= 1.0;
            }

            // Fire Laser: 'A'
            if i.key_down(Key::A) {
                state.fire_laser = true;
            }
        });

        // PS5 DualSense Gamepad Flight Controls
        if self.prev_connected {
            let lx = self.apply_deadzone(self.last_raw.lx as f64);
            let ly = self.apply_deadzone(self.last_raw.ly as f64);
            let pitch_input = if self.invert_pitch_stick { -ly } else { ly };
            if lx.abs() > state.roll.abs() {
                state.roll = lx;
            }
            if pitch_input.abs() > state.pitch.abs() {
                state.pitch = pitch_input;
            }

            // Right Stick X (horizontal) for throttle (Right = Accelerate, Left = Decelerate)
            let rx = self.apply_deadzone(self.last_raw.rx as f64);
            if rx.abs() > 0.2 {
                state.speed_delta = rx;
            }

            let l2 = self.last_raw.l2 as f64;
            let r2 = self.last_raw.r2 as f64;
            if r2 > 0.35 {
                state.fire_laser = true;
            }
            if l2 > 0.35 {
                state.speed_delta = -l2;
            }

            let b = self.last_raw.buttons;
            if (b & (1 << 0)) != 0 {
                // Cross (X)
                state.fire_laser = true;
            }
            if (b & (1 << 9)) != 0 {
                // L1 = Decelerate
                state.speed_delta = -1.0;
            }
            if (b & (1 << 10)) != 0 {
                // R1 = Accelerate
                state.speed_delta = 1.0;
            }
        }

        state.roll = state.roll.clamp(-1.0, 1.0);
        state.pitch = state.pitch.clamp(-1.0, 1.0);
        state.speed_delta = state.speed_delta.clamp(-1.0, 1.0);
        state
    }

    pub fn get_chart_cursor_delta(&self, ctx: &egui::Context) -> (f64, f64) {
        let mut dx = 0.0_f64;
        let mut dy = 0.0_f64;

        ctx.input(|i| {
            if i.key_down(Key::ArrowLeft) || i.key_down(Key::Comma) {
                dx -= 1.0;
            }
            if i.key_down(Key::ArrowRight) || i.key_down(Key::Period) {
                dx += 1.0;
            }
            if i.key_down(Key::ArrowUp) || i.key_down(Key::S) {
                dy -= 1.0;
            }
            if i.key_down(Key::ArrowDown) || i.key_down(Key::X) {
                dy += 1.0;
            }
        });

        if self.prev_connected {
            let lx = self.apply_deadzone(self.last_raw.lx as f64);
            let ly = self.apply_deadzone(self.last_raw.ly as f64);
            if lx.abs() > dx.abs() {
                dx = lx;
            }
            if ly.abs() > dy.abs() {
                dy = ly;
            }

            let rx = self.apply_deadzone(self.last_raw.rx as f64);
            let ry = self.apply_deadzone(self.last_raw.ry as f64);
            if rx.abs() > dx.abs() {
                dx = rx;
            }
            if ry.abs() > dy.abs() {
                dy = ry;
            }

            let b = self.last_raw.buttons;
            if (b & (1 << 11)) != 0 {
                dy = -1.0;
            }
            if (b & (1 << 12)) != 0 {
                dy = 1.0;
            }
            if (b & (1 << 13)) != 0 {
                dx = -1.0;
            }
            if (b & (1 << 14)) != 0 {
                dx = 1.0;
            }
        }

        (dx, dy)
    }
}
