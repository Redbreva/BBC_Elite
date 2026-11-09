//! Commander Profile, Equipment Catalogue, Combat Ratings, and Save/Load (.cmdr).

use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs;
use std::path::Path;

#[derive(Clone, Copy, Debug)]
pub struct EquipmentItem {
    pub key: &'static str,
    pub name: &'static str,
    pub tech_level: u16,
    pub price: i32, // In 0.1 Cr
}

pub const EQUIPMENT_CATALOG: &[EquipmentItem] = &[
    EquipmentItem { key: "FUEL", name: "Fuel", tech_level: 1, price: 2 },
    EquipmentItem { key: "MISSILE", name: "Missile", tech_level: 1, price: 300 },
    EquipmentItem { key: "LARGE_CARGO", name: "Large Cargo Bay", tech_level: 1, price: 4000 },
    EquipmentItem { key: "ECM", name: "E.C.M. System", tech_level: 2, price: 6000 },
    EquipmentItem { key: "PULSE_LASER", name: "Pulse Laser", tech_level: 3, price: 4000 },
    EquipmentItem { key: "BEAM_LASER", name: "Beam Laser", tech_level: 4, price: 10000 },
    EquipmentItem { key: "FUEL_SCOOPS", name: "Fuel Scoops", tech_level: 5, price: 5250 },
    EquipmentItem { key: "ESCAPE_CAPSULE", name: "Escape Capsule", tech_level: 6, price: 10000 },
    EquipmentItem { key: "ENERGY_BOMB", name: "Energy Bomb", tech_level: 7, price: 9000 },
    EquipmentItem { key: "ENERGY_UNIT", name: "Extra Energy Unit", tech_level: 8, price: 15000 },
    EquipmentItem { key: "DOCKING_COMP", name: "Docking Computers", tech_level: 9, price: 15000 },
    EquipmentItem { key: "GAL_HYPERDRIVE", name: "Galactic Hyperdrive", tech_level: 10, price: 50000 },
    EquipmentItem { key: "MINING_LASER", name: "Mining Laser", tech_level: 10, price: 8000 },
    EquipmentItem { key: "MILITARY_LASER", name: "Military Laser", tech_level: 10, price: 60000 },
];

pub fn laser_power(laser_type: &str) -> i32 {
    match laser_type {
        "PULSE_LASER" => 1,
        "MINING_LASER" => 2,
        "BEAM_LASER" => 3,
        "MILITARY_LASER" => 5,
        _ => 0,
    }
}

pub fn laser_display_name(laser_type: &str) -> &'static str {
    match laser_type {
        "PULSE_LASER" => "Pulse",
        "BEAM_LASER" => "Beam",
        "MINING_LASER" => "Mining",
        "MILITARY_LASER" => "Military",
        _ => "None",
    }
}

pub const VIEW_MOUNTS: [&str; 4] = ["FRONT", "REAR", "LEFT", "RIGHT"];

#[derive(Clone, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Commander {
    pub name: String,
    pub galaxy_num: u8,
    pub curr_system: usize,
    pub target_system: usize,
    pub credits_tenths: i32,
    pub fuel_tenths: i32,
    pub max_fuel_tenths: i32,
    pub cargo_capacity: i32,
    pub cargo: Vec<i32>,
    pub lasers: HashMap<String, String>,
    pub missiles: i32,
    pub large_cargo_bay: bool,
    pub ecm_system: bool,
    pub fuel_scoops: bool,
    pub escape_capsule: bool,
    pub energy_bomb: bool,
    pub extra_energy_unit: bool,
    pub naval_energy_unit: bool,
    pub docking_computer: bool,
    pub galactic_hyperdrive: bool,
    pub legal_status: i32,
    pub score_kills: i32,
    pub market_fluct: u8,
    pub mission1_stage: i32,
    pub mission2_stage: i32,
}

impl Default for Commander {
    fn default() -> Self {
        let mut lasers = HashMap::new();
        lasers.insert("FRONT".to_string(), "PULSE_LASER".to_string());
        lasers.insert("REAR".to_string(), "NONE".to_string());
        lasers.insert("LEFT".to_string(), "NONE".to_string());
        lasers.insert("RIGHT".to_string(), "NONE".to_string());

        Self {
            name: "JAMESON".to_string(),
            galaxy_num: 1,
            curr_system: 7,   // Lave
            target_system: 7, // Lave
            credits_tenths: 1000, // 100.0 Cr
            fuel_tenths: 70,      // 7.0 LY
            max_fuel_tenths: 70,
            cargo_capacity: 20,
            cargo: vec![0; 17],
            lasers,
            missiles: 3,
            large_cargo_bay: false,
            ecm_system: false,
            fuel_scoops: false,
            escape_capsule: false,
            energy_bomb: false,
            extra_energy_unit: false,
            naval_energy_unit: false,
            docking_computer: false,
            galactic_hyperdrive: false,
            legal_status: 0,
            score_kills: 0,
            market_fluct: 0,
            mission1_stage: 0,
            mission2_stage: 0,
        }
    }
}

impl Commander {
    pub fn credits_str(&self) -> String {
        format!("{:.1}", self.credits_tenths as f64 / 10.0)
    }

    pub fn format_credits(&self) -> String {
        self.credits_str()
    }

    pub fn cargo_grams_used(&self) -> i64 {
        let mut total: i64 = 0;
        for (idx, &qty) in self.cargo.iter().enumerate() {
            let q = qty.max(0) as i64;
            if idx == 13 || idx == 14 {
                total += q * 1_000;
            } else if idx == 15 {
                total += q;
            } else {
                total += q * 1_000_000;
            }
        }
        total
    }

    pub fn cargo_grams_free(&self) -> i64 {
        (self.cargo_capacity as i64 * 1_000_000 - self.cargo_grams_used()).max(0)
    }

    pub fn cargo_tonnes_used(&self) -> i32 {
        ((self.cargo_grams_used() + 999_999) / 1_000_000) as i32
    }

    pub fn cargo_tonnes_free(&self) -> i32 {
        (self.cargo_capacity - self.cargo_tonnes_used()).max(0)
    }

    pub fn legal_string(&self) -> &'static str {
        if self.legal_status == 0 {
            "Clean"
        } else if self.legal_status < 50 {
            "Offender"
        } else {
            "Fugitive"
        }
    }

    pub fn rating_string(&self) -> &'static str {
        let k = self.score_kills;
        if k < 8 {
            "Harmless"
        } else if k < 16 {
            "Mostly Harmless"
        } else if k < 32 {
            "Poor"
        } else if k < 64 {
            "Average"
        } else if k < 128 {
            "Above Average"
        } else if k < 512 {
            "Competent"
        } else if k < 2560 {
            "Dangerous"
        } else if k < 6400 {
            "Deadly"
        } else {
            "---- E L I T E ----"
        }
    }

    pub fn get_laser(&self, view: &str) -> &str {
        self.lasers.get(view).map(|s| s.as_str()).unwrap_or("NONE")
    }
}

pub fn ensure_default_saves(saves_dir: &Path) -> Vec<String> {
    let _ = fs::create_dir_all(saves_dir);

    let mut presets: Vec<(&str, Commander)> = Vec::new();
    presets.push(("JAMESON.cmdr", Commander::default()));

    let mut max_cmdr = Commander {
        name: "MAX_EQUIPPED".to_string(),
        galaxy_num: 1,
        curr_system: 7,
        target_system: 129, // Zaonce
        credits_tenths: 250000, // 25,000.0 Cr
        fuel_tenths: 70,
        cargo_capacity: 35,
        missiles: 4,
        large_cargo_bay: true,
        ecm_system: true,
        fuel_scoops: true,
        escape_capsule: true,
        energy_bomb: true,
        extra_energy_unit: true,
        naval_energy_unit: true,
        docking_computer: true,
        galactic_hyperdrive: true,
        score_kills: 640, // Dangerous
        ..Commander::default()
    };
    max_cmdr.lasers.insert("FRONT".to_string(), "MILITARY_LASER".to_string());
    max_cmdr.lasers.insert("REAR".to_string(), "MILITARY_LASER".to_string());
    max_cmdr.lasers.insert("LEFT".to_string(), "BEAM_LASER".to_string());
    max_cmdr.lasers.insert("RIGHT".to_string(), "MINING_LASER".to_string());
    presets.push(("MAX_EQUIPPED.cmdr", max_cmdr));

    let mut con_cmdr = Commander {
        name: "CONSTRICTOR_HUNT".to_string(),
        galaxy_num: 1,
        curr_system: 36,   // Reesdice
        target_system: 36,
        credits_tenths: 85000,
        fuel_tenths: 70,
        cargo_capacity: 35,
        missiles: 4,
        large_cargo_bay: true,
        ecm_system: true,
        fuel_scoops: true,
        escape_capsule: true,
        energy_bomb: true,
        extra_energy_unit: true,
        docking_computer: true,
        score_kills: 300,
        mission1_stage: 2,
        ..Commander::default()
    };
    con_cmdr.lasers.insert("FRONT".to_string(), "MILITARY_LASER".to_string());
    con_cmdr.lasers.insert("REAR".to_string(), "BEAM_LASER".to_string());
    presets.push(("CONSTRICTOR_HUNT.cmdr", con_cmdr));

    for (filename, cmdr) in presets {
        let path = saves_dir.join(filename);
        if !path.exists() {
            if let Ok(json) = serde_json::to_string_pretty(&cmdr) {
                let _ = fs::write(path, json);
            }
        }
    }

    let mut files = Vec::new();
    if let Ok(entries) = fs::read_dir(saves_dir) {
        for entry in entries.flatten() {
            if let Some(name) = entry.file_name().to_str() {
                if name.ends_with(".cmdr") {
                    files.push(name.to_string());
                }
            }
        }
    }
    files.sort();
    files
}
