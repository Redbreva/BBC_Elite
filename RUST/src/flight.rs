//! 3D Space Flight Simulation, AI Tactics (TACTICS), Stardust (STARS),
//! Solar Corona Fuel Scooping, Cargo Scooping, and Station Docking.

use crate::commander::{laser_power, Commander};
use crate::galaxy::{PlanetarySystem, COMMODITIES};
use crate::math3d::{
    rotate_point_by_player, vec_add, vec_dot, vec_length, vec_normalize, vec_scale, vec_sub,
    Orientation, Vec3,
};
use crate::ships_data::ShipBlueprint;
use std::collections::HashMap;
use std::f64::consts::PI;

#[derive(Clone, Debug)]
pub struct ExplosionCloud {
    pub pos: Vec3,
    pub particles: Vec<(Vec3, Vec3)>, // (offset, velocity)
    pub age: f64,
    pub duration: f64,
}

#[derive(Clone, Debug)]
pub struct ShipInstance {
    pub uid: u32,
    pub blueprint: ShipBlueprint,
    pub pos: Vec3,
    pub orient: Orientation,
    pub speed: f64,
    pub roll_rate: f64,
    pub pitch_rate: f64,
    pub energy: i32,
    pub missiles: i32,
    pub hostile: bool,
    pub firing_laser_timer: f64,
    pub ecm_immune: bool,
    pub cargo_commodity: Option<u32>,
}

impl ShipInstance {
    pub fn role(&self) -> &'static str {
        self.blueprint.role
    }
}

#[derive(Clone, Debug, Default)]
pub struct FlightEvents {
    pub docked: bool,
    pub player_died: bool,
    pub shield_hit: bool,
    pub scooped: Option<String>,
    pub bounty_earned: i32,
    pub destroyed_name: Option<String>,
    pub message: Option<String>,
    pub ecm_active: bool,
}

pub struct SpaceBubble {
    pub system: PlanetarySystem,
    pub witchspace: bool,
    rng: fastrand::Rng,
    next_uid: u32,

    pub speed: f64,
    pub roll_rate: f64,
    pub pitch_rate: f64,

    pub front_shield: f64,
    pub aft_shield: f64,
    pub energy: f64,
    pub laser_temp: f64,
    pub cabin_temp: f64,
    pub altitude: f64,

    pub missile_state: &'static str, // "NONE", "SEEKING", "LOCKED"
    pub missile_target_uid: Option<u32>,
    pub ecm_timer: f64,
    pub energy_bomb_flash: f64,
    pub docking_computer_on: bool,

    pub planet_pos: Vec3,
    pub planet_radius: f64,
    pub sun_pos: Vec3,
    pub sun_radius: f64,

    pub ships: Vec<ShipInstance>,
    pub explosions: Vec<ExplosionCloud>,
    pub stars: Vec<Vec3>,

    spawn_timer: f64,
    fuel_scoop_accum: f64,
}

impl SpaceBubble {
    pub const MAX_SPEED: f64 = 40.0;
    pub const SAFE_ZONE_DIST: f64 = 2600.0;

    pub fn new(
        cmdr: &Commander,
        system: PlanetarySystem,
        witchspace: bool,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) -> Self {
        let mut rng = fastrand::Rng::new();
        let mut stars = Vec::with_capacity(22);
        for _ in 0..22 {
            stars.push((
                Self::rand_range(&mut rng, -240.0, 240.0),
                Self::rand_range(&mut rng, -180.0, 180.0),
                Self::rand_range(&mut rng, 25.0, 350.0),
            ));
        }

        let mut bubble = Self {
            system,
            witchspace,
            rng,
            next_uid: 1,
            speed: 12.0,
            roll_rate: 0.0,
            pitch_rate: 0.0,
            front_shield: 255.0,
            aft_shield: 255.0,
            energy: 255.0,
            laser_temp: 0.0,
            cabin_temp: 30.0,
            altitude: 255.0,
            missile_state: "NONE",
            missile_target_uid: None,
            ecm_timer: 0.0,
            energy_bomb_flash: 0.0,
            docking_computer_on: false,
            planet_pos: (0.0, -900.0, 6200.0),
            planet_radius: 1250.0,
            sun_pos: (-4500.0, 2200.0, -8800.0),
            sun_radius: 1150.0,
            ships: Vec::new(),
            explosions: Vec::new(),
            stars,
            spawn_timer: 6.5,
            fuel_scoop_accum: 0.0,
        };

        if witchspace {
            bubble.planet_pos = (0.0, 0.0, 999999.0);
            bubble.sun_pos = (0.0, 0.0, -999999.0);
            bubble.spawn_ship("THARGOID", Some((220.0, 60.0, 1600.0)), Some(true), None, cmdr, blueprints);
            bubble.spawn_ship("THARGOID", Some((-280.0, -90.0, 2100.0)), Some(true), None, cmdr, blueprints);
        } else {
            bubble.spawn_station_on_launch(blueprints);
        }

        bubble
    }

    fn rand_range(rng: &mut fastrand::Rng, low: f64, high: f64) -> f64 {
        low + rng.f64() * (high - low)
    }

    fn station_blueprint_code(&self) -> &'static str {
        if self.system.display_tech_level() >= 10 {
            "DODO"
        } else {
            "CORIOLIS"
        }
    }

    fn alloc_uid(&mut self) -> u32 {
        let uid = self.next_uid;
        self.next_uid += 1;
        uid
    }

    fn spawn_station_on_launch(&mut self, blueprints: &HashMap<&'static str, ShipBlueprint>) {
        let code = self.station_blueprint_code();
        let bp = blueprints[code].clone();
        let uid = self.alloc_uid();
        let station = ShipInstance {
            uid,
            blueprint: bp,
            pos: (0.0, 0.0, -340.0),
            orient: Orientation::default(),
            speed: 0.0,
            roll_rate: 0.35,
            pitch_rate: 0.0,
            energy: 255,
            missiles: 0,
            hostile: false,
            firing_laser_timer: 0.0,
            ecm_immune: false,
            cargo_commodity: None,
        };
        self.ships.push(station);
    }

    pub fn setup_arrival_from_hyperspace(
        &mut self,
        cmdr: &Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) {
        self.ships.clear();
        self.explosions.clear();
        self.planet_pos = (0.0, 180.0, 5600.0);
        self.sun_pos = (3600.0, -1400.0, 7400.0);
        self.speed = 16.0;
        self.docking_computer_on = false;

        if (cmdr.mission1_stage == 1 || cmdr.mission1_stage == 2)
            && ((cmdr.galaxy_num == 1 && cmdr.curr_system == 36)
                || (cmdr.galaxy_num == 2 && cmdr.curr_system == 36))
        {
            self.spawn_ship(
                "CONSTRICTOR",
                Some((0.0, 40.0, 1450.0)),
                Some(true),
                None,
                cmdr,
                blueprints,
            );
        } else if self.rng.f64() < 0.55 {
            let x = Self::rand_range(&mut self.rng, -450.0, 450.0);
            let y = Self::rand_range(&mut self.rng, -250.0, 250.0);
            self.spawn_ship(
                "ASTEROID",
                Some((x, y, 1750.0)),
                Some(false),
                None,
                cmdr,
                blueprints,
            );
        }
    }

    pub fn get_station(&self) -> Option<&ShipInstance> {
        self.ships.iter().find(|s| s.role() == "station")
    }

    pub fn in_safe_zone(&self) -> bool {
        if let Some(st) = self.get_station() {
            vec_length(st.pos) < Self::SAFE_ZONE_DIST
        } else {
            false
        }
    }

    pub fn condition_status(&self) -> &'static str {
        if self.ships.iter().any(|s| s.hostile) {
            "RED"
        } else if !self.ships.is_empty() {
            "YELLOW"
        } else {
            "GREEN"
        }
    }

    pub fn mass_locked(&self) -> bool {
        if self.witchspace || self.in_safe_zone() {
            return true;
        }
        if vec_length(self.planet_pos) < 2400.0 || vec_length(self.sun_pos) < 2400.0 {
            return true;
        }
        self.ships.iter().any(|s| vec_length(s.pos) < 2800.0)
    }

    pub fn spawn_ship(
        &mut self,
        blueprint_code: &str,
        pos: Option<Vec3>,
        hostile: Option<bool>,
        cargo_commodity: Option<u32>,
        cmdr: &Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) -> ShipInstance {
        let bp = blueprints[blueprint_code].clone();
        let pos = pos.unwrap_or_else(|| {
            let angle = Self::rand_range(&mut self.rng, 0.0, 2.0 * PI);
            let r = Self::rand_range(&mut self.rng, 120.0, 420.0);
            let z = Self::rand_range(&mut self.rng, 1100.0, 1950.0);
            (r * angle.cos(), r * angle.sin(), z)
        });

        let mut orient = Orientation::default();
        let p = Self::rand_range(&mut self.rng, -0.8, 0.8);
        let r = Self::rand_range(&mut self.rng, -1.5, 1.5);
        let y = Self::rand_range(&mut self.rng, -0.8, 0.8);
        orient.rotate_local(p, r, y);

        let is_hostile = hostile.unwrap_or_else(|| {
            let mut h = matches!(bp.role, "pirate" | "thargoid" | "thargon" | "boss");
            if bp.role == "cop" && cmdr.legal_status >= 40 {
                h = true;
            }
            if bp.role == "bounty_hunter" && cmdr.legal_status >= 20 {
                h = true;
            }
            h
        });

        let uid = self.alloc_uid();
        let roll_rate = if bp.role == "station" {
            0.35
        } else {
            Self::rand_range(&mut self.rng, -0.25, 0.25)
        };
        let ecm_immune = matches!(bp.id_code, "CONSTRICTOR" | "COUGAR" | "THARGOID");
        let speed = bp.max_speed * if bp.max_speed > 0.0 { 0.65 } else { 0.0 };
        let energy = bp.energy;
        let missiles = bp.missiles;

        let ship = ShipInstance {
            uid,
            blueprint: bp,
            pos,
            orient,
            speed,
            roll_rate,
            pitch_rate: 0.0,
            energy,
            missiles,
            hostile: is_hostile,
            firing_laser_timer: 0.0,
            ecm_immune,
            cargo_commodity,
        };
        self.ships.push(ship.clone());
        ship
    }

    pub fn trigger_energy_bomb(&mut self) -> Vec<(&'static str, i32)> {
        self.energy_bomb_flash = 0.45;
        let mut destroyed = Vec::new();
        let mut survivors = Vec::new();
        let old_ships = std::mem::take(&mut self.ships);
        for s in old_ships {
            if s.role() == "station" || s.blueprint.id_code == "CONSTRICTOR" {
                survivors.push(s);
            } else {
                self.create_explosion(&s);
                if s.blueprint.bounty > 0 {
                    destroyed.push((s.blueprint.name, s.blueprint.bounty));
                }
            }
        }
        self.ships = survivors;
        destroyed
    }

    fn create_explosion(&mut self, ship: &ShipInstance) {
        let mut particles = Vec::new();
        for &lv in &ship.blueprint.vertices {
            let wv = ship.orient.local_to_world(lv);
            for _ in 0..2 {
                let vel = (
                    wv.0 * Self::rand_range(&mut self.rng, 1.2, 2.8)
                        + Self::rand_range(&mut self.rng, -45.0, 45.0),
                    wv.1 * Self::rand_range(&mut self.rng, 1.2, 2.8)
                        + Self::rand_range(&mut self.rng, -45.0, 45.0),
                    wv.2 * Self::rand_range(&mut self.rng, 1.2, 2.8)
                        + Self::rand_range(&mut self.rng, -45.0, 45.0),
                );
                particles.push((wv, vel));
            }
        }
        self.explosions.push(ExplosionCloud {
            pos: ship.pos,
            particles,
            age: 0.0,
            duration: 1.35,
        });
    }

    pub fn fire_player_laser(
        &mut self,
        view_dir: &str,
        cmdr: &mut Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) -> (bool, Option<ShipInstance>, bool) {
        let laser_type = cmdr.get_laser(view_dir).to_string();
        let power = laser_power(&laser_type);
        if power <= 0 || self.laser_temp >= 242.0 {
            return (false, None, false);
        }

        let heat_cost = if laser_type != "MILITARY_LASER" { 9.5 } else { 7.0 };
        self.laser_temp = (self.laser_temp + heat_cost).min(255.0);

        let mut best_idx: Option<usize> = None;
        let mut best_z = 999999.0;

        for (idx, s) in self.ships.iter().enumerate() {
            let (mut vx, vy, mut vz) = s.pos;
            match view_dir {
                "REAR" => {
                    vx = -vx;
                    vz = -vz;
                }
                "LEFT" => {
                    let old_vx = vx;
                    vx = vz;
                    vz = -old_vx;
                }
                "RIGHT" => {
                    let old_vx = vx;
                    vx = -vz;
                    vz = old_vx;
                }
                _ => {}
            }

            if vz <= 25.0 || vz > 3200.0 {
                continue;
            }

            let perp_dist = vx.hypot(vy);
            let hit_radius = s.blueprint.size_radius * 1.12 + 12.0;
            if perp_dist <= hit_radius && vz < best_z {
                best_z = vz;
                best_idx = Some(idx);
            }
        }

        let Some(idx) = best_idx else {
            return (true, None, false);
        };

        let mut dmg = power * 5;
        if laser_type == "MINING_LASER" && self.ships[idx].role() == "asteroid" {
            dmg = 45;
        }
        if self.ships[idx].blueprint.id_code == "CONSTRICTOR" && laser_type == "PULSE_LASER" {
            dmg = 0;
        }

        if self.ships[idx].role() == "station" {
            cmdr.legal_status = (cmdr.legal_status + 15).min(255);
            for s in &mut self.ships {
                if s.role() == "cop" {
                    s.hostile = true;
                }
            }
            let cop_count = self.ships.iter().filter(|s| s.role() == "cop").count();
            let hit_copy = self.ships[idx].clone();
            if cop_count < 3 {
                self.spawn_ship("VIPER", Some((0.0, 0.0, -360.0)), Some(true), None, cmdr, blueprints);
            }
            return (true, Some(hit_copy), false);
        }

        self.ships[idx].hostile = true;
        if matches!(self.ships[idx].role(), "trader" | "shuttle" | "cop") {
            cmdr.legal_status = (cmdr.legal_status + 4).min(255);
        }

        self.ships[idx].energy -= dmg;
        let hit_copy = self.ships[idx].clone();
        if self.ships[idx].energy <= 0 {
            let uid = self.ships[idx].uid;
            self.destroy_ship_by_uid(uid, cmdr, blueprints);
            return (true, Some(hit_copy), true);
        }

        (true, Some(hit_copy), false)
    }

    fn destroy_ship_by_uid(
        &mut self,
        uid: u32,
        cmdr: &mut Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) {
        let Some(pos_idx) = self.ships.iter().position(|s| s.uid == uid) else {
            return;
        };
        let ship = self.ships.remove(pos_idx);
        self.create_explosion(&ship);

        if self.missile_target_uid == Some(ship.uid) {
            self.missile_target_uid = None;
            if self.missile_state == "LOCKED" {
                self.missile_state = "NONE";
            }
        }

        if ship.blueprint.id_code == "ASTEROID" {
            let count = self.rng.usize(2..=4);
            for _ in 0..count {
                let offset = (
                    Self::rand_range(&mut self.rng, -40.0, 40.0),
                    Self::rand_range(&mut self.rng, -40.0, 40.0),
                    Self::rand_range(&mut self.rng, -40.0, 40.0),
                );
                self.spawn_ship("SPLINTER", Some(vec_add(ship.pos, offset)), None, None, cmdr, blueprints);
            }
            if self.rng.f64() < 0.45 {
                self.spawn_ship("BOULDER", Some(ship.pos), None, None, cmdr, blueprints);
            }
        } else if ship.blueprint.id_code == "BOULDER" {
            self.spawn_ship("SPLINTER", Some(ship.pos), None, None, cmdr, blueprints);
        } else if matches!(ship.role(), "trader" | "pirate" | "bounty_hunter" | "boss") {
            if self.rng.f64() < 0.60 {
                let offset = (
                    Self::rand_range(&mut self.rng, -25.0, 25.0),
                    Self::rand_range(&mut self.rng, -25.0, 25.0),
                    Self::rand_range(&mut self.rng, -25.0, 25.0),
                );
                self.spawn_ship("CARGO", Some(vec_add(ship.pos, offset)), None, None, cmdr, blueprints);
            }
            if self.rng.f64() < 0.45 {
                let offset = (
                    Self::rand_range(&mut self.rng, -30.0, 30.0),
                    Self::rand_range(&mut self.rng, -30.0, 30.0),
                    Self::rand_range(&mut self.rng, -30.0, 30.0),
                );
                self.spawn_ship("PLATE", Some(vec_add(ship.pos, offset)), None, None, cmdr, blueprints);
            }
            if self.rng.f64() < 0.20 {
                self.spawn_ship("ESCAPE_POD", Some(ship.pos), None, None, cmdr, blueprints);
            }
        }

        if ship.blueprint.id_code == "CONSTRICTOR" {
            cmdr.mission1_stage = 3;
        }
    }

    pub fn launch_player_missile(
        &mut self,
        cmdr: &mut Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) -> Option<ShipInstance> {
        if cmdr.missiles <= 0 || self.missile_state != "LOCKED" || self.missile_target_uid.is_none() {
            return None;
        }
        let target_uid = self.missile_target_uid?;
        let target = self.ships.iter().find(|s| s.uid == target_uid)?.clone();

        cmdr.missiles -= 1;
        self.missile_state = "NONE";
        self.missile_target_uid = None;

        let uid = self.alloc_uid();
        let mis = ShipInstance {
            uid,
            blueprint: blueprints["MISSILE"].clone(),
            pos: (0.0, -14.0, 45.0),
            orient: Orientation::default(),
            speed: 46.0,
            roll_rate: 0.0,
            pitch_rate: 0.0,
            energy: 20,
            missiles: 0,
            hostile: false,
            firing_laser_timer: 0.0,
            ecm_immune: false,
            cargo_commodity: Some(target.uid),
        };
        self.ships.push(mis);
        Some(target)
    }

    pub fn update(
        &mut self,
        dt: f64,
        roll_input: f64,
        pitch_input: f64,
        speed_delta: f64,
        cmdr: &mut Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) -> FlightEvents {
        let mut events = FlightEvents {
            ecm_active: self.ecm_timer > 0.0,
            ..Default::default()
        };

        self.roll_rate = roll_input;
        self.pitch_rate = pitch_input;
        if speed_delta.abs() > 0.01 {
            self.speed = (self.speed + speed_delta * 26.0 * dt).clamp(1.0, Self::MAX_SPEED);
        }

        if self.docking_computer_on {
            if self.update_docking_computer(dt) {
                events.docked = true;
                return events;
            }
        }

        let roll_ang = self.roll_rate * 1.95 * dt;
        let pitch_ang = self.pitch_rate * 1.55 * dt;
        let forward_step = self.speed * 18.0 * dt;

        self.laser_temp = (self.laser_temp - 28.0 * dt).max(0.0);
        if self.ecm_timer > 0.0 {
            self.ecm_timer = (self.ecm_timer - dt).max(0.0);
            self.energy = (self.energy - 12.0 * dt).max(0.0);
        }
        if self.energy_bomb_flash > 0.0 {
            self.energy_bomb_flash = (self.energy_bomb_flash - dt).max(0.0);
        }

        let recharge_rate = if cmdr.naval_energy_unit {
            22.0
        } else if cmdr.extra_energy_unit {
            14.0
        } else {
            7.0
        };
        self.energy = (self.energy + recharge_rate * dt).min(255.0);
        if self.front_shield < 255.0 && self.energy > 32.0 {
            let delta = (255.0 - self.front_shield).min(12.0 * dt);
            self.front_shield += delta;
            self.energy -= delta * 0.35;
        }
        if self.aft_shield < 255.0 && self.energy > 32.0 {
            let delta = (255.0 - self.aft_shield).min(12.0 * dt);
            self.aft_shield += delta;
            self.energy -= delta * 0.35;
        }

        // Move Planet & Sun relative to player
        if !self.witchspace {
            let (px, py, mut pz) = self.planet_pos;
            pz -= forward_step;
            self.planet_pos = rotate_point_by_player((px, py, pz), roll_ang, pitch_ang);

            let (sx, sy, mut sz) = self.sun_pos;
            sz -= forward_step;
            self.sun_pos = rotate_point_by_player((sx, sy, sz), roll_ang, pitch_ang);

            let p_dist = (vec_length(self.planet_pos) - self.planet_radius).max(0.0);
            let s_dist = (vec_length(self.sun_pos) - self.sun_radius).max(0.0);
            let min_surf = p_dist.min(s_dist);
            self.altitude = ((min_surf / 2200.0) * 255.0).clamp(0.0, 255.0);

            if s_dist < 1400.0 {
                self.cabin_temp = (30.0 + (1.0 - s_dist / 1400.0) * 245.0).min(255.0);
                if cmdr.fuel_scoops && self.cabin_temp > 155.0 && cmdr.fuel_tenths < cmdr.max_fuel_tenths {
                    self.fuel_scoop_accum += dt * 4.5;
                    if self.fuel_scoop_accum >= 1.0 {
                        self.fuel_scoop_accum -= 1.0;
                        cmdr.fuel_tenths = (cmdr.fuel_tenths + 1).min(cmdr.max_fuel_tenths);
                        events.scooped = Some("FUEL SCOOPED".to_string());
                    }
                }
            } else {
                self.cabin_temp = (self.cabin_temp - 35.0 * dt).max(30.0);
            }

            if self.altitude <= 1.0 || self.cabin_temp >= 254.0 {
                events.player_died = true;
                return events;
            }

            if self.get_station().is_none() && p_dist < 2400.0 {
                let code = self.station_blueprint_code();
                let mut st_orient = Orientation {
                    nosev: vec_normalize(self.planet_pos),
                    ..Default::default()
                };
                st_orient.tidy();
                let uid = self.alloc_uid();
                self.ships.push(ShipInstance {
                    uid,
                    blueprint: blueprints[code].clone(),
                    pos: (
                        self.planet_pos.0 * 0.35,
                        self.planet_pos.1 * 0.35 + 220.0,
                        1950.0,
                    ),
                    orient: st_orient,
                    speed: 0.0,
                    roll_rate: 0.35,
                    pitch_rate: 0.0,
                    energy: 255,
                    missiles: 0,
                    hostile: false,
                    firing_laser_timer: 0.0,
                    ecm_immune: false,
                    cargo_commodity: None,
                });
            }
        }

        // Update Stardust particles
        for i in 0..self.stars.len() {
            let (sx, sy, mut sz) = self.stars[i];
            sz -= forward_step * 0.45;
            let (mut sx, mut sy, mut sz) = rotate_point_by_player((sx, sy, sz), roll_ang, pitch_ang);
            if sz < 20.0 {
                sz += 320.0;
                sx = Self::rand_range(&mut self.rng, -220.0, 220.0);
                sy = Self::rand_range(&mut self.rng, -160.0, 160.0);
            } else if sz > 350.0 {
                sz -= 320.0;
            }
            if sx.abs() > 250.0 {
                sx = -sx * 0.9;
            }
            if sy.abs() > 190.0 {
                sy = -sy * 0.9;
            }
            self.stars[i] = (sx, sy, sz);
        }

        // Missile Seeking Lock Check
        if self.missile_state == "SEEKING" {
            for s in &self.ships {
                if s.role() == "station" {
                    continue;
                }
                if s.pos.2 > 40.0 && s.pos.0.hypot(s.pos.1) < s.blueprint.size_radius * 1.6 + 28.0 {
                    self.missile_state = "LOCKED";
                    self.missile_target_uid = Some(s.uid);
                    events.message = Some(format!("TARGET LOCKED: {}", s.blueprint.name.to_uppercase()));
                    break;
                }
            }
        }

        // Update all ships in the local bubble
        let ship_uids: Vec<u32> = self.ships.iter().map(|s| s.uid).collect();
        let mut uids_to_remove: Vec<u32> = Vec::new();

        for uid in ship_uids {
            let Some(idx) = self.ships.iter().position(|s| s.uid == uid) else {
                continue;
            };

            if self.ships[idx].firing_laser_timer > 0.0 {
                self.ships[idx].firing_laser_timer = (self.ships[idx].firing_laser_timer - dt).max(0.0);
            }

            let (sx, sy, mut sz) = self.ships[idx].pos;
            sz -= forward_step;
            self.ships[idx].pos = rotate_point_by_player((sx, sy, sz), roll_ang, pitch_ang);
            self.ships[idx].orient.sidev =
                rotate_point_by_player(self.ships[idx].orient.sidev, roll_ang, pitch_ang);
            self.ships[idx].orient.roofv =
                rotate_point_by_player(self.ships[idx].orient.roofv, roll_ang, pitch_ang);
            self.ships[idx].orient.nosev =
                rotate_point_by_player(self.ships[idx].orient.nosev, roll_ang, pitch_ang);

            if self.ships[idx].speed > 0.0 {
                let step = self.ships[idx].speed * 18.0 * dt;
                let nosev = self.ships[idx].orient.nosev;
                self.ships[idx].pos = vec_add(self.ships[idx].pos, vec_scale(nosev, step));
            }

            let pr = self.ships[idx].pitch_rate * dt;
            let rr = self.ships[idx].roll_rate * dt;
            self.ships[idx].orient.rotate_local(pr, rr, 0.0);

            // Station Docking & Collision Check
            if self.ships[idx].role() == "station" {
                let pos = self.ships[idx].pos;
                let dist = vec_length(pos);
                let size_r = self.ships[idx].blueprint.size_radius;
                if dist < size_r * 0.92 {
                    let rel_player = (-pos.0, -pos.1, -pos.2);
                    let local_p = self.ships[idx].orient.world_to_local(rel_player);
                    let in_slot_box = local_p.2 > 60.0 && local_p.0.abs() < 48.0 && local_p.1.abs() < 22.0;
                    let approach_cos = self.ships[idx].orient.nosev.2;
                    let roll_align = self.ships[idx].orient.sidev.0.abs();
                    if in_slot_box && approach_cos < -0.72 && roll_align > 0.65 {
                        events.docked = true;
                        return events;
                    } else {
                        events.shield_hit = true;
                        self.apply_player_damage(45.0, true);
                        self.ships[idx].pos = vec_scale(vec_normalize(pos), size_r * 1.15);
                        if self.energy <= 0.0 {
                            events.player_died = true;
                            return events;
                        }
                    }
                }
                continue;
            }

            let s_pos = self.ships[idx].pos;
            let s_role = self.ships[idx].role();
            let s_hostile = self.ships[idx].hostile;
            let s_size_r = self.ships[idx].blueprint.size_radius;
            let s_scoopable = self.ships[idx].blueprint.scoopable;
            let dist = vec_length(s_pos);

            if dist < (s_size_r * 0.85).max(28.0) {
                if s_role == "missile" && s_hostile {
                    events.shield_hit = true;
                    self.apply_player_damage(85.0, s_pos.2 >= 0.0);
                    let s_clone = self.ships[idx].clone();
                    self.create_explosion(&s_clone);
                    uids_to_remove.push(uid);
                    if self.energy <= 0.0 {
                        events.player_died = true;
                        return events;
                    }
                    continue;
                }

                if cmdr.fuel_scoops && s_scoopable && s_pos.1 < 16.0 {
                    let s_clone = self.ships[idx].clone();
                    let scooped_label = self.scoop_object(&s_clone, cmdr);
                    events.scooped = Some(scooped_label);
                    uids_to_remove.push(uid);
                    continue;
                } else if s_role != "missile" {
                    events.shield_hit = true;
                    self.apply_player_damage(35.0, s_pos.2 >= 0.0);
                    self.ships[idx].energy -= 60;
                    if self.ships[idx].energy <= 0 {
                        let bounty = self.ships[idx].blueprint.bounty;
                        let name = self.ships[idx].blueprint.name;
                        self.destroy_ship_by_uid(uid, cmdr, blueprints);
                        if bounty > 0 {
                            cmdr.credits_tenths += bounty;
                            cmdr.score_kills += 1;
                            events.bounty_earned += bounty;
                            events.destroyed_name = Some(name.to_string());
                        }
                    }
                    if self.energy <= 0.0 {
                        events.player_died = true;
                        return events;
                    }
                    continue;
                }
            }

            if dist > 6500.0 && self.ships[idx].blueprint.id_code != "CONSTRICTOR" {
                uids_to_remove.push(uid);
                continue;
            }

            self.run_ai_tactics(uid, dt, &mut events, cmdr, blueprints);
            if self.energy <= 0.0 {
                events.player_died = true;
                return events;
            }
        }

        for r_uid in uids_to_remove {
            if let Some(pos) = self.ships.iter().position(|s| s.uid == r_uid) {
                self.ships.remove(pos);
            }
        }

        // Update Explosion Clouds
        let mut active_explosions = Vec::new();
        for mut exp in std::mem::take(&mut self.explosions) {
            exp.age += dt;
            if exp.age < exp.duration {
                let (ex, ey, mut ez) = exp.pos;
                ez -= forward_step;
                exp.pos = rotate_point_by_player((ex, ey, ez), roll_ang, pitch_ang);
                active_explosions.push(exp);
            }
        }
        self.explosions = active_explosions;

        if !self.in_safe_zone() {
            self.spawn_timer -= dt;
            if self.spawn_timer <= 0.0 {
                self.spawn_timer = Self::rand_range(&mut self.rng, 9.0, 16.0);
                self.spawn_ambient_encounter(cmdr, blueprints);
            }
        }

        events
    }

    fn run_ai_tactics(
        &mut self,
        uid: u32,
        dt: f64,
        events: &mut FlightEvents,
        cmdr: &mut Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) {
        let Some(idx) = self.ships.iter().position(|s| s.uid == uid) else {
            return;
        };

        if self.ecm_timer > 0.0 && self.ships[idx].role() == "missile" && !self.ships[idx].ecm_immune {
            let ship = self.ships.remove(idx);
            self.create_explosion(&ship);
            return;
        }

        // Player-launched missile homing on target ship
        if self.ships[idx].role() == "missile" && !self.ships[idx].hostile {
            if let Some(target_uid) = self.ships[idx].cargo_commodity {
                let Some(t_idx) = self.ships.iter().position(|t| t.uid == target_uid) else {
                    let ship = self.ships.remove(idx);
                    self.create_explosion(&ship);
                    return;
                };
                let target_pos = self.ships[t_idx].pos;
                let target_r = self.ships[t_idx].blueprint.size_radius;
                let target_ecm_immune = self.ships[t_idx].ecm_immune;
                let ship_pos = self.ships[idx].pos;
                let to_target = vec_sub(target_pos, ship_pos);
                let dist = vec_length(to_target);

                if dist < target_r + 26.0 {
                    if target_ecm_immune && self.rng.f64() < 0.5 {
                        self.ecm_timer = 1.2;
                        let ship = self.ships.remove(idx);
                        self.create_explosion(&ship);
                        events.message = Some("E.C.M. JAMMING DETECTED".to_string());
                        return;
                    }
                    self.ships[t_idx].energy -= 180;
                    let target_dead = self.ships[t_idx].energy <= 0;
                    let target_bounty = self.ships[t_idx].blueprint.bounty;
                    let target_name = self.ships[t_idx].blueprint.name;

                    let ship = self.ships.remove(idx);
                    self.create_explosion(&ship);

                    if target_dead {
                        self.destroy_ship_by_uid(target_uid, cmdr, blueprints);
                        cmdr.score_kills += 1;
                        if target_bounty > 0 {
                            cmdr.credits_tenths += target_bounty;
                            events.bounty_earned += target_bounty;
                        }
                        events.destroyed_name = Some(target_name.to_string());
                    }
                    return;
                }
                Self::steer_ship_toward(&mut self.ships[idx], to_target, 2.5);
                return;
            }
        }

        if self.ships[idx].role() == "missile" && self.ships[idx].hostile {
            let pos = self.ships[idx].pos;
            let to_player = (-pos.0, -pos.1, -pos.2);
            Self::steer_ship_toward(&mut self.ships[idx], to_player, 2.2);
            return;
        }

        if matches!(self.ships[idx].role(), "asteroid" | "cargo") {
            return;
        }

        if self.ships[idx].hostile {
            let pos = self.ships[idx].pos;
            let to_player = (-pos.0, -pos.1, -pos.2);
            let dist = vec_length(to_player);
            let dir_to_player = vec_normalize(to_player);

            let target_vec = if dist < 240.0 {
                (dir_to_player.0, -dir_to_player.1, -dir_to_player.2)
            } else {
                dir_to_player
            };

            Self::steer_ship_toward(&mut self.ships[idx], target_vec, 1.0);

            let aim_cos = vec_dot(self.ships[idx].orient.nosev, dir_to_player);
            let l_pow = self.ships[idx].blueprint.laser_power;
            if aim_cos > 0.88 && dist < 1750.0 && l_pow > 0 {
                if self.rng.f64() < 1.8 * dt {
                    self.ships[idx].firing_laser_timer = 0.22;
                    events.shield_hit = true;
                    let dmg = l_pow as f64 * 4.5;
                    self.apply_player_damage(dmg, pos.2 >= 0.0);
                }
            }

            if self.ships[idx].role() == "thargoid" && self.rng.f64() < 0.08 * dt {
                let thargons = self.ships.iter().filter(|s| s.role() == "thargon").count();
                if thargons < 4 {
                    self.spawn_ship("THARGON", Some(pos), Some(true), None, cmdr, blueprints);
                }
            }

            let Some(idx) = self.ships.iter().position(|s| s.uid == uid) else {
                return;
            };
            let in_sz = self.in_safe_zone();
            if !in_sz
                && self.ships[idx].missiles > 0
                && dist > 450.0
                && dist < 2000.0
                && self.rng.f64() < 0.04 * dt
            {
                self.ships[idx].missiles -= 1;
                let ship_orient = self.ships[idx].orient;
                let mis_uid = self.alloc_uid();
                let mis = ShipInstance {
                    uid: mis_uid,
                    blueprint: blueprints["MISSILE"].clone(),
                    pos,
                    orient: ship_orient,
                    speed: 42.0,
                    roll_rate: 0.0,
                    pitch_rate: 0.0,
                    energy: 15,
                    missiles: 0,
                    hostile: true,
                    firing_laser_timer: 0.0,
                    ecm_immune: false,
                    cargo_commodity: None,
                };
                self.ships.push(mis);
                events.message = Some("INCOMING MISSILE!".to_string());
            }
        }
    }

    fn steer_ship_toward(ship: &mut ShipInstance, target_vec: Vec3, turn_mult: f64) {
        let local_t = ship.orient.world_to_local(vec_normalize(target_vec));
        if local_t.0.abs() > 0.08 {
            let roll_dir = if local_t.0 > 0.0 { 1.0 } else { -1.0 };
            ship.roll_rate = roll_dir * ship.blueprint.turn_rate * 1.2 * turn_mult;
        } else {
            ship.roll_rate = 0.0;
        }

        let mut pitch_dir = if local_t.1 > 0.0 { 1.0 } else { -1.0 };
        if local_t.2 < 0.0 && local_t.1.abs() < 0.2 {
            pitch_dir = 1.0;
        }
        ship.pitch_rate = pitch_dir * ship.blueprint.turn_rate * 0.95 * turn_mult;
    }

    fn apply_player_damage(&mut self, dmg: f64, front: bool) {
        if front {
            if self.front_shield >= dmg {
                self.front_shield -= dmg;
            } else {
                let rem = dmg - self.front_shield;
                self.front_shield = 0.0;
                self.energy = (self.energy - rem).max(0.0);
            }
        } else if self.aft_shield >= dmg {
            self.aft_shield -= dmg;
        } else {
            let rem = dmg - self.aft_shield;
            self.aft_shield = 0.0;
            self.energy = (self.energy - rem).max(0.0);
        }
    }

    fn scoop_object(&mut self, ship: &ShipInstance, cmdr: &mut Commander) -> String {
        let code = ship.blueprint.id_code;
        if code == "THARGON" {
            if cmdr.cargo_tonnes_free() > 0 {
                cmdr.cargo[16] += 1;
                return "SCOOPED: ALIEN ITEMS (1t)".to_string();
            }
            return "CARGO BAY FULL".to_string();
        }
        if code == "SPLINTER" || code == "BOULDER" {
            if cmdr.cargo_tonnes_free() > 0 {
                cmdr.cargo[12] += 1;
                return "SCOOPED: MINERALS (1t)".to_string();
            }
            return "CARGO BAY FULL".to_string();
        }
        if code == "PLATE" {
            if cmdr.cargo_tonnes_free() > 0 {
                cmdr.cargo[9] += 1;
                return "SCOOPED: ALLOYS (1t)".to_string();
            }
            return "CARGO BAY FULL".to_string();
        }
        if code == "ESCAPE_POD" {
            if cmdr.cargo_tonnes_free() > 0 {
                cmdr.cargo[3] += 1;
                return "SCOOPED: ESCAPE CAPSULE (SLAVES)".to_string();
            }
            return "CARGO BAY FULL".to_string();
        }

        let good_idx = ship
            .cargo_commodity
            .map(|c| c as usize)
            .unwrap_or_else(|| self.rng.usize(0..=15))
            .min(15);
        let good = &COMMODITIES[good_idx];
        if good.units == 0 && cmdr.cargo_tonnes_free() <= 0 {
            return "CARGO BAY FULL".to_string();
        }
        cmdr.cargo[good_idx] += 1;
        format!("SCOOPED: {} (1{})", good.name.to_uppercase(), good.unit_str())
    }

    fn spawn_ambient_encounter(
        &mut self,
        cmdr: &Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) {
        if self.ships.len() >= 7 {
            return;
        }
        if self.witchspace {
            self.spawn_ship("THARGOID", None, Some(true), None, cmdr, blueprints);
            return;
        }

        let danger = 7_i32 - (self.system.govtype as i32);
        let roll = self.rng.f64();

        if roll < 0.14 * (danger as f64 / 4.0) {
            let pirate_types = [
                "SIDEWINDER",
                "MAMBA",
                "KRAIT",
                "ADDER",
                "GECKO",
                "COBRA_MK1",
                "ASP_MK2",
                "WOLF_MK2",
                "MORAY",
            ];
            let max_c = (danger / 2).clamp(1, 3) as usize;
            let count = self.rng.usize(1..=max_c);
            for _ in 0..count {
                let p_code = pirate_types[self.rng.usize(0..pirate_types.len())];
                self.spawn_ship(p_code, None, Some(true), None, cmdr, blueprints);
            }
        } else if roll < 0.25 {
            let trader_types = ["COBRA_MK3", "PYTHON", "BOA", "ANACONDA", "FER_DE_LANCE"];
            let t_code = trader_types[self.rng.usize(0..trader_types.len())];
            self.spawn_ship(t_code, None, Some(false), None, cmdr, blueprints);
        } else if roll < 0.32 && cmdr.legal_status >= 30 {
            self.spawn_ship("VIPER", None, Some(true), None, cmdr, blueprints);
        } else if roll < 0.36 {
            if self.rng.f64() < 0.18 {
                self.spawn_ship("THARGOID", None, Some(true), None, cmdr, blueprints);
            } else {
                self.spawn_ship("ASTEROID", None, Some(false), None, cmdr, blueprints);
            }
        }
    }

    fn update_docking_computer(&mut self, _dt: f64) -> bool {
        let Some(st) = self.get_station().cloned() else {
            self.docking_computer_on = false;
            return false;
        };

        let dist_to_st = vec_length(st.pos);
        let local_player = st.orient.world_to_local((-st.pos.0, -st.pos.1, -st.pos.2));

        let waypoint = if local_player.2 > 100.0 && local_player.0.abs() < 85.0 && local_player.1.abs() < 85.0 {
            vec_add(st.pos, vec_scale(st.orient.nosev, 90.0))
        } else {
            vec_add(st.pos, vec_scale(st.orient.nosev, 360.0))
        };

        let wp_norm = vec_normalize(waypoint);
        if wp_norm.0.abs() > 0.04 {
            self.roll_rate = if wp_norm.0 > 0.0 { -1.0 } else { 1.0 };
        } else {
            self.roll_rate = -st.orient.sidev.1 * 1.4;
        }

        if wp_norm.1.abs() > 0.03 || wp_norm.2 < 0.0 {
            self.pitch_rate = if wp_norm.1 > 0.0 { 1.0 } else { -1.0 };
        } else {
            self.pitch_rate = 0.0;
        }

        self.speed = if dist_to_st > 420.0 { 14.0 } else { 9.0 };

        if dist_to_st < st.blueprint.size_radius * 0.98 && local_player.2 > 40.0 {
            self.docking_computer_on = false;
            return true;
        }
        false
    }

    pub fn perform_torus_jump(
        &mut self,
        cmdr: &Commander,
        blueprints: &HashMap<&'static str, ShipBlueprint>,
    ) -> Option<&'static str> {
        if self.mass_locked() {
            return Some("MASS LOCKED");
        }

        let jump_step = 1150.0;
        self.planet_pos.2 -= jump_step;
        self.sun_pos.2 -= jump_step;

        if self.rng.f64() < 0.14 {
            self.spawn_ambient_encounter(cmdr, blueprints);
            return Some("JUMP INTERRUPTED");
        }
        None
    }
}
