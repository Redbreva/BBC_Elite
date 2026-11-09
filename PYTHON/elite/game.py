"""
Main Game Loop & State Controller for Acornsoft BBC Model B Disc Elite (1984).
"""

from __future__ import annotations
import json
import math
import os
import random
from typing import List, Optional, Tuple
import pygame

from .commander import (
    Commander,
    EQUIPMENT_CATALOG,
    VIEW_MOUNTS,
    ensure_default_saves,
)
from .controller import InputController
from .flight import SpaceBubble
from .galaxy import (
    COMMODITIES,
    PlanetarySystem,
    build_galaxy,
    distance_between,
    generate_market,
)
from .math3d import Orientation
from .renderer import BBCRenderer
from .key_strip import FunctionKeyStrip
from .ships_data import SHIP_BLUEPRINTS, TITLE_PARADE_SHIPS
from .sound import BBCSoundSystem


class EliteGame:
    """Top-level controller for BBC Micro Disc Elite."""

    def __init__(self, base_dir: str) -> None:
        pygame.init()
        pygame.display.set_caption("Acornsoft ELITE (1984 BBC Model B Disc Edition)")

        self.base_dir = base_dir
        parent_saves = os.path.join(os.path.dirname(os.path.abspath(base_dir)), "saves")
        self.saves_dir = parent_saves if os.path.isdir(os.path.dirname(os.path.abspath(base_dir))) else os.path.join(base_dir, "saves")
        self.save_files = ensure_default_saves(self.saves_dir)

        # Function Key Label Strip (BBC keyboard template strip)
        self.show_key_strip: bool = True
        self.key_strip = FunctionKeyStrip()
        self.strip_surf = pygame.Surface((1024, FunctionKeyStrip.STRIP_HEIGHT))
        self.hover_strip_btn: Optional[int] = None

        # Window: 1024x1056 (1024x992 game area + 64px function key strip)
        init_h = 1056 if self.show_key_strip else 992
        self.window = pygame.display.set_mode((1024, init_h), pygame.RESIZABLE)
        self.clock = pygame.time.Clock()

        self.renderer = BBCRenderer()
        self.sound = BBCSoundSystem(enabled=True)
        self.input = InputController()

        # Commander & Galaxy state
        self.cmdr = Commander()
        self.galaxy: List[PlanetarySystem] = build_galaxy(self.cmdr.galaxy_num)
        self.docked: bool = True
        self.bubble = SpaceBubble(self.cmdr, self.current_system)
        _, self.market_quantities = generate_market(self.current_system, self.cmdr.market_fluct)

        # Active screen mode:
        # "TITLE", "FLIGHT", "BUY", "SELL", "EQUIP", "LONG_CHART", "SHORT_CHART",
        # "SYSTEM_DATA", "MARKET_PRICES", "STATUS", "INVENTORY", "SAVE_LOAD", "MISSION", "LAB"
        self.screen_mode: str = "TITLE"
        self.view_dir: str = "FRONT"

        # Title screen rotating ship state
        self.title_ship_idx: int = 0
        self.title_ship_orient = Orientation()
        self.title_ship_z: float = 420.0
        self.title_timer: float = 0.0

        # Menu cursor & chart cursor state
        self.menu_cursor: int = 0
        self.pending_laser_key: Optional[str] = None
        self.chart_cursor_x: float = float(self.current_system.x)
        self.chart_cursor_y: float = float(self.current_system.y)
        self.chart_search_active: bool = False
        self.chart_search_text: str = ""
        self.save_status_msg: str = ""

        # Flight transient effects
        self.firing_laser_frames: int = 0
        self.laser_cooldown: float = 0.0
        self.banner_message: str = ""
        self.banner_timer: float = 0.0
        self.hyperspace_timer: float = 0.0
        self.hyperspace_galactic: bool = False
        self.hyperspace_rings: List[Tuple[float, float, float]] = []

        # Mission briefing state
        self.mission_title: str = ""
        self.mission_lines: List[str] = []
        self.mission_ship_code: Optional[str] = None

        # BBC Experimentation Lab state
        self.lab_ship_keys: List[str] = list(SHIP_BLUEPRINTS.keys())
        self.lab_ship_idx: int = 0
        self.lab_cursor: int = 0
        self.lab_orient = Orientation()
        self.authentic_bbc_fps: bool = False  # False = 60 FPS, True = 15 FPS (2MHz 6502 feel)

    @property
    def current_system(self) -> PlanetarySystem:
        return self.galaxy[self.cmdr.curr_system]

    @property
    def target_system(self) -> PlanetarySystem:
        return self.galaxy[self.cmdr.target_system]

    def show_message(self, text: str, duration: float = 2.6) -> None:
        self.banner_message = text
        self.banner_timer = duration

    def run(self) -> None:
        running = True
        while running:
            target_fps = 15 if self.authentic_bbc_fps else 60
            dt = min(0.08, self.clock.tick(target_fps) / 1000.0)

            for event in pygame.event.get():
                if event.type == pygame.QUIT:
                    running = False
                    break

                hotplug_msg = self.input.handle_joy_hotplug(event)
                if hotplug_msg:
                    self.show_message(hotplug_msg, 3.0)
                    self.sound.play("beep")

                if event.type == pygame.KEYDOWN:
                    if event.key == pygame.K_q and (event.mod & pygame.KMOD_META):
                        running = False
                        break
                    self._handle_keydown(event)
                elif event.type == pygame.MOUSEMOTION:
                    self._handle_mouse_motion(event.pos)
                elif event.type == pygame.MOUSEBUTTONDOWN:
                    if event.button == 1:
                        self._handle_mouse_click(event.pos)
                elif event.type == getattr(pygame, "CONTROLLERBUTTONDOWN", -1):
                    self._handle_joybutton(event.button)
                elif event.type == pygame.JOYBUTTONDOWN and not self.input.has_sdl_controller:
                    mapped = self.input.map_raw_joybutton(event.button)
                    if mapped is not None:
                        self._handle_joybutton(mapped)
                elif event.type == pygame.JOYHATMOTION and not self.input.has_sdl_controller:
                    self._handle_joyhat(event.value)

            self._update(dt)
            self._render()

        pygame.quit()

    # ------------------------------------------------------------------
    # INPUT HANDLING (BBC KEYBOARD + PS5 DUALSENSE CONTROLLER + MOUSE)
    # ------------------------------------------------------------------
    def _window_to_logical(self, pos: Tuple[int, int]) -> Optional[Tuple[float, float]]:
        win_w, win_h = self.window.get_size()
        strip_h = FunctionKeyStrip.STRIP_HEIGHT if self.show_key_strip else 0
        logical_w = 1024.0
        logical_h = float(992 + strip_h)
        scale = min(win_w / logical_w, win_h / logical_h)
        if scale <= 0:
            return None
        ox = (win_w - int(logical_w * scale)) // 2
        oy = (win_h - int(logical_h * scale)) // 2
        lx = (pos[0] - ox) / scale
        ly = (pos[1] - oy) / scale
        return (lx, ly)

    def _handle_mouse_motion(self, pos: Tuple[int, int]) -> None:
        if not self.show_key_strip:
            return
        log_pos = self._window_to_logical(pos)
        if log_pos is None:
            return
        lx, ly = log_pos
        strip_rect = pygame.Rect(0, 992, 1024, FunctionKeyStrip.STRIP_HEIGHT)
        prev_hover = self.hover_strip_btn
        self.hover_strip_btn = self.key_strip.get_button_at(lx, ly, strip_rect)
        if self.hover_strip_btn != prev_hover:
            try:
                if self.hover_strip_btn is not None:
                    pygame.mouse.set_cursor(pygame.SYSTEM_CURSOR_HAND)
                else:
                    pygame.mouse.set_cursor(pygame.SYSTEM_CURSOR_ARROW)
            except Exception:
                pass

    def _handle_mouse_click(self, pos: Tuple[int, int]) -> None:
        if not self.show_key_strip:
            return
        log_pos = self._window_to_logical(pos)
        if log_pos is None:
            return
        lx, ly = log_pos
        strip_rect = pygame.Rect(0, 992, 1024, FunctionKeyStrip.STRIP_HEIGHT)
        btn_idx = self.key_strip.get_button_at(lx, ly, strip_rect)
        if btn_idx is not None:
            self._trigger_function_key(btn_idx)

    def _trigger_function_key(self, index: int) -> None:
        # Title screen handling
        if self.screen_mode == "TITLE":
            if index == 0:
                self._launch_from_station()
                return
            elif index == 9:
                self.sound.play("beep")
                self.save_files = ensure_default_saves(self.saves_dir)
                self.menu_cursor = 0
                self.screen_mode = "SAVE_LOAD"
                return
            elif index == 10:
                self.sound.play("beep")
                self.screen_mode = "LAB"
                return
            elif index == 11:
                self.renderer.hires_mode = not self.renderer.hires_mode
                mode_str = "HI-RES VECTOR" if self.renderer.hires_mode else "BBC 1984 (256x248)"
                self.show_message(f"GRAPHICS: {mode_str}")
                self.sound.play("beep")
                return

        # Mission dismissal
        if self.screen_mode == "MISSION":
            self.sound.play("beep")
            self.screen_mode = "STATUS"
            return

        if index == 0:  # F0 / 1: Launch or Front View
            if self.docked:
                self._launch_from_station()
            else:
                self.screen_mode = "FLIGHT"
                self.view_dir = "FRONT"
                self.sound.play("beep")
        elif index == 1:  # F1 / 2: Buy Cargo or Rear View
            if self.docked:
                self.screen_mode = "BUY"
                self.menu_cursor = 0
            else:
                self.screen_mode = "FLIGHT"
                self.view_dir = "REAR"
            self.sound.play("beep")
        elif index == 2:  # F2 / 3: Sell Cargo or Left View
            if self.docked:
                self.screen_mode = "SELL"
                self.menu_cursor = 0
            else:
                self.screen_mode = "FLIGHT"
                self.view_dir = "LEFT"
            self.sound.play("beep")
        elif index == 3:  # F3 / 4: Equip Ship or Right View
            if self.docked:
                self.screen_mode = "EQUIP"
                self.menu_cursor = 0
                self.pending_laser_key = None
            else:
                self.screen_mode = "FLIGHT"
                self.view_dir = "RIGHT"
            self.sound.play("beep")
        elif index == 4:  # F4 / 5: Long-Range Chart
            self.screen_mode = "LONG_CHART"
            self.chart_cursor_x = float(self.target_system.x)
            self.chart_cursor_y = float(self.target_system.y)
            self.sound.play("beep")
        elif index == 5:  # F5 / 6: Short-Range Chart
            self.screen_mode = "SHORT_CHART"
            self.chart_cursor_x = float(self.target_system.x)
            self.chart_cursor_y = float(self.target_system.y)
            self.sound.play("beep")
        elif index == 6:  # F6 / 7: Data on System
            self.screen_mode = "SYSTEM_DATA"
            self.sound.play("beep")
        elif index == 7:  # F7 / 8: Market Prices
            self.screen_mode = "MARKET_PRICES"
            self.sound.play("beep")
        elif index == 8:  # F8 / 9: Commander Status
            self.screen_mode = "STATUS"
            self.sound.play("beep")
        elif index == 9:  # F9 / 0: Inventory
            self.screen_mode = "INVENTORY"
            self.sound.play("beep")
        elif index == 10:  # TAB: Lab
            self.sound.play("beep")
            if self.screen_mode == "LAB":
                self.screen_mode = "STATUS" if self.docked else "FLIGHT"
            else:
                self.screen_mode = "LAB"
        elif index == 11:  # F12: Mode
            self.renderer.hires_mode = not self.renderer.hires_mode
            mode_str = "HI-RES VECTOR" if self.renderer.hires_mode else "BBC 1984 (256x248)"
            self.show_message(f"GRAPHICS: {mode_str}")
            self.sound.play("beep")

    def _handle_keydown(self, event: pygame.event.Event) -> None:
        key = event.key

        # Toggle Function Key Strip with ` (backtick)
        if key == pygame.K_BACKQUOTE:
            self.show_key_strip = not self.show_key_strip
            tag = "ON" if self.show_key_strip else "OFF"
            self.show_message(f"FUNCTION STRIP: {tag}")
            self.sound.play("beep")
            return

        # Planet search text entry on Galactic Chart
        if self.screen_mode == "LONG_CHART" and self.chart_search_active:
            if key == pygame.K_RETURN:
                self._execute_planet_search()
                self.chart_search_active = False
            elif key == pygame.K_ESCAPE:
                self.chart_search_active = False
                self.chart_search_text = ""
            elif key == pygame.K_BACKSPACE:
                self.chart_search_text = self.chart_search_text[:-1]
            elif event.unicode and event.unicode.isalpha() and len(self.chart_search_text) < 12:
                self.chart_search_text += event.unicode.upper()
            return

        # Toggle BBC Experiment Lab with TAB
        if key == pygame.K_TAB:
            self.sound.play("beep")
            if self.screen_mode == "LAB":
                self.screen_mode = "STATUS" if self.docked else "FLIGHT"
            else:
                self.screen_mode = "LAB"
            return

        # F12: Switch between BBC 1984 Mode and Hi-Res Vector Mode (Anywhere: Title, Flight, Menus)
        if key == pygame.K_F12:
            self.renderer.hires_mode = not self.renderer.hires_mode
            mode_str = "HI-RES VECTOR" if self.renderer.hires_mode else "BBC 1984 (256x248)"
            self.show_message(f"GRAPHICS: {mode_str}")
            self.sound.play("beep")
            return

        # Title screen handling
        if self.screen_mode == "TITLE":
            if key in (pygame.K_y, pygame.K_F10, pygame.K_0):
                self.sound.play("beep")
                self.save_files = ensure_default_saves(self.saves_dir)
                self.menu_cursor = 0
                self.screen_mode = "SAVE_LOAD"
            elif key in (pygame.K_SPACE, pygame.K_RETURN, pygame.K_a, pygame.K_1, pygame.K_F1):
                self._launch_from_station()
            return

        # Mission briefing dismissal
        if self.screen_mode == "MISSION":
            if key in (pygame.K_SPACE, pygame.K_RETURN):
                self.sound.play("beep")
                self.screen_mode = "STATUS"
            return

        # BBC Function Keys f0..f9 (mapped to F1..F10 AND number keys 1..0)
        # f0 (1 / F1): Launch (if docked) or Front View (if in flight)
        if key in (pygame.K_F1, pygame.K_1) and self.pending_laser_key is None:
            if self.docked:
                self._launch_from_station()
            else:
                self.screen_mode = "FLIGHT"
                self.view_dir = "FRONT"
                self.sound.play("beep")
            return
        # f1 (2 / F2): Buy Cargo (Docked) or Rear View (In Flight)
        if key in (pygame.K_F2, pygame.K_2) and self.pending_laser_key is None:
            if self.docked:
                self.screen_mode = "BUY"
                self.menu_cursor = 0
            else:
                self.screen_mode = "FLIGHT"
                self.view_dir = "REAR"
            self.sound.play("beep")
            return
        # f2 (3 / F3): Sell Cargo (Docked) or Left View (In Flight)
        if key in (pygame.K_F3, pygame.K_3) and self.pending_laser_key is None:
            if self.docked:
                self.screen_mode = "SELL"
                self.menu_cursor = 0
            else:
                self.screen_mode = "FLIGHT"
                self.view_dir = "LEFT"
            self.sound.play("beep")
            return
        # f3 (4 / F4): Equip Ship (Docked) or Right View (In Flight)
        if key in (pygame.K_F4, pygame.K_4) and self.pending_laser_key is None:
            if self.docked:
                self.screen_mode = "EQUIP"
                self.menu_cursor = 0
                self.pending_laser_key = None
            else:
                self.screen_mode = "FLIGHT"
                self.view_dir = "RIGHT"
            self.sound.play("beep")
            return
        # f4 (5 / F5): Long-Range Galactic Chart
        if key in (pygame.K_F5, pygame.K_5):
            self.screen_mode = "LONG_CHART"
            self.chart_cursor_x = float(self.target_system.x)
            self.chart_cursor_y = float(self.target_system.y)
            self.sound.play("beep")
            return
        # f5 (6 / F6): Short-Range Chart
        if key in (pygame.K_F6, pygame.K_6):
            self.screen_mode = "SHORT_CHART"
            self.chart_cursor_x = float(self.target_system.x)
            self.chart_cursor_y = float(self.target_system.y)
            self.sound.play("beep")
            return
        # f6 (7 / F7): Data on System
        if key in (pygame.K_F7, pygame.K_7):
            self.screen_mode = "SYSTEM_DATA"
            self.sound.play("beep")
            return
        # f7 (8 / F8): Market Prices
        if key in (pygame.K_F8, pygame.K_8):
            self.screen_mode = "MARKET_PRICES"
            self.sound.play("beep")
            return
        # f8 (9 / F9): Commander Status
        if key in (pygame.K_F9, pygame.K_9):
            self.screen_mode = "STATUS"
            self.sound.play("beep")
            return
        # f9 (0 / F10): Inventory (or Shift+0 / F11 for Save/Load Catalogue)
        if key in (pygame.K_F10, pygame.K_0):
            if event.mod & pygame.KMOD_SHIFT:
                self.save_files = ensure_default_saves(self.saves_dir)
                self.menu_cursor = 0
                self.save_status_msg = ""
                self.screen_mode = "SAVE_LOAD"
            else:
                self.screen_mode = "INVENTORY"
            self.sound.play("beep")
            return
        if key == pygame.K_F11:
            self.save_files = ensure_default_saves(self.saves_dir)
            self.menu_cursor = 0
            self.save_status_msg = ""
            self.screen_mode = "SAVE_LOAD"
            self.sound.play("beep")
            return

        # Screen-specific navigation keys
        if self.screen_mode in ("BUY", "SELL"):
            if key == pygame.K_UP:
                self.menu_cursor = (self.menu_cursor - 1) % len(COMMODITIES)
                self.sound.play("beep")
            elif key == pygame.K_DOWN:
                self.menu_cursor = (self.menu_cursor + 1) % len(COMMODITIES)
                self.sound.play("beep")
            elif key in (pygame.K_RETURN, pygame.K_RIGHT, pygame.K_SPACE):
                if self.screen_mode == "BUY":
                    self._buy_commodity(self.menu_cursor, 1)
                else:
                    self._sell_commodity(self.menu_cursor, all_units=True)
            elif key == pygame.K_LEFT:
                self._sell_commodity(self.menu_cursor, all_units=False)
            return

        if self.screen_mode == "EQUIP":
            self._handle_equip_key(key)
            return

        if self.screen_mode == "SAVE_LOAD":
            self._handle_save_load_key(key)
            return

        if self.screen_mode == "LAB":
            self._handle_lab_key(key)
            return

        if self.screen_mode == "LONG_CHART" and key == pygame.K_o:
            self.chart_search_active = True
            self.chart_search_text = ""
            self.sound.play("beep")
            return

        # In-Flight Combat & Navigation Hotkeys
        if not self.docked:
            if key == pygame.K_t:  # Target missile
                if self.cmdr.missiles > 0:
                    self.bubble.missile_state = "SEEKING"
                    self.show_message("MISSILE ARMED - SEEKING TARGET")
                    self.sound.play("beep")
                else:
                    self.sound.play("boop")
            elif key == pygame.K_u:  # Unarm missile
                self.bubble.missile_state = "NONE"
                self.bubble.missile_target_uid = None
                self.show_message("MISSILE UNARMED")
                self.sound.play("boop")
            elif key == pygame.K_m:  # Fire locked missile
                target = self.bubble.launch_player_missile()
                if target is not None:
                    self.sound.play("missile")
                    self.input.rumble(0.5, 0.7, 160)
                    self.show_message(f"MISSILE LAUNCHED AT {target.blueprint.name.upper()}")
                else:
                    self.sound.play("boop")
            elif key == pygame.K_e:  # E.C.M.
                if self.cmdr.ecm_system and self.bubble.energy > 25.0:
                    self.bubble.ecm_timer = 2.2
                    self.sound.play("ecm")
                    self.show_message("E.C.M. SYSTEM ACTIVE")
                else:
                    self.sound.play("boop")
            elif key == pygame.K_b:  # Energy Bomb
                if self.cmdr.energy_bomb:
                    self.cmdr.energy_bomb = False
                    destroyed = self.bubble.trigger_energy_bomb()
                    self.sound.play("explosion")
                    self.input.rumble(0.9, 1.0, 350)
                    for _, bounty in destroyed:
                        self.cmdr.credits_tenths += bounty
                        self.cmdr.score_kills += 1
                    self.show_message("ENERGY BOMB DETONATED!")
                else:
                    self.sound.play("boop")
            elif key == pygame.K_c:  # Activate Docking Computer
                if self.cmdr.docking_computer:
                    if self.bubble.in_safe_zone:
                        if self.bubble.docking_computer_on:
                            # Pressing C a second time while in safe zone completes instant dock!
                            self._complete_docking()
                        else:
                            self.bubble.docking_computer_on = True
                            self.sound.play("dock")
                            self.show_message("DOCKING COMPUTER ENGAGED (PRESS C FOR INSTANT)")
                    else:
                        self.sound.play("boop")
                        self.show_message("MUST BE IN STATION SAFE ZONE (S)")
                else:
                    self.sound.play("boop")
                    self.show_message("NO DOCKING COMPUTER FITTED")
            elif key == pygame.K_p:  # Disengage Docking Computer
                self.bubble.docking_computer_on = False
                self.sound.play("boop")
                self.show_message("DOCKING COMPUTER OFF")
            elif key == pygame.K_j:  # In-system Torus Jump Drive
                self.screen_mode = "FLIGHT"
                msg = self.bubble.perform_torus_jump()
                if msg:
                    self.show_message(msg, 1.5)
                    self.sound.play("boop")
                else:
                    self.sound.play("beep")
            elif key == pygame.K_h:  # Hyperspace Jump to target system
                self._start_hyperspace(galactic=False)
            elif key == pygame.K_g:  # Galactic Hyperdrive
                self._start_hyperspace(galactic=True)
            elif key == pygame.K_ESCAPE:  # Escape Capsule
                if self.cmdr.escape_capsule:
                    self.cmdr.escape_capsule = False
                    self.cmdr.cargo = [0] * 17
                    self.sound.play("hyperspace")
                    self._complete_docking()
                    self.show_message("ESCAPE CAPSULE DEPLOYED")

    def _handle_joybutton(self, button: int) -> None:
        """
        Map PS5 DualSense Controller buttons across Flight and Docked Menus:
        - 0 (Cross X): Fire Laser (in flight) / Select or Buy (in menus) / Launch (on Title)
        - 1 (Circle O): Unarm Missile (in flight) / Sell 1 or Back to Flight/Status
        - 2 (Square): Arm/Target Missile (in flight) / Save Commander (in Save menu)
        - 3 (Triangle): Fire Missile (in flight) / Start Hyperspace Jump ('H')
        - 4 (Create/Share) or 15 (Touchpad): Cycle through BBC Function Key screens
        - 6 (Options): Toggle BBC Experiment Lab (same as TAB)
        - 7 (L3 Stick Click): Engage Docking Computer ('C')
        - 8 (R3 Stick Click): Torus Jump Drive ('J')
        - 11..14 (D-Pad Up/Down/Left/Right): Switch views in flight or navigate menus!
        """
        if self.screen_mode == "TITLE":
            if button in (0, 6, 15):
                self._launch_from_station()
            elif button in (2, 3):
                self.screen_mode = "SAVE_LOAD"
            return

        if self.screen_mode == "MISSION":
            if button in (0, 1, 6):
                self.screen_mode = "STATUS"
            return

        # Options button (6): Toggle Experiment Lab
        if button == 6:
            self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_TAB, mod=0, unicode=""))
            return

        # Create/Share (4) or Touchpad Click (15): Cycle screens
        if button in (4, 15):
            cycle_docked = ["STATUS", "BUY", "SELL", "EQUIP", "SHORT_CHART", "LONG_CHART", "SYSTEM_DATA", "MARKET_PRICES", "INVENTORY", "SAVE_LOAD"]
            cycle_flight = ["FLIGHT", "SHORT_CHART", "LONG_CHART", "SYSTEM_DATA", "MARKET_PRICES", "STATUS", "INVENTORY"]
            seq = cycle_docked if self.docked else cycle_flight
            try:
                idx = (seq.index(self.screen_mode) + 1) % len(seq)
            except ValueError:
                idx = 0
            self.screen_mode = seq[idx]
            self.menu_cursor = 0
            self.sound.play("beep")
            return

        # D-Pad buttons on macOS SDL2 DualSense (11=Up, 12=Down, 13=Left, 14=Right)
        if button in (11, 12, 13, 14):
            self._handle_dpad_direction(
                dx=(-1 if button == 13 else (1 if button == 14 else 0)),
                dy=(-1 if button == 11 else (1 if button == 12 else 0)),
            )
            return

        # Menu actions for Cross (0), Circle (1), Square (2), Triangle (3)
        if self.screen_mode in ("BUY", "SELL", "EQUIP", "SAVE_LOAD", "LAB"):
            if button == 0:  # Cross (X) = Confirm / Buy
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_RETURN, mod=0, unicode=""))
            elif button == 1:  # Circle (O) = Sell 1 / Back
                if self.screen_mode in ("BUY", "SELL"):
                    self._sell_commodity(self.menu_cursor, all_units=False)
                else:
                    self.screen_mode = "STATUS" if self.docked else "FLIGHT"
                    self.sound.play("beep")
            elif button == 2 and self.screen_mode == "SAVE_LOAD":
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_s, mod=0, unicode="s"))
            elif button == 3 and self.docked:
                self._launch_from_station()
            return

        # In-flight PS5 Controller combat & navigation buttons
        if not self.docked:
            if button == 2:  # Square = Target Missile ('T')
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_t, mod=0, unicode="t"))
            elif button == 3:  # Triangle = Fire Missile (if locked) else Hyperspace ('H')
                if self.bubble.missile_state == "LOCKED":
                    self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_m, mod=0, unicode="m"))
                else:
                    self._start_hyperspace(galactic=False)
            elif button == 1:  # Circle = E.C.M. (if missile incoming) or Unarm missile
                if any(s.role == "missile" and s.hostile for s in self.bubble.ships) and self.cmdr.ecm_system:
                    self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_e, mod=0, unicode="e"))
                else:
                    self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_u, mod=0, unicode="u"))
            elif button == 7:  # L3 = Docking Computer ('C')
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_c, mod=0, unicode="c"))
            elif button == 8:  # R3 = Torus Jump Drive ('J')
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_j, mod=0, unicode="j"))

    def _handle_joyhat(self, value: Tuple[int, int]) -> None:
        hx, hy = value
        if hx != 0 or hy != 0:
            self._handle_dpad_direction(dx=hx, dy=-hy)

    def _handle_dpad_direction(self, dx: int, dy: int) -> None:
        if self.screen_mode == "EQUIP" and self.pending_laser_key is not None:
            if dy < 0:
                self._mount_pending_laser("FRONT")
            elif dy > 0:
                self._mount_pending_laser("REAR")
            elif dx < 0:
                self._mount_pending_laser("LEFT")
            elif dx > 0:
                self._mount_pending_laser("RIGHT")
            return

        if self.screen_mode in ("BUY", "SELL", "EQUIP", "SAVE_LOAD", "LAB"):
            if dy < 0:
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_UP, mod=0, unicode=""))
            elif dy > 0:
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_DOWN, mod=0, unicode=""))
            elif dx < 0:
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_LEFT, mod=0, unicode=""))
            elif dx > 0:
                self._handle_keydown(pygame.event.Event(pygame.KEYDOWN, key=pygame.K_RIGHT, mod=0, unicode=""))
            return

        if not self.docked and self.screen_mode == "FLIGHT":
            if dy < 0:
                self.view_dir = "FRONT"
            elif dy > 0:
                self.view_dir = "REAR"
            elif dx < 0:
                self.view_dir = "LEFT"
            elif dx > 0:
                self.view_dir = "RIGHT"
            self.sound.play("beep")

    # ------------------------------------------------------------------
    # MARKET, EQUIPMENT, SAVE/LOAD & EXPERIMENT LAB ACTIONS
    # ------------------------------------------------------------------
    def _buy_commodity(self, idx: int, amount: int = 1) -> None:
        prices, _ = generate_market(self.current_system, self.cmdr.market_fluct)
        good = COMMODITIES[idx]
        if self.market_quantities[idx] <= 0:
            self.sound.play("boop")
            return
        if self.cmdr.credits_tenths < prices[idx]:
            self.sound.play("boop")
            return
        item_grams = 1_000_000 if good.units == 0 else (1_000 if good.units == 1 else 1)
        if self.cmdr.cargo_grams_free < item_grams:
            self.sound.play("boop")
            return

        self.cmdr.credits_tenths -= prices[idx]
        self.cmdr.cargo[idx] += 1
        self.market_quantities[idx] -= 1
        self.sound.play("beep")
        if idx in (3, 6, 10):  # Slaves, Narcotics, Firearms increase legal status slightly on launch
            pass

    def _sell_commodity(self, idx: int, all_units: bool = False) -> None:
        if self.cmdr.cargo[idx] <= 0:
            self.sound.play("boop")
            return
        prices, _ = generate_market(self.current_system, self.cmdr.market_fluct)
        qty = self.cmdr.cargo[idx] if all_units else 1
        self.cmdr.cargo[idx] -= qty
        self.market_quantities[idx] = min(63, self.market_quantities[idx] + qty)
        self.cmdr.credits_tenths += prices[idx] * qty
        self.sound.play("beep")

    def _handle_equip_key(self, key: int) -> None:
        avail_items = [
            item for item in EQUIPMENT_CATALOG
            if item.tech_level <= self.current_system.display_tech_level or item.key in ("FUEL", "MISSILE")
        ]
        if not avail_items:
            return

        if self.pending_laser_key is not None:
            mount_map = {
                pygame.K_1: "FRONT",
                pygame.K_2: "REAR",
                pygame.K_3: "LEFT",
                pygame.K_4: "RIGHT",
                pygame.K_UP: "FRONT",
                pygame.K_DOWN: "REAR",
                pygame.K_LEFT: "LEFT",
                pygame.K_RIGHT: "RIGHT",
            }
            if key in mount_map:
                self._mount_pending_laser(mount_map[key])
            elif key == pygame.K_ESCAPE:
                self.pending_laser_key = None
            return

        if key == pygame.K_UP:
            self.menu_cursor = (self.menu_cursor - 1) % len(avail_items)
            self.sound.play("beep")
        elif key == pygame.K_DOWN:
            self.menu_cursor = (self.menu_cursor + 1) % len(avail_items)
            self.sound.play("beep")
        elif key in (pygame.K_RETURN, pygame.K_SPACE, pygame.K_RIGHT):
            item = avail_items[self.menu_cursor]
            self._purchase_equipment(item.key, item.price)

    def _purchase_equipment(self, key: str, price: int) -> None:
        if key == "FUEL":
            needed = max(0, self.cmdr.max_fuel_tenths - self.cmdr.fuel_tenths)
            cost = needed * price
            if needed <= 0 or self.cmdr.credits_tenths < cost:
                self.sound.play("boop")
                return
            self.cmdr.credits_tenths -= cost
            self.cmdr.fuel_tenths = self.cmdr.max_fuel_tenths
            self.bubble.front_shield = 255.0
            self.bubble.aft_shield = 255.0
            self.bubble.energy = 255.0
            self.sound.play("beep")
            return

        if self.cmdr.credits_tenths < price:
            self.sound.play("boop")
            return

        if key == "MISSILE":
            if self.cmdr.missiles >= 4:
                self.sound.play("boop")
                return
            self.cmdr.credits_tenths -= price
            self.cmdr.missiles += 1
            self.sound.play("beep")
        elif key == "LARGE_CARGO" and not self.cmdr.large_cargo_bay:
            self.cmdr.credits_tenths -= price
            self.cmdr.large_cargo_bay = True
            self.cmdr.cargo_capacity = 35
            self.sound.play("beep")
        elif key == "ECM" and not self.cmdr.ecm_system:
            self.cmdr.credits_tenths -= price
            self.cmdr.ecm_system = True
            self.sound.play("beep")
        elif key == "FUEL_SCOOPS" and not self.cmdr.fuel_scoops:
            self.cmdr.credits_tenths -= price
            self.cmdr.fuel_scoops = True
            self.sound.play("beep")
        elif key == "ESCAPE_CAPSULE" and not self.cmdr.escape_capsule:
            self.cmdr.credits_tenths -= price
            self.cmdr.escape_capsule = True
            self.sound.play("beep")
        elif key == "ENERGY_BOMB" and not self.cmdr.energy_bomb:
            self.cmdr.credits_tenths -= price
            self.cmdr.energy_bomb = True
            self.sound.play("beep")
        elif key == "ENERGY_UNIT" and not self.cmdr.extra_energy_unit:
            self.cmdr.credits_tenths -= price
            self.cmdr.extra_energy_unit = True
            self.sound.play("beep")
        elif key == "DOCKING_COMP" and not self.cmdr.docking_computer:
            self.cmdr.credits_tenths -= price
            self.cmdr.docking_computer = True
            self.sound.play("beep")
        elif key == "GAL_HYPERDRIVE" and not self.cmdr.galactic_hyperdrive:
            self.cmdr.credits_tenths -= price
            self.cmdr.galactic_hyperdrive = True
            self.sound.play("beep")
        elif key in ("PULSE_LASER", "BEAM_LASER", "MINING_LASER", "MILITARY_LASER"):
            self.pending_laser_key = key
            self.sound.play("beep")
        else:
            self.sound.play("boop")

    def _mount_pending_laser(self, view_mount: str) -> None:
        if self.pending_laser_key is None or view_mount not in VIEW_MOUNTS:
            return
        item = next((i for i in EQUIPMENT_CATALOG if i.key == self.pending_laser_key), None)
        if item is None:
            self.pending_laser_key = None
            return
        # Refund existing laser on that mount if present
        old_key = self.cmdr.lasers.get(view_mount, "NONE")
        refund = 0
        if old_key != "NONE":
            old_item = next((i for i in EQUIPMENT_CATALOG if i.key == old_key), None)
            if old_item is not None:
                refund = old_item.price
        net_cost = item.price - refund
        if self.cmdr.credits_tenths < net_cost:
            self.sound.play("boop")
            self.pending_laser_key = None
            return
        self.cmdr.credits_tenths -= net_cost
        self.cmdr.lasers[view_mount] = self.pending_laser_key
        self.pending_laser_key = None
        self.sound.play("beep")

    def _handle_save_load_key(self, key: int) -> None:
        if key == pygame.K_UP and self.save_files:
            self.menu_cursor = (self.menu_cursor - 1) % len(self.save_files)
            self.sound.play("beep")
        elif key == pygame.K_DOWN and self.save_files:
            self.menu_cursor = (self.menu_cursor + 1) % len(self.save_files)
            self.sound.play("beep")
        elif key in (pygame.K_RETURN, pygame.K_SPACE) and self.save_files:
            fname = self.save_files[self.menu_cursor]
            path = os.path.join(self.saves_dir, fname)
            try:
                with open(path, "r", encoding="utf-8") as f:
                    data = json.load(f)
                self.cmdr = Commander.from_dict(data)
                self.galaxy = build_galaxy(self.cmdr.galaxy_num)
                self.docked = True
                self.bubble = SpaceBubble(self.cmdr, self.current_system)
                _, self.market_quantities = generate_market(self.current_system, self.cmdr.market_fluct)
                self.save_status_msg = f"LOADED {fname}"
                self.sound.play("dock")
                self.screen_mode = "STATUS"
            except Exception:
                self.save_status_msg = "ERROR LOADING FILE"
                self.sound.play("boop")
        elif key == pygame.K_s:
            fname = f"{self.cmdr.name.upper()}.cmdr"
            path = os.path.join(self.saves_dir, fname)
            with open(path, "w", encoding="utf-8") as f:
                json.dump(self.cmdr.to_dict(), f, indent=2)
            self.save_files = ensure_default_saves(self.saves_dir)
            self.save_status_msg = f"SAVED TO {fname}"
            self.sound.play("dock")
        elif key == pygame.K_n:
            self.cmdr = Commander()
            self.galaxy = build_galaxy(1)
            self.docked = True
            self.bubble = SpaceBubble(self.cmdr, self.current_system)
            _, self.market_quantities = generate_market(self.current_system, self.cmdr.market_fluct)
            self.save_status_msg = "NEW COMMANDER JAMESON READY"
            self.sound.play("beep")

    def _handle_lab_key(self, key: int) -> None:
        if key == pygame.K_UP:
            self.lab_cursor = (self.lab_cursor - 1) % 10
            self.sound.play("beep")
        elif key == pygame.K_DOWN:
            self.lab_cursor = (self.lab_cursor + 1) % 10
            self.sound.play("beep")
        elif key == pygame.K_LEFT:
            self.lab_ship_idx = (self.lab_ship_idx - 1) % len(self.lab_ship_keys)
            self.sound.play("beep")
        elif key == pygame.K_RIGHT:
            self.lab_ship_idx = (self.lab_ship_idx + 1) % len(self.lab_ship_keys)
            self.sound.play("beep")
        elif key in (pygame.K_RETURN, pygame.K_SPACE):
            code = self.lab_ship_keys[self.lab_ship_idx]
            if self.lab_cursor == 0:
                self.lab_ship_idx = (self.lab_ship_idx + 1) % len(self.lab_ship_keys)
            elif self.lab_cursor == 1:
                if self.docked:
                    self._launch_from_station()
                self.bubble.spawn_ship(code, (0.0, 0.0, 520.0))
                self.screen_mode = "FLIGHT"
                self.show_message(f"SPAWNED {SHIP_BLUEPRINTS[code].name.upper()}")
            elif self.lab_cursor == 2:
                self.cmdr.credits_tenths += 50000
                self.cmdr.large_cargo_bay = True
                self.cmdr.cargo_capacity = 35
                self.cmdr.ecm_system = True
                self.cmdr.fuel_scoops = True
                self.cmdr.escape_capsule = True
                self.cmdr.energy_bomb = True
                self.cmdr.extra_energy_unit = True
                self.cmdr.docking_computer = True
                self.cmdr.galactic_hyperdrive = True
                self.cmdr.missiles = 4
                self.cmdr.lasers["FRONT"] = "MILITARY_LASER"
                self.cmdr.lasers["REAR"] = "MILITARY_LASER"
            elif self.lab_cursor == 3:
                self.cmdr.fuel_tenths = self.cmdr.max_fuel_tenths
                self.bubble.front_shield = 255.0
                self.bubble.aft_shield = 255.0
                self.bubble.energy = 255.0
                self.bubble.laser_temp = 0.0
            elif self.lab_cursor == 4:
                self.renderer.backface_culling = not self.renderer.backface_culling
            elif self.lab_cursor == 5:
                self.authentic_bbc_fps = not self.authentic_bbc_fps
            elif self.lab_cursor == 6:
                modes = ["CLASSIC", "GREEN", "AMBER"]
                self.renderer.phosphor_mode = modes[(modes.index(self.renderer.phosphor_mode) + 1) % len(modes)]
            elif self.lab_cursor == 7:
                self.renderer.hires_mode = not self.renderer.hires_mode
            elif self.lab_cursor == 8:
                self.docked = False
                self.bubble = SpaceBubble(self.cmdr, self.current_system, witchspace=True)
                self.screen_mode = "FLIGHT"
                self.show_message("WITCHSPACE DRIVE MALFUNCTION!")
            elif self.lab_cursor == 9:
                self._complete_docking()
            self.sound.play("beep")

    # ------------------------------------------------------------------
    # LAUNCHING, DOCKING & HYPERSPACE
    # ------------------------------------------------------------------
    def _launch_from_station(self) -> None:
        self.docked = False
        self.screen_mode = "FLIGHT"
        self.view_dir = "FRONT"
        self.bubble = SpaceBubble(self.cmdr, self.current_system, witchspace=False)
        self.sound.play("hyperspace")
        self.input.rumble(0.3, 0.5, 180)
        self.show_message(f"LAUNCHED FROM {self.current_system.name.upper()} STATION")

    def _complete_docking(self) -> None:
        self.docked = True
        self.bubble.docking_computer_on = False
        self.bubble.front_shield = 255.0
        self.bubble.aft_shield = 255.0
        self.bubble.energy = 255.0
        self.bubble.laser_temp = 0.0
        self.bubble.cabin_temp = 30.0
        self.bubble.missile_state = "NONE"
        self.cmdr.market_fluct = random.randint(0, 255)
        # Decay minor offender status on docking
        if 0 < self.cmdr.legal_status < 50:
            self.cmdr.legal_status = max(0, self.cmdr.legal_status - 1)
        self.sound.play("dock")
        self.input.rumble(0.25, 0.4, 150)

        # Check Disc Version Special Missions!
        if self._check_disc_missions():
            self.screen_mode = "MISSION"
        else:
            self.screen_mode = "STATUS"

    def _check_disc_missions(self) -> bool:
        """Check if a 1984 BBC Disc Elite special mission briefing triggers on docking."""
        # Mission 1 Offer: Constrictor Hunt
        if self.cmdr.mission1_stage == 0 and self.cmdr.score_kills >= 128 and self.cmdr.galaxy_num in (1, 2):
            self.cmdr.mission1_stage = 1
            self.mission_title = "INCOMING NAVAL MESSAGE"
            self.mission_ship_code = "CONSTRICTOR"
            self.mission_lines = [
                "Greetings Commander! I am Captain Curruthers of Her Majesty's Space Navy.",
                "The prototype stealth ship CONSTRICTOR was stolen from our top secret yard.",
                "It was last tracked heading toward REESDICE. Destroy it with Military Lasers!",
            ]
            return True

        # Mission 1 Completion Reward
        if self.cmdr.mission1_stage == 3:
            self.cmdr.mission1_stage = 4
            self.cmdr.credits_tenths += 50000  # 5,000.0 Cr reward!
            self.cmdr.score_kills += 256
            self.mission_title = "CONSTRICTOR DESTROYED!"
            self.mission_ship_code = "CONSTRICTOR"
            self.mission_lines = [
                "Splendid work Commander! The Constrictor menace has been eliminated.",
                "Her Majesty's Space Navy has transferred 5000.0 Cr to your account.",
            ]
            return True

        # Mission 2 Offer: Thargoid Plans (after Mission 1, in Galaxy 3 or high score)
        if self.cmdr.mission1_stage == 4 and self.cmdr.mission2_stage == 0 and self.cmdr.score_kills >= 650:
            self.cmdr.mission2_stage = 1
            self.mission_title = "SECRET NAVAL BRIEFING"
            self.mission_ship_code = "THARGOID"
            self.mission_lines = [
                "Attention Commander: We have recovered Thargoid Battle Plans.",
                "Deliver them safely and you will be fitted with an experimental Naval Energy Unit!",
            ]
            return True

        if self.cmdr.mission2_stage == 1 and self.cmdr.curr_system == 31:
            self.cmdr.mission2_stage = 2
            self.cmdr.naval_energy_unit = True
            self.mission_title = "NAVAL ENERGY UNIT FITTED"
            self.mission_ship_code = "VIPER"
            self.mission_lines = [
                "The Thargoid plans have been decoded by Naval Intelligence.",
                "Your Cobra Mk III is now equipped with the Naval Energy Unit!",
            ]
            return True

        return False

    def _start_hyperspace(self, galactic: bool = False) -> None:
        if self.docked or self.hyperspace_timer > 0.0:
            return
        if galactic:
            if not self.cmdr.galactic_hyperdrive:
                self.sound.play("boop")
                self.show_message("NO GALACTIC HYPERDRIVE FITTED")
                return
            self.hyperspace_galactic = True
            self.hyperspace_timer = 2.8
            self.hyperspace_rings = [(128.0, 96.0, float(r)) for r in range(10, 95, 16)]
            self.sound.play("hyperspace")
            self.input.rumble(0.7, 0.9, 450)
            self.show_message(f"GALACTIC HYPERDRIVE TO GALAXY {(self.cmdr.galaxy_num % 8) + 1}")
            return

        dist = distance_between(self.current_system, self.target_system)
        if dist == 0 and not self.bubble.witchspace:
            self.sound.play("boop")
            self.show_message("SELECT A TARGET SYSTEM ON CHART")
            return
        if dist > self.cmdr.fuel_tenths:
            self.sound.play("boop")
            self.show_message("INSUFFICIENT FUEL FOR JUMP")
            return

        self.hyperspace_galactic = False
        self.hyperspace_timer = 2.5
        self.hyperspace_rings = [(128.0, 96.0, float(r)) for r in range(10, 95, 16)]
        self.sound.play("hyperspace")
        self.input.rumble(0.6, 0.8, 350)
        self.show_message(f"HYPERSPACE TO {self.target_system.name.upper()}")

    def _complete_hyperspace(self) -> None:
        if self.hyperspace_galactic:
            self.cmdr.galactic_hyperdrive = False
            self.cmdr.galaxy_num = (self.cmdr.galaxy_num % 8) + 1
            self.galaxy = build_galaxy(self.cmdr.galaxy_num)
            self.cmdr.curr_system = 0
            self.cmdr.target_system = 0
            _, self.market_quantities = generate_market(self.current_system, self.cmdr.market_fluct)
            self.bubble = SpaceBubble(self.cmdr, self.current_system)
            self.bubble.setup_arrival_from_hyperspace()
            self.screen_mode = "FLIGHT"
            self.view_dir = "FRONT"
            return

        dist = distance_between(self.current_system, self.target_system)
        self.cmdr.fuel_tenths = max(0, self.cmdr.fuel_tenths - dist)
        self.cmdr.curr_system = self.cmdr.target_system
        self.cmdr.market_fluct = random.randint(0, 255)
        _, self.market_quantities = generate_market(self.current_system, self.cmdr.market_fluct)
        self.chart_cursor_x = float(self.current_system.x)
        self.chart_cursor_y = float(self.current_system.y)

        # Small chance of Witchspace Thargoid interception (3%)
        enter_witchspace = random.random() < 0.03
        self.bubble = SpaceBubble(self.cmdr, self.current_system, witchspace=enter_witchspace)
        if not enter_witchspace:
            self.bubble.setup_arrival_from_hyperspace()
            self.show_message(f"ARRIVED AT {self.current_system.name.upper()}")
        else:
            self.show_message("DRIVE MALFUNCTION - WITCHSPACE!")
        self.screen_mode = "FLIGHT"
        self.view_dir = "FRONT"

    def _execute_planet_search(self) -> None:
        query = self.chart_search_text.strip().upper()
        if not query:
            return
        for sys_obj in self.galaxy:
            if sys_obj.name.upper() == query or sys_obj.name.upper().startswith(query):
                self.cmdr.target_system = sys_obj.index
                self.chart_cursor_x = float(sys_obj.x)
                self.chart_cursor_y = float(sys_obj.y)
                self.sound.play("beep")
                return
        self.sound.play("boop")

    # ------------------------------------------------------------------
    # PER-FRAME UPDATE
    # ------------------------------------------------------------------
    def _update(self, dt: float) -> None:
        keys = pygame.key.get_pressed()

        if self.banner_timer > 0.0:
            self.banner_timer = max(0.0, self.banner_timer - dt)
            if self.banner_timer == 0.0:
                self.banner_message = ""

        # Title screen 3D ship parade animation
        if self.screen_mode == "TITLE":
            self.title_ship_orient.rotate_local(0.95 * dt, 1.35 * dt, 0.35 * dt)
            self.title_timer += dt
            if self.title_timer < 2.2:
                self.title_ship_z = max(185.0, 420.0 - self.title_timer * 110.0)
            elif self.title_timer > 6.5:
                self.title_timer = 0.0
                self.title_ship_idx = (self.title_ship_idx + 1) % len(TITLE_PARADE_SHIPS)
                self.title_ship_z = 420.0
            return

        if self.screen_mode in ("LAB", "MISSION"):
            self.lab_orient.rotate_local(0.8 * dt, 1.2 * dt, 0.25 * dt)
            return

        # Move crosshairs on Short or Long Range Chart
        if self.screen_mode in ("SHORT_CHART", "LONG_CHART") and not self.chart_search_active:
            dx, dy = self.input.get_chart_cursor_delta(keys)
            if abs(dx) > 0.01 or abs(dy) > 0.01:
                speed = 28.0 if self.screen_mode == "SHORT_CHART" else 68.0
                self.chart_cursor_x = max(0.0, min(255.0, self.chart_cursor_x + dx * speed * dt))
                self.chart_cursor_y = max(0.0, min(255.0, self.chart_cursor_y + dy * speed * dt))
                # Snap target_system to nearest system to cursor
                best_sys = min(
                    self.galaxy,
                    key=lambda s: (s.x - self.chart_cursor_x) ** 2 + (s.y - self.chart_cursor_y) ** 2,
                )
                self.cmdr.target_system = best_sys.index

        if self.docked:
            return

        # Hyperspace tunnel sequence
        if self.hyperspace_timer > 0.0:
            self.hyperspace_timer -= dt
            for i, (rx, ry, rr) in enumerate(self.hyperspace_rings):
                nr = rr + 95.0 * dt
                if nr > 110.0:
                    nr -= 100.0
                self.hyperspace_rings[i] = (
                    128.0 + math.sin(self.hyperspace_timer * 6.0 + i) * 14.0,
                    96.0 + math.cos(self.hyperspace_timer * 5.0 + i) * 14.0,
                    nr,
                )
            if self.hyperspace_timer <= 0.0:
                self.hyperspace_rings.clear()
                self._complete_hyperspace()
            return

        # Poll PS5 DualSense + Keyboard flight controls
        ctrl = self.input.poll_flight_controls(keys)

        if self.laser_cooldown > 0.0:
            self.laser_cooldown = max(0.0, self.laser_cooldown - dt)
        if self.firing_laser_frames > 0:
            self.firing_laser_frames -= 1

        if ctrl.fire_laser and self.laser_cooldown <= 0.0 and self.screen_mode == "FLIGHT":
            fired, hit_ship, destroyed = self.bubble.fire_player_laser(self.view_dir)
            if fired:
                ltype = self.cmdr.lasers.get(self.view_dir, "PULSE_LASER")
                self.laser_cooldown = 0.14 if ltype != "BEAM_LASER" else 0.09
                self.firing_laser_frames = 3
                snd_map = {
                    "PULSE_LASER": "laser_pulse",
                    "BEAM_LASER": "laser_beam",
                    "MILITARY_LASER": "laser_military",
                    "MINING_LASER": "laser_mining",
                }
                self.sound.play(snd_map.get(ltype, "laser_pulse"))
                if destroyed and hit_ship is not None:
                    self.sound.play("explosion")
                    self.input.rumble(0.7, 0.9, 240)
                    self.cmdr.score_kills += 1
                    if hit_ship.blueprint.bounty > 0:
                        self.cmdr.credits_tenths += hit_ship.blueprint.bounty
                        b_str = f"{hit_ship.blueprint.bounty / 10.0:.1f} Cr"
                        self.show_message(f"{hit_ship.blueprint.name.upper()} DESTROYED (+{b_str})")
                    if self.cmdr.score_kills % 256 == 0:
                        self.show_message("RIGHT ON COMMANDER!")
                elif hit_ship is not None:
                    self.sound.play("hit_enemy")
                    self.input.rumble(0.2, 0.35, 65)

        # Advance 3D space bubble
        events = self.bubble.update(dt, ctrl.roll, ctrl.pitch, ctrl.speed_delta)

        if events["docked"]:
            self._complete_docking()
            return

        if events["player_died"]:
            self.sound.play("explosion")
            self.input.rumble(1.0, 1.0, 600)
            self.docked = True
            self.screen_mode = "TITLE"
            self.cmdr = Commander()
            self.galaxy = build_galaxy(1)
            self.bubble = SpaceBubble(self.cmdr, self.current_system)
            _, self.market_quantities = generate_market(self.current_system, self.cmdr.market_fluct)
            self.show_message("GAME OVER - PRESS SPACE OR X")
            return

        if events["shield_hit"]:
            self.sound.play("shield_hit")
            self.input.rumble(0.55, 0.75, 110)

        if events["scooped"]:
            self.sound.play("scoop")
            self.input.rumble(0.25, 0.4, 90)
            self.show_message(events["scooped"])

        if events["destroyed_name"]:
            self.sound.play("explosion")
            self.input.rumble(0.65, 0.85, 220)
            bounty = events["bounty_earned"]
            if bounty > 0:
                self.show_message(f"BOUNTY: {bounty / 10.0:.1f} Cr")

        if events["message"]:
            self.sound.play("warning")
            self.show_message(events["message"])

    # ------------------------------------------------------------------
    # RENDERING
    # ------------------------------------------------------------------
    def _render(self) -> None:
        if self.screen_mode == "TITLE":
            ship_key = TITLE_PARADE_SHIPS[self.title_ship_idx]
            bp = SHIP_BLUEPRINTS[ship_key]
            self.renderer.render_title_screen(
                bp,
                (0.0, 0.0, max(self.title_ship_z, bp.size_radius * 2.1)),
                self.title_ship_orient,
                self.input.connected_name,
                banner_msg=self.banner_message,
            )
        elif self.screen_mode == "FLIGHT":
            self.renderer.render_space_view(
                self.bubble,
                self.view_dir,
                self.firing_laser_frames,
                self.hyperspace_rings if self.hyperspace_timer > 0.0 else None,
            )
        elif self.screen_mode == "STATUS":
            cond = "DOCKED" if self.docked else self.bubble.condition_status
            self.renderer.render_commander_status(self.cmdr, self.current_system, self.target_system, cond)
        elif self.screen_mode == "BUY":
            self.renderer.render_market_screen(self.current_system, self.cmdr, "BUY", self.menu_cursor, self.market_quantities)
        elif self.screen_mode == "SELL":
            self.renderer.render_market_screen(self.current_system, self.cmdr, "SELL", self.menu_cursor, self.market_quantities)
        elif self.screen_mode == "MARKET_PRICES":
            self.renderer.render_market_screen(self.current_system, self.cmdr, "PRICES", 0, self.market_quantities)
        elif self.screen_mode == "INVENTORY":
            self.renderer.render_inventory(self.cmdr)
        elif self.screen_mode == "EQUIP":
            self.renderer.render_equip_ship(
                self.current_system,
                self.cmdr,
                self.menu_cursor,
                self.pending_laser_key,
            )
        elif self.screen_mode == "SYSTEM_DATA":
            self.renderer.render_system_data(self.target_system)
        elif self.screen_mode == "SHORT_CHART":
            self.renderer.render_short_range_chart(
                self.galaxy,
                self.cmdr,
                self.chart_cursor_x,
                self.chart_cursor_y,
            )
        elif self.screen_mode == "LONG_CHART":
            self.renderer.render_long_range_chart(
                self.galaxy,
                self.cmdr,
                self.chart_cursor_x,
                self.chart_cursor_y,
                self.chart_search_text if self.chart_search_active else "",
            )
        elif self.screen_mode == "SAVE_LOAD":
            self.renderer.render_save_load_menu(self.save_files, self.menu_cursor, self.save_status_msg)
        elif self.screen_mode == "MISSION":
            bp = SHIP_BLUEPRINTS.get(self.mission_ship_code) if self.mission_ship_code else None
            self.renderer.render_mission_briefing(
                self.mission_title,
                self.mission_lines,
                bp,
                self.lab_orient,
            )
        elif self.screen_mode == "LAB":
            fps_str = "BBC 2MHz (15 FPS)" if self.authentic_bbc_fps else "Modern 60fps"
            self.renderer.render_lab_overlay(
                self.lab_cursor,
                self.lab_ship_keys[self.lab_ship_idx],
                self.lab_orient,
                fps_str,
                self.input.connected_name,
            )

        if self.banner_message and self.screen_mode != "TITLE":
            self.renderer.render_in_flight_banner(self.banner_message)

        # Always draw the authentic 4-colour BBC Mode 5 dashboard on the lower 56 scanlines!
        self.renderer.render_dashboard(self.bubble, self.cmdr)
        in_flight = (self.screen_mode == "FLIGHT")
        is_overlay = (self.screen_mode in ("TITLE", "LAB"))

        # Function key label strip
        if self.show_key_strip:
            self.key_strip.render(
                surface=self.strip_surf,
                rect=pygame.Rect(0, 0, 1024, FunctionKeyStrip.STRIP_HEIGHT),
                docked=self.docked,
                screen_mode=self.screen_mode,
                view_dir=self.view_dir,
                hires_mode=self.renderer.hires_mode,
                hover_idx=self.hover_strip_btn,
            )
            strip_to_present = self.strip_surf
        else:
            strip_to_present = None

        self.renderer.present(
            self.window,
            in_flight=in_flight,
            is_overlay=is_overlay,
            strip_surf=strip_to_present,
        )
