# Elite (macOS Native Edition) — v2.3

A standalone, native macOS recreation of **Ian Bell and David Braben's *Elite*** in its **1984 Acornsoft BBC Model B Disc Edition**, built in Swift with **AppKit**, **AVFoundation**, **GameController** and **CoreHaptics**: zero external dependencies, a 2.4 MB app.

Start at Lave with a Cobra Mk III and 100 credits. Trade between 2,048 procedurally generated worlds in 8 galaxies, fight pirates and Thargoids, buy better lasers and equipment, and work towards Elite. Play on the authentic **BBC split screen** (Mode 4 space view, Mode 5 dashboard) with CRT scanlines and classic, green or amber phosphor, or switch to a **Hi-Res vector display** at any time with `F12`.

The game is a reconstruction based on Mark Moxon's fully documented disassembly of the original 6502 code ([elite.bbcelite.com](https://elite.bbcelite.com/)): the galaxy and market generators reproduce the original seeds and tables exactly, and the 31 ships are the Disc Edition's blueprints.

## Gallery

| Title Screen (BBC) | Title Screen (Hi-Res) | Launched from Lave Station |
|---|---|---|
| ![BBC title](docs/00_bbc_title.png) | ![Hi-Res title](docs/01_hires_title.png) | ![Launch](docs/02_bbc_launch.png) |

| Pirates Ahead (Hi-Res) | Pirates Ahead (BBC) | Amber Phosphor |
|---|---|---|
| ![Hi-Res combat](docs/03_hires_combat.png) | ![BBC combat](docs/04_bbc_combat.png) | ![Amber phosphor](docs/05_bbc_amber.png) |

| Buy Cargo | Equip Ship | Galactic Chart |
|---|---|---|
| ![Market](docs/06_bbc_market.png) | ![Equip ship](docs/07_hires_equip.png) | ![Galactic chart](docs/08_hires_long_chart.png) |

| Short Range Chart | Data on System | Ship Lab |
|---|---|---|
| ![Short range chart](docs/09_bbc_short_chart.png) | ![System data](docs/10_hires_system_data.png) | ![Ship lab](docs/11_hires_lab.png) |

| Commander Status (Hi-Res) | Buy Cargo (Hi-Res) |
|---|---|
| ![Hi-Res status](docs/12_hires_status.png) | ![Hi-Res buy cargo](docs/13_hires_market.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v2.3** | Standard window, the BBC's own proportions and a remembered display (this code) | `Elite-v2.3-macOS-arm64.dmg` / `.zip` |
| **v2.2** | Pause in flight, controller pause and a new icon | `Elite-v2.2-macOS-arm64.dmg` / `.zip` |
| **v2.1** | New Hi-Res dashboard and screens | `Elite-v2.1-macOS-arm64.dmg` / `.zip` |
| **v2.0** | First native Swift app | `Elite-v2.0-macOS-arm64.dmg` / `.zip` |
| **v1.0** | The earlier Python and Rust versions | `Elite-v1.0.0-macOS.zip` |

Both are on the [Releases](../../releases) page. The app is ad hoc signed, not notarised: the first time, right-click **Elite.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

## What's New in v2.3

- **The window matches the other games in the series**: it opens at the same size, larger on a big screen, keeps its shape and stops shrinking at 640 × 520.
- **The game remembers your display**: it starts in the BBC picture the first time, then in whichever you last chose with `F12`.
- **The picture has the BBC's own proportions**: about 7% wider for its height, as it was on a 4:3 screen, with black bars at the sides. Hi-Res text keeps its normal shape.
- **Updated gallery**, showing the new shape.

The game is unchanged.

## What Was New in v2.2

- **Pause in flight**: `Cmd+P`, or **Game › Pause / Resume**, stops the flight; `Space` (or `A` / `Cross` on a controller) carries on.
- **Losing the controller pauses the game** in flight, and a message says when it is back.
- **Low-battery warning** for the controller.
- **New app icon**: the Cobra Mk III, modelled from the game's own ship data.

## What Was New in v2.1

- **A new Hi-Res dashboard**: full-word labels (**FORE SHIELD**, **CABIN TEMP**, **DIVE/CLIMB**, **ENERGY 1**–**4** and the rest) in place of the two-letter codes, bars marked in tenths, rounded missile pods, labelled **ECM**, **SAFE** and **DOCK** lamps, a captioned compass, and the scanner redrawn as a solid platform seen from above and behind: a perspective grid and range rings, a thick lit edge, and contacts that cast a shadow on the plate.
- **Hi-Res trading and information screens**: Buy Cargo, Sell Cargo, Market Prices and Equip Ship lay their columns out across the full width in larger type, with striped rows and the illegal goods (Slaves, Narcotics, Firearms) marked in red; Data on System, Status and Inventory use large label-and-value pages, with a turning, shaded planet on Data on System and your own Cobra Mk III turning as a solid model on Status.
- **Hi-Res title page**: the ships turn as larger, solid grey models lit from above right, behind bigger title text.
- **A tidier title page**: the `TAB / F10 / F12` line has gone from both displays; those keys are on the strip.
- **The function-key strip** is restyled to match the other games (Manic Miner, Sentinel): red bevelled keys, with the current screen and Hi-Res shown in blue.

The BBC display is unchanged, and the scripted 1,900-frame proof game still runs the same.

## What Was New in v2.0

- **Native Swift App**: one small app with no Python or Rust runtime; starts instantly and keeps its shape as the window is resized (`Cmd+Ctrl+F` for full screen).
- **Proven Against v1.0**: a scripted 1,900-frame game (combat, missiles, ECM, energy bomb, torus jumps, hyperspace, witchspace and Thargoids, trading, equipment, charts, docking computer, galactic hyperdrive) gives a byte-for-byte identical log and BBC screen from the Swift and Rust versions, and all 2,048 worlds match.
- **Commander saves** now live in `~/Library/Application Support/Elite/saves/` (**View › Show Saved Commanders in Finder**), so the app can be kept anywhere. `JAMESON`, `MAX_EQUIPPED` and `CONSTRICTOR_HUNT` are created the first time it runs.
- **Controller rumble** now works (it was switched off in v1.0's Rust version).
- A **View** menu for the display, phosphor colour, timing, the function-key strip and full screen.

## Key Features

- **Two Display Modes (`F12`)**:
  - **BBC split screen**: the 256×192 Mode 4 space view over the Mode 5 dashboard (3D scanner with height stalks, compass, shields, fuel, temperatures, altitude, speed, roll and pitch bars, energy banks and missiles), with CRT scanlines and **Classic / Green / Amber** phosphor.
  - **Hi-Res**: the same game redrawn with smooth lines, larger text, a labelled dashboard with a solid 3D scanner, solid shaded ships on the title page, and full-width trading screens.
- **The Galaxy**: all 8 galaxies of 256 systems from the original seeds, with economies, governments, tech levels and "goat soup" descriptions, and markets with live station stock.
- **31 Ships**: Coriolis and Dodo stations, Cobra Mk III and Mk I, Viper, Python, Boa, Anaconda, Fer-de-Lance, Asp Mk II, Sidewinder, Mamba, Krait, Adder, Gecko, Moray, Worm, Wolf Mk II, Constrictor, Cougar, Thargoid, Thargon, shuttle, transporter, missile, asteroids, boulders, splinters, cargo canisters, alloy plates and escape capsules.
- **Combat and Equipment**: pulse, beam, military and mining lasers on four mounts; missiles with target lock; E.C.M.; energy bomb; fuel scoops; docking computer; escape capsule; galactic hyperdrive; torus jump drive.
- **Missions**: hunt down the stolen Constrictor, then carry the Thargoid battle plans for a Naval Energy Unit.
- **Ship Lab (`Tab`)**: inspect any ship, spawn it ahead of you, top up fuel and kit, switch hidden-line removal, timing and phosphor, or jump to witchspace.
- **Timing**: smooth 60 fps or the BBC's authentic 15 fps (in the Ship Lab, or the View menu).
- **Sound**: synthesised BBC-style beeps, lasers, explosions, missiles, E.C.M., hyperspace and docking.
- **Controllers**: Xbox and PlayStation (DualShock 4 / DualSense), with rumble.

## Controls

- **Function keys** (`1`–`0` or `F1`–`F10`, or click the strip under the screen):
  - `1` Launch (docked) / Front view · `2` Buy cargo / Rear view · `3` Sell cargo / Left view · `4` Equip ship / Right view
  - `5` Galactic chart (`O` to find a planet by name) · `6` Short range chart · `7` Data on system · `8` Market prices · `9` Status · `0` Inventory
  - `Shift+0` or `F11`: save and load Commanders · `Tab`: Ship Lab · `F12`: BBC / Hi-Res · `` ` ``: hide or show the function-key strip
- **Flight**: `,` `.` or `←` `→` roll · `S` `X` or `↑` `↓` dive and climb · `Space` / `/` speed up / slow down · `A` fire laser
- **Systems**: `T` arm missile · `M` fire missile · `U` unarm missile · `E` E.C.M. · `B` energy bomb · `J` torus jump · `C` docking computer (again in the safe zone for instant docking) · `P` docking computer off · `H` hyperspace · `G` galactic hyperdrive · `Esc` escape capsule
- **Pause**: `Cmd+P` in flight, then `Space` (or `A` / `Cross` on a controller) to carry on. Losing the controller in flight pauses the game too
- **Menus**: `↑` `↓` to choose, `Return`, `Space` or `→` to buy or fit, `←` to sell one
- **Controllers (Xbox / PlayStation)**:
  - Left stick: roll and pitch (and the chart cursor) · Right stick left / right: speed
  - `RT` / `R2` or `A` / `Cross`: fire laser (and confirm in menus) · `LT` / `L2`, `LB` / `L1`: slow down · `RB` / `R1`: speed up
  - D-pad: front, rear, left and right views (and menu navigation)
  - `X` / `Square`: arm missile · `Y` / `Triangle`: fire locked missile, or hyperspace · `B` / `Circle`: E.C.M. against an incoming missile, otherwise unarm (and back in menus)
  - Left-stick click: docking computer · Right-stick click: torus jump
  - `View` / `Create` / touchpad: next screen · `Menu` / `Options`: Ship Lab

## Getting Started

1. At the title page press `Space` to launch with Commander Jameson, or `Y` to load a saved Commander.
2. Before you launch, buy cargo with `2`, then pick a target system on the chart (`6`) and check what it buys with `7`: agricultural worlds want manufactured goods, industrial worlds want food and textiles.
3. In flight, pick a target on the chart, fly clear of the station and press `H` to hyperspace.
4. To dock, fly back into the station's safe zone (the `S` on the BBC dashboard, the **SAFE** lamp in Hi-Res) and line up with the slot, or fit a docking computer and press `C`.

## Known Issues

- On the BBC short range chart, the names of close systems can overlap, and names at the right-hand edge are cut off (as in v1.0).

## User Guide

The illustrated user guide, `Elite_UserGuide.pdf`, is packed beside the app in the release downloads.

It is built from `docs/guide/Elite_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

```zsh
./run_tests.sh
./bundle_app.sh
open ~/Developer/Builds/BBC_Elite/Elite.app
```

Everything is built outside the repository, in `~/Developer/Builds/BBC_Elite/` (set `ELITE_BUILD_DIR` to change it), so nothing is built inside iCloud Drive. `./package_release.sh 2.3` builds the release `.dmg` and `.zip` in `dist/` there. `EliteApp --snapshot <dir>` renders the gallery screenshots above, and `EliteApp --trace <dir>` writes the scripted game and galaxy logs used to check the Swift version against Rust.

The v1.0 Python and Rust source is kept at the [`v1.0.0`](../../tree/v1.0.0) tag.

## Project Structure

| Path | What |
|---|---|
| `Sources/EliteCore/` | The game: ships and their data, flight, the galaxy, the commander, the BBC renderer and font, sound, the function-key strip and the scripted trace (`Trace.swift`) |
| `Sources/EliteApp/` | The Mac app: window, Core Graphics canvas, keyboard and controllers, `--snapshot` |
| `Tests/EliteCoreTests/` | The tests |
| `assets/` | The app icon and its artwork |
| `tools/app_icon/` | The scripts that draw the app icon (Blender and Python) |
| `docs/` | The gallery pictures, and `guide/` (the user guide's source) |
| `bundle_app.sh`, `run_tests.sh`, `package_release.sh` | Build the app, run the tests, make the release downloads |
