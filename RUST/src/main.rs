//! Native Rust Implementation of Acornsoft ELITE (1984 BBC Model B Disc Edition).

pub mod commander;
pub mod controller;
pub mod flight;
pub mod font;
pub mod galaxy;
pub mod game;
pub mod key_strip;
pub mod math3d;
pub mod renderer;
pub mod ships_data;
pub mod sound;

use eframe::egui;
use game::EliteGame;
use std::path::PathBuf;

#[cfg(target_os = "macos")]
fn use_srgb_colour_space(cc: &eframe::CreationContext<'_>) {
    use objc2_app_kit::{NSColorSpace, NSView};
    use raw_window_handle::{HasWindowHandle, RawWindowHandle};

    let Ok(handle) = cc.window_handle() else { return };
    let RawWindowHandle::AppKit(appkit) = handle.as_raw() else { return };
    let view: &NSView = unsafe { appkit.ns_view.cast().as_ref() };
    if let Some(window) = view.window() {
        window.setColorSpace(Some(&NSColorSpace::sRGBColorSpace()));
    }
}

fn resolve_base_dir() -> PathBuf {
    if let Ok(exe) = std::env::current_exe() {
        // If running inside BBC Elite.app/Contents/MacOS/bbc_elite, base_dir is the parent of BBC Elite.app
        if let Some(macos_dir) = exe.parent() {
            if macos_dir.ends_with("Contents/MacOS") {
                if let Some(app_dir) = macos_dir.parent().and_then(|p| p.parent()) {
                    if let Some(project_dir) = app_dir.parent() {
                        return project_dir.to_path_buf();
                    }
                }
            }
            // If running from target/release/bbc_elite, check if Cargo.toml is 2 levels up
            if let Some(root) = macos_dir.parent().and_then(|p| p.parent()) {
                if root.join("Cargo.toml").exists() {
                    return root.to_path_buf();
                }
            }
        }
    }
    std::env::current_dir().unwrap_or_else(|_| PathBuf::from("."))
}

fn main() -> eframe::Result {
    let base_dir = resolve_base_dir();
    let options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default()
            .with_title("Acornsoft ELITE (1984 BBC Model B Disc Edition)")
            .with_inner_size([1024.0, 1056.0])
            .with_min_inner_size([512.0, 528.0])
            .with_icon(egui::IconData::default()),
        ..Default::default()
    };

    eframe::run_native(
        "Acornsoft ELITE (1984 BBC Model B Disc Edition)",
        options,
        Box::new(move |cc| {
            #[cfg(target_os = "macos")]
            use_srgb_colour_space(cc);

            // Disable default egui window margins so our canvas fills the entire viewport
            cc.egui_ctx.all_styles_mut(|style| {
                style.spacing.window_margin = egui::Margin::ZERO;
            });

            Ok(Box::new(EliteGame::new(base_dir)))
        }),
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::commander::{ensure_default_saves, Commander};
    use crate::math3d::{project_ship_edges, Orientation};
    use crate::ships_data::{create_blueprints, ALL_SHIP_KEYS};

    #[test]
    fn test_all_31_ship_blueprints_project() {
        let blueprints = create_blueprints();
        assert_eq!(ALL_SHIP_KEYS.len(), 31);
        assert_eq!(blueprints.len(), 31);
        let ori = Orientation::default();
        let pos = (0.0, 0.0, 600.0);
        for key in ALL_SHIP_KEYS {
            let bp = &blueprints[key];
            let edges = project_ship_edges(bp, pos, ori, 128.0, 96.0, 128.0, true);
            assert!(!edges.is_empty(), "Blueprint {} projected 0 edges", bp.id_code);
        }
    }

    #[test]
    fn test_commander_presets_and_save_files() {
        let base_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let saves_dir = base_dir
            .parent()
            .map(|p| p.join("saves"))
            .unwrap_or_else(|| base_dir.join("saves"));
        let files = ensure_default_saves(&saves_dir);
        assert!(files.iter().any(|f| f.contains("JAMESON")));
        assert!(files.iter().any(|f| f.contains("MAX_EQUIPPED")));
        assert!(files.iter().any(|f| f.contains("CONSTRICTOR_HUNT")));

        let jameson_str = std::fs::read_to_string(saves_dir.join("JAMESON.cmdr")).unwrap();
        let jameson: Commander = serde_json::from_str(&jameson_str).unwrap();
        assert_eq!(jameson.name, "JAMESON");
        assert_eq!(jameson.credits_tenths, 1000);

        let max_str = std::fs::read_to_string(saves_dir.join("MAX_EQUIPPED.cmdr")).unwrap();
        let max_eq: Commander = serde_json::from_str(&max_str).unwrap();
        assert!(max_eq.fuel_scoops);
        assert!(max_eq.docking_computer);
        assert!(max_eq.ecm_system);
    }

    #[test]
    fn test_game_initialization_and_rendering() {
        let base_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let mut game = EliteGame::new(base_dir);
        assert!(game.docked);
        assert_eq!(game.screen_mode, "TITLE");

        // Launch into flight and run simulation step
        game.launch_from_station();
        assert!(!game.docked);
        assert_eq!(game.screen_mode, "FLIGHT");
        let _ = game.bubble.update(1.0 / 60.0, 0.0, 0.0, 1.0, &mut game.cmdr, &game.blueprints);
    }

    #[test]
    fn test_cannot_buy_more_than_station_available() {
        let base_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let mut game = EliteGame::new(base_dir);
        game.cmdr.credits_tenths = 100_000;
        game.cmdr.cargo_capacity = 35;

        // At Lave (market_fluct = 0), Food (idx 0) has 16t available
        assert_eq!(game.market_quantities[0], 16);
        for _ in 0..25 {
            game.buy_commodity(0);
        }
        assert_eq!(game.cmdr.cargo[0], 16, "Should not exceed 16t available at station");
        assert_eq!(game.market_quantities[0], 0, "Station supply should be 0 after buying all 16t");

        // Selling 1t returns it to station supply
        game.sell_commodity(0, false);
        assert_eq!(game.cmdr.cargo[0], 15);
        assert_eq!(game.market_quantities[0], 1);
    }

    #[test]
    fn test_cargo_capacity_with_kg_and_tonnes() {
        let base_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let mut game = EliteGame::new(base_dir);
        game.cmdr.credits_tenths = 100_000;
        game.cmdr.cargo_capacity = 20;

        // Buy 19t of goods (7t Food + 7t Textiles + 4t Radioactives + 1t Luxuries)
        for _ in 0..7 {
            game.buy_commodity(0); // Food
            game.buy_commodity(1); // Textiles
        }
        for _ in 0..4 {
            game.buy_commodity(2); // Radioactives
        }
        game.buy_commodity(5); // Luxuries
        assert_eq!(game.cmdr.cargo_tonnes_used(), 19);
        assert_eq!(game.cmdr.cargo_tonnes_free(), 1);

        // Buy 8kg of Gold (7kg) & Platinum (1kg)
        for _ in 0..7 {
            game.buy_commodity(13); // Gold (kg)
        }
        game.buy_commodity(14); // Platinum (kg)
        assert_eq!(game.cmdr.cargo[13], 7);
        assert_eq!(game.cmdr.cargo[14], 1);

        // Because 8kg occupies part of the 20th tonne, whole free tonnes is now 0t!
        assert_eq!(game.cmdr.cargo_tonnes_free(), 0);

        // Attempting to buy 1t of Machinery (idx 8) must fail and not exceed 20t capacity
        game.buy_commodity(8);
        assert_eq!(game.cmdr.cargo[8], 0);
    }
}
