# Acornsoft BBC Model B Disc Elite (1984) — Native macOS Python & Rust Ports

A standalone, zero-knowledge native macOS implementation of **Ian Bell & David Braben's legendary 1984 Acornsoft BBC Model B Disc Edition of *Elite***, built from **Mark Moxon's fully documented source code breakdown and disassembly** ([elite.bbcelite.com](https://elite.bbcelite.com/)).

This repository provides complete, standalone ports in both **Python** ([`PYTHON/`](PYTHON/)) and **Rust** ([`RUST/`](RUST/)) with 100% feature parity:

- **Dual Graphics Modes (`F12` Toggle)**:
  - **Authentic 1984 BBC Model B Split-Screen Display**: 256×192 Mode 4 monochrome wireframe viewport + 256×56 Mode 5 4-colour dashboard (3D elliptical scanner with height stalks, 3D compass, shields, 4 energy banks, temperatures, altitude, speed, roll/pitch bars, and missile lock lights), CRT scanlines, and phosphor tints (`CLASSIC`, `GREEN`, `AMBER`).
  - **Native Hi-Res Vector Mode**: Crisp 1024×992 anti-aliased vectors and TrueType monospace typography, including combined `CASH:` and `FREE:` header displays on both Buy and Sell Cargo screens.
- **Interactive BBC Function Key Strip (`F9` Toggle)**: 12-button clickable BBC Micro red function key strip (`F0`–`F9`, `F11: Lab`, `F12: Mode`) below the game window that dynamically updates `F0`–`F3` labels based on docked vs. flight state and `F12` to show the mode you will switch *to*.
- **Exact 16-bit Fibonacci Galaxy & Market Generator (`TT20`, `TT25`, `QQ18`, `QQ23`)**: Generates all 8 Galaxies × 256 Systems (2,048 worlds) from the original seed `(0x5A4A, 0x0248, 0xB753)` — starting at **Lave** with 100.0 Cr, complete with recursive "Goat Soup" planet descriptions and live station commodity stock tracking (`AVL`).
- **Full 1984 BBC Disc Edition Ship Set (31 Blueprints)**: Coriolis Station, Dodo Station (in Tech Level 10+ systems), Cobra Mk III, Cobra Mk I, Viper, Python, Boa, Anaconda, Fer-de-Lance, Asp Mk II, Sidewinder, Mamba, Krait, Adder, Gecko, Moray Star Boat, Worm, Wolf Mk II, Constrictor (Mission 1), Cougar, Thargoid, Thargon, Orbit Shuttle, Transporter, Missile, Asteroid, Boulder, Splinter, Cargo Canister, Alloy Plate, and Escape Capsule.
- **Xbox Bluetooth & Sony PS5 DualSense Wireless Controller Support**: Full analog stick flight (including Right Stick horizontal Left/Right throttle matching the dashboard `SP` bar), triggers, bumpers, D-Pad view & menu navigation, and Docking Computer / Torus Jump stick clicks.
- **Procedural BBC SN76489 Sound Chip Synthesiser**: 3 square-wave tone channels + 15-bit LFSR noise generator.
- **Built-in BBC Experimentation Lab (`Tab`, `F11`, or Controller `Menu`/`Options` Button)**: Inspect any 3D ship blueprint, toggle hidden-line backface culling (`LL9`) on/off, switch between **Modern 60 FPS** and **Authentic 1984 BBC 2MHz (15 FPS)** timing, switch CRT phosphor modes (`CLASSIC`, `GREEN`, `AMBER`), toggle Hi-Res Vector Mode, spawn any ship ahead of you, or jump straight into Witchspace.
- **Shared Commander Saves ([`saves/`](saves/))**: Both the Python and Rust versions share the same root [`saves/`](saves/) folder (`JAMESON.cmdr`, `MAX_EQUIPPED.cmdr`, `CONSTRICTOR_HUNT.cmdr`), so Commanders saved in either version can be loaded in the other.

---

## Project Layout

- **[`User Guide.docx`](User%20Guide.docx)** — Comprehensive player & technical user guide.
- **[`Screen Shots/`](Screen%20Shots/)** — Reference screenshots and controller infographic.
- **[`saves/`](saves/)** — Shared `.cmdr` Commander save files (`JAMESON.cmdr`, `MAX_EQUIPPED.cmdr`, `CONSTRICTOR_HUNT.cmdr`).
- **[`PYTHON/`](PYTHON/)** — Native macOS Python (`pygame-ce` / SDL2) implementation, [`PYTHON/BBC Elite.app`](PYTHON/BBC%20Elite.app), and [`PYTHON/Launch BBC Elite.command`](PYTHON/Launch%20BBC%20Elite.command).
- **[`RUST/`](RUST/)** — Native macOS Rust (`eframe` / `egui` + `AVFAudio` + `GameController.framework`) implementation, [`RUST/BBC Elite.app`](RUST/BBC%20Elite.app), and [`RUST/Launch BBC Elite.command`](RUST/Launch%20BBC%20Elite.command).

---

## Launching the Game on macOS

### Option A: Rust Edition (`RUST/`)
1. **From Finder:** Open `RUST/` and double-click **`BBC Elite.app`** or **`Launch BBC Elite.command`**.
2. **From Terminal:**
   ```bash
   cd RUST
   ./target/release/bbc_elite
   ```

### Option B: Python Edition (`PYTHON/`)
1. **From Finder:** Open `PYTHON/` and double-click **`BBC Elite.app`** or **`Launch BBC Elite.command`**.
2. **From Terminal:**
   ```bash
   cd PYTHON
   ../.venv/bin/python main.py
   ```

---

## Xbox Bluetooth & Sony PS5 DualSense Controller Controls

Connect your **Xbox Wireless Controller** or **Sony PS5 DualSense Controller** via Bluetooth or USB-C before or during gameplay (hot-plugging is supported automatically):

| Xbox / PS5 Control | In Space Flight | In Docked / Chart Menus |
|---|---|---|
| **Left Stick** | Roll (Left/Right) & Dive/Climb (Up/Down) | Move Galactic / Short-Range Chart Crosshairs |
| **RT / R2 Trigger** or **A (`Xbox`) / Cross (`✕ PS5`)** | Fire Laser | Confirm / Buy Selected Item / Launch |
| **RB / LB (`Xbox`)** or **R1 / L1 (`PS5`)** or **Right Stick Left/Right** | Increase / Decrease Speed (Right = Accel, Left = Decel) | — |
| **D-Pad Up / Down / Left / Right** | Look **Front / Rear / Left / Right** | Navigate Menu Rows & Mount Lasers |
| **X (`Xbox`) / Square (`▢ PS5`)** | Arm & Target Missile (`T`) | Save Commander (in Disc Catalogue) |
| **Y (`Xbox`) / Triangle (`△ PS5`)** | Fire Locked Missile (`M`), or **Hyperspace Jump (`H`)** | Launch from Station |
| **B (`Xbox`) / Circle (`◯ PS5`)** | Activate **E.C.M.** (if missile incoming) or Unarm Missile | Sell Cargo / Return to Status or Flight |
| **LS (`Xbox`) / L3 (`PS5`) (Left Stick Click)** | Engage **Docking Computer** (`C`) | — |
| **RS (`Xbox`) / R3 (`PS5`) (Right Stick Click)** | Engage **Torus Jump Drive** (`J`, in-system fast travel) | — |
| **View / Share (`Xbox`)** or **Create / Touchpad (`PS5`)** | Cycle through BBC Function Key Screens (`f0`–`f9`) | Cycle through BBC Function Key Screens |
| **Menu (`☰ Xbox`) / Options (`PS5`)** | Open **BBC Elite Experiment Lab** | Open **BBC Elite Experiment Lab** |

---

## Authentic 1984 BBC Model B Keyboard Controls

### Red Function Keys (`1`–`0` or `F1`–`F10`, or click the bottom Function Key Strip)
- **`1` / `F1` (`f0`)**: Launch from Station (when docked) / **Front View** (in flight)
- **`2` / `F2` (`f1`)**: Buy Cargo (when docked) / **Rear View** (in flight)
- **`3` / `F3` (`f2`)**: Sell Cargo (when docked) / **Left View** (in flight)
- **`4` / `F4` (`f3`)**: Equip Ship (when docked) / **Right View** (in flight)
- **`5` / `F5` (`f4`)**: Long-Range Galactic Chart (press **`O`** to search for a planet by name)
- **`6` / `F6` (`f5`)**: Short-Range Chart
- **`7` / `F7` (`f6`)**: Data on System (Economy, Tech Level, Goat Soup description)
- **`8` / `F8` (`f7`)**: Market Prices
- **`9` / `F9` (`f8`)**: Commander Status
- **`0` / `F10` (`f9`)**: Inventory (**`Shift+0`** opens the Commander Save/Load Disc Catalogue)
- **`Tab` / `F11`**: Open / Close the **BBC Elite Experiment Lab**
- **`F12`**: Toggle between **1984 BBC Mode 4/5** and **Native Hi-Res Vector Mode**

### Flight & Combat Keys
- **`,` (`<`) / `.` (`>`)** or **Left / Right Arrows**: Roll Left / Roll Right
- **`S` / `X`** or **Up / Down Arrows**: Dive / Climb (Pitch)
- **`A`**: Fire Laser
- **`Space` / `/`**: Speed Up / Slow Down
- **`J`**: Torus Jump Drive (fast in-system travel toward the planet/station when not mass-locked)
- **`C` / `P`**: Engage / Disengage Docking Computer (press **`C`** a second time inside the Safe Zone `S` for instant docking)
- **`T` / `M` / `U`**: Target Missile / Fire Locked Missile / Unarm Missile
- **`E`**: Activate E.C.M. (Electronic Counter-Measures)
- **`B`**: Detonate Energy Bomb
- **`H` / `G`**: Hyperspace Jump to target system / Galactic Hyperdrive to next Galaxy
- **`Escape`**: Deploy Escape Capsule
