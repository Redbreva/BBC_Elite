---
title: Elite
subtitle: macOS Native Edition, version 2.1
cover: ../04_bbc_combat.png
cover_alt: Combat on the BBC screen
palette: 212121 616161 EEEEEE
picture_width: 250
---

A native macOS recreation of Ian Bell and David Braben’s Elite, in its 1984 Acornsoft BBC Model B Disc Edition, built in Swift with AppKit, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You start at Lave with a Cobra Mk III, 100 credits and a pulse laser, then trade between 2,048 worlds in 8 galaxies, fight pirates and Thargoids, upgrade your ship and work your way up the ranks. Play on an authentic BBC split screen with CRT scanlines, or switch at any time to a Hi-Res vector display.

# Background

## The Original Game

*Elite* was written by **Ian Bell** and **David Braben** and published by **Acornsoft** in September 1984 for the BBC Micro. It squeezed a whole galaxy — eight of them — into 32 KB by generating every star system from a few numbers, and drew its ships as solid-looking wireframes with hidden lines removed. It is one of the most influential games ever written, the ancestor of every open-world space game since.

The **Disc Edition** added more ships, docking computers, missions and the trading and equipment screens this version follows.

## This Edition

This version is a reconstruction based on Mark Moxon’s fully documented disassembly of the original 6502 code (elite.bbcelite.com). The galaxy and market generators reproduce the original seeds and tables exactly, so Lave, Diso, Leesti and Zaonce are all where they should be, with their original descriptions. Earlier Python and Rust versions were released as v1.0; v2.0 is a native Mac app, checked frame for frame against the Rust version, and v2.1 gives the Hi-Res display a new dashboard and screens.

\pagebreak

# Gallery

| ![Title Screen (BBC)](../00_bbc_title.png) | ![Title Screen (Hi-Res)](../01_hires_title.png) | ![Launched from Lave](../02_bbc_launch.png) |
|---|---|---|

| ![Pirates Ahead (Hi-Res)](../03_hires_combat.png) | ![Pirates Ahead (BBC)](../04_bbc_combat.png) | ![Amber Phosphor](../05_bbc_amber.png) |
|---|---|---|

| ![Buy Cargo](../06_bbc_market.png) | ![Equip Ship](../07_hires_equip.png) | ![Galactic Chart](../08_hires_long_chart.png) |
|---|---|---|

| ![Short Range Chart](../09_bbc_short_chart.png) | ![Data on System](../10_hires_system_data.png) | ![Ship Lab](../11_hires_lab.png) |
|---|---|---|

| ![Commander Status (Hi-Res)](../12_hires_status.png) | ![Buy Cargo (Hi-Res)](../13_hires_market.png) |
|---|---|

# Getting Started

## Installing
1. Download **Elite-v2.1-macOS-arm64.dmg** (or the **.zip**) from the GitHub Releases page.
2. Open the .dmg and drag **Elite** onto **Applications**.
3. The app is signed for this Mac but not notarised by Apple. The first time, **right-click Elite and choose Open**, then confirm. If macOS still refuses, open **System Settings › Privacy & Security** and click **Open Anyway**.

Elite needs macOS 14 (Sonoma) or later on an Apple Silicon Mac.

## The Screen

The window shows the game with the **function-key strip** underneath. The strip shows what each key does — the first four change between docked and in flight — and every button can be clicked as well as pressed. The key for the screen you are on is blue, and so is **F12** while Hi-Res is on. Resize the window freely (the picture keeps its shape) or press **Cmd+Ctrl+F** for full screen. **`** (the key left of 1) hides or shows the strip.

The game opens on the title page with the ships of Elite turning past. Press **Space** to launch as Commander Jameson, or **Y** to load a saved Commander.

![The title page](../00_bbc_title.png)

# Controls

## Function Keys

The BBC Micro’s red function keys are on **1**–**0** (or **F1**–**F10** on a Mac keyboard).

| Key            | Docked                    | In flight                 |
|---|---|---|
| 1              | Launch                    | Front view                |
| 2              | Buy cargo                 | Rear view                 |
| 3              | Sell cargo                | Left view                 |
| 4              | Equip ship                | Right view                |
| 5              | Galactic chart            | Galactic chart            |
| 6              | Short range chart         | Short range chart         |
| 7              | Data on the target system | Data on the target system |
| 8              | Market prices             | Market prices             |
| 9              | Commander status          | Commander status          |
| 0              | Inventory                 | Inventory                 |
| Shift+0 or F11 | Save and load Commanders  | Save and load Commanders  |
| Tab            | Ship Lab                  | Ship Lab                  |
| F12            | BBC / Hi-Res display      | BBC / Hi-Res display      |

On a Mac keyboard the F-keys may need the **fn** key held down, unless **Use F1, F2, etc. keys as standard function keys** is turned on in **System Settings › Keyboard**. The number keys always work.

## Flying and Fighting

| Action                                 | Keys           |
|---|---|
| Roll left / right                      | , / . or ← / → |
| Dive / climb                           | S / X or ↑ / ↓ |
| Speed up / slow down                   | Space / /      |
| Fire laser                             | A              |
| Arm missile (seek a target)            | T              |
| Fire locked missile                    | M              |
| Unarm missile                          | U              |
| E.C.M.                                 | E              |
| Energy bomb                            | B              |
| Torus jump (fast travel in the system) | J              |
| Docking computer on / off              | C / P          |
| Hyperspace to the target system        | H              |
| Galactic hyperdrive                    | G              |
| Escape capsule                         | Esc            |

## Menus

On the Buy, Sell and Equip screens and the Commander catalogue, **↑** and **↓** choose a line, and **Return**, **Space** or **→** buys, sells or fits it. On the Buy and Sell screens **←** sells one tonne (or kilogram) at a time.

## Xbox and PlayStation Controllers

Connect a controller by Bluetooth or USB before or during play; a banner confirms it.

| Control | In flight | In menus |
|---|---|---|
| Left stick | Roll and pitch | Move the chart cursor |
| Right stick left / right | Slow down / speed up | Move the chart cursor |
| RT / R2 | Fire laser | — |
| LT / L2 | Slow down | — |
| A / Cross | Fire laser | Confirm, buy or fit |
| B / Circle | E.C.M. if a missile is coming, otherwise unarm missile | Sell one / go back |
| X / Square | Arm missile | Save Commander (catalogue) |
| Y / Triangle | Fire a locked missile, otherwise hyperspace | Launch |
| LB / L1, RB / R1 | Slow down / speed up | — |
| D-pad | Front, rear, left, right views | Move through the menu |
| Left-stick click | Docking computer | — |
| Right-stick click | Torus jump | — |
| View / Create / touchpad | Next screen | Next screen |
| Menu / Options | Ship Lab | Ship Lab |

The controller rumbles when you are hit, when you destroy a ship, when you fire a missile or set off an energy bomb, and when you launch, dock or hyperspace.

\pagebreak

# Playing Elite

## Trading

![Buying cargo at Lave](../06_bbc_market.png)

Every system has a market. Prices depend on the system’s **economy**: agricultural worlds sell food and textiles cheaply and pay well for machinery, computers and luxuries; industrial worlds are the other way round. Station stock is limited (the **AVAIL** column, **AVAILABLE** in Hi-Res), and prices and stock change a little each time you dock.
1. Press **2** to buy. Your cash and free hold space are shown at the top.
2. Press **6** for the short range chart and move the cursor (arrow keys or the stick) to a system within range. **7** shows its economy, government and tech level.
3. Launch, hyperspace there, dock and press **3** to sell.

In Hi-Res the trading screens use the full width, and Slaves, Narcotics and Firearms are named in red, as the goods the original game treats as contraband. In this version, carrying them does not change your legal status.

![Buy Cargo in Hi-Res](../13_hires_market.png)

Gold, platinum and gem-stones are traded by the kilogram; everything else by the tonne. Your hold takes 20 tonnes, or 35 with a large cargo bay.

## Equipment

![The Equip Ship screen](../07_hires_equip.png)

Press **4** while docked to buy fuel, missiles and equipment. What is for sale depends on the system’s tech level. When you buy a laser you are asked which mount to fit it to: **1** front, **2** rear, **3** left or **4** right (or the D-pad).

## Hyperspace and the Charts

![The galactic chart](../08_hires_long_chart.png)

The **galactic chart** (**5**) shows the whole galaxy, and the **short range chart** (**6**) the systems around you, with the green circle showing your fuel range. Move the cursor to choose a target; on the galactic chart press **O** and type a name to find a planet. Press **H** in flight to jump. With a galactic hyperdrive fitted, **G** takes you to the next galaxy.

Now and then a jump goes wrong and you arrive in **witchspace**, between the stars, surrounded by Thargoids.

## Combat

![Three pirates ahead](../03_hires_combat.png)

The **scanner** in the middle of the dashboard shows ships around you as dots with stalks showing their height above or below you. Line a ship up in the sights and press **A** to fire. Lasers heat up when used for long; watch the **LT** bar (**LASER TEMP** in Hi-Res).

For missiles, press **T** to arm one; when a ship is in the sights the missile locks on, and **M** fires it. If a missile is fired at you, **E** (with an E.C.M. system fitted) destroys it. The energy bomb destroys every ship nearby.

Shields (**FS** and **AS**, or **FORE SHIELD** and **AFT SHIELD** in Hi-Res) take the first hits, then the energy banks. If they run out the game is over, unless you fit an **escape capsule** and press **Esc** in time.

## Docking

Fly back to the station: the **S** on the BBC dashboard, or the **SAFE** lamp in Hi-Res, lights when you are in its safe zone. Approach the slot face-on, matching the station’s spin. With a **docking computer** fitted, press **C** in the safe zone to let it fly you in, or **C** again to dock at once.

## Missions

Two of the original missions are here. Once you have 128 kills, while in the first or second galaxy, the Navy asks you to destroy a stolen prototype **Constrictor** (a pulse laser will not hurt it). With 650 kills you may be asked to carry secret **Thargoid battle plans**, which earns you a Naval Energy Unit.

Your legal status is on the status screen (**9**), which in Hi-Res also shows your Cobra Mk III turning beside your details and equipment.

![Commander status in Hi-Res](../12_hires_status.png)

Firing on the space station, traders or the police makes you an offender, and police Vipers will come after you; it clears slowly as you dock.

## Saving and Loading

Press **Shift+0** (or **F11**) for the Commander catalogue. **S** saves the current Commander, **N** starts a new one, and **↑ ↓ Return** loads a saved one. Three Commanders are supplied: **JAMESON** (the standard start), **MAX_EQUIPPED** (every piece of kit) and **CONSTRICTOR_HUNT** (ready for the first mission).

Saves are kept in `~/Library/Application Support/Elite/saves/`; **View › Show Saved Commanders in Finder** opens the folder.

# Display and Sound

## BBC Mode and Hi-Res

**F12** switches between the two displays at any time.
- **BBC mode** reproduces the original screen: a 256×192 Mode 4 space view above a Mode 5 four-colour dashboard, drawn with CRT scanlines. The phosphor colour can be **Classic**, **Green** or **Amber** (View menu, or the Ship Lab).
- **Hi-Res** redraws everything as smooth vectors and text at 1024×992. Its dashboard spells out every reading (**FORE SHIELD**, **FUEL**, **CABIN TEMP**, **SPEED**, **ROLL**, **DIVE/CLIMB**, **ENERGY 1**–**4**…) on bars marked in tenths, with **ECM**, **SAFE** and **DOCK** lamps and a compass that says whether it points to the station or the planet. Its scanner is a solid platform seen from above and behind, with a grid and range rings: each ship stands on a stalk above or below the plate, with a shadow where the stalk meets it, and ships further away are drawn smaller. The title page shows the ships as solid grey models, and Data on System shows the planet turning.

| ![BBC Mode](../04_bbc_combat.png) | ![Hi-Res](../03_hires_combat.png) | ![Amber Phosphor](../05_bbc_amber.png) |
|---|---|---|

## Timing

The game runs at a smooth **60 frames a second**, or the BBC Micro’s authentic **15 frames a second** (View menu, or line 6 in the Ship Lab).

## The Ship Lab

![The Ship Lab](../11_hires_lab.png)

**Tab** opens the Ship Lab, a test bench from the v1.0 versions. **←** and **→** choose any of the 31 ships, which turns on screen; **↑ ↓** and **Return** pick an option: spawn the ship ahead of you, add credits and full equipment, refill fuel and shields, turn hidden-line removal on or off, change the timing, phosphor colour or display, jump to witchspace, or dock at once.

## Sound

Synthesised BBC-style sounds for the lasers (a different note for each type), explosions, hits on your shields, missiles, the E.C.M., hyperspace, scooping and docking.

\pagebreak

# What’s New in v2.1
- **A new Hi-Res dashboard**: full-word labels, bars marked in tenths, **ECM**, **SAFE** and **DOCK** lamps, and a solid 3D scanner with a perspective grid and shadows under the ships.
- **Hi-Res screens**: full-width trading and equipment tables in larger type, with illegal goods in red; large label-and-value pages for Data on System, Status and Inventory, with a turning planet and your own Cobra Mk III.
- **Hi-Res title page**: solid, shaded ships behind larger title text.
- **The title page** no longer lists the TAB, F10 and F12 keys: they are on the strip.
- **The function-key strip** matches the other games: red bevelled keys, with the current screen and Hi-Res in blue.

The BBC display is unchanged.

# What Was New in v2.0
- **Native Mac app** in place of the v1.0 Python and Rust versions: one small app, no runtime to install.
- **Checked against v1.0**: a scripted 1,900-frame game gives an identical record and screen from both versions, and all 2,048 worlds match.
- **Commander saves** live in `~/Library/Application Support/Elite/saves/`, so the app can be kept anywhere.
- **Controller rumble** now works.
- A **View** menu for the display, phosphor, timing, function-key strip and full screen.

# Known Issues
- On the BBC short range chart, the names of close systems can overlap, and names at the right-hand edge are cut off (as in v1.0).
