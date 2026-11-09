"""
Sony PS5 DualSense & Xbox Bluetooth Wireless Controller + BBC Model B Keyboard Input Manager.

Supports:
- Automatic discovery and hot-plugging of Xbox Wireless Controller (Series X|S, One, Elite)
  and Sony PS5 DualSense Wireless Controller (via Bluetooth or USB-C on macOS), plus any
  SDL2 GameController / Joystick.
- Unified canonical SDL2 GameController mapping across Xbox and PlayStation controllers:
  * A (Xbox) / Cross (PS5): Fire Laser / Confirm / Buy / Launch
  * B (Xbox) / Circle (PS5): E.C.M. / Unarm Missile / Sell 1 / Back
  * X (Xbox) / Square (PS5): Target Missile ('T') / Save Commander
  * Y (Xbox) / Triangle (PS5): Fire Locked Missile ('M') / Hyperspace Jump ('H')
  * LB & RB (Xbox) / L1 & R1 (PS5) or Right Stick Left/Right: Decrease / Increase Speed
  * LT & RT (Xbox) / L2 & R2 (PS5): Brake / Fire Laser
  * LS (Xbox) / L3 (PS5): Engage Docking Computer ('C')
  * RS (Xbox) / R3 (PS5): Torus Jump Drive ('J')
  * View (Xbox) / Create or Touchpad (PS5): Cycle through BBC Function Key screens
  * Menu (Xbox) / Options (PS5): Toggle BBC Experiment Lab (same as TAB)
- Haptic Rumble feedback on both Xbox and PS5 controllers.
- Full 1984 BBC Model B keyboard bindings.
"""

from __future__ import annotations
from dataclasses import dataclass
from typing import Optional
import pygame

try:
    from pygame._sdl2 import controller as sdl2_controller
    HAS_SDL2_CONTROLLER = True
except Exception:
    sdl2_controller = None
    HAS_SDL2_CONTROLLER = False


@dataclass
class ControlState:
    """Unified per-frame input state from Xbox / PS5 Controller + Keyboard."""
    roll: float = 0.0           # -1.0 (roll left) .. +1.0 (roll right)
    pitch: float = 0.0          # -1.0 (dive)      .. +1.0 (climb)
    speed_delta: float = 0.0    # -1.0 (slow down) .. +1.0 (speed up)
    fire_laser: bool = False
    controller_name: str = ""
    controller_connected: bool = False


class InputController:
    """Manages Xbox Bluetooth / PS5 DualSense gamepad and BBC Micro keyboard input."""

    DEADZONE = 0.14

    def __init__(self) -> None:
        pygame.joystick.init()
        if HAS_SDL2_CONTROLLER and sdl2_controller is not None:
            try:
                sdl2_controller.init()
            except Exception:
                pass
        self.joystick: Optional[pygame.joystick.JoystickType] = None
        self.sdl_ctrl: Optional[object] = None
        self.invert_pitch_stick: bool = False  # False = Pull back (down) to climb like flight stick
        self.rumble_enabled: bool = True
        self._scan_controllers()

    def _scan_controllers(self) -> None:
        count = pygame.joystick.get_count()
        if count > 0 and self.joystick is None:
            try:
                js = pygame.joystick.Joystick(0)
                js.init()
                self.joystick = js
            except Exception:
                self.joystick = None

            if HAS_SDL2_CONTROLLER and sdl2_controller is not None:
                try:
                    if sdl2_controller.is_controller(0):
                        self.sdl_ctrl = sdl2_controller.Controller(0)
                    else:
                        self.sdl_ctrl = None
                except Exception:
                    self.sdl_ctrl = None
        elif count == 0:
            self.joystick = None
            self.sdl_ctrl = None

    @property
    def has_sdl_controller(self) -> bool:
        return self.sdl_ctrl is not None

    @property
    def is_xbox(self) -> bool:
        return "xbox" in self.connected_name.lower()

    def handle_joy_hotplug(self, event: pygame.event.Event) -> Optional[str]:
        """Handle JOYDEVICEADDED / JOYDEVICEREMOVED / CONTROLLERDEVICE* events."""
        if event.type in (pygame.JOYDEVICEADDED, getattr(pygame, "CONTROLLERDEVICEADDED", -1)):
            self.joystick = None
            self.sdl_ctrl = None
            self._scan_controllers()
            if self.joystick is not None:
                return f"CONTROLLER READY: {self.connected_name.upper()}"
        elif event.type in (pygame.JOYDEVICEREMOVED, getattr(pygame, "CONTROLLERDEVICEREMOVED", -2)):
            self.joystick = None
            self.sdl_ctrl = None
            self._scan_controllers()
            return "CONTROLLER DISCONNECTED"
        return None

    def map_raw_joybutton(self, raw_button: int) -> Optional[int]:
        """
        Translate a raw JOYBUTTONDOWN index to our canonical 0..15 layout
        when SDL_GameController is not active.
        """
        if self.joystick is None:
            return raw_button
        # Raw Xbox Bluetooth HID layout when not mapped by SDL_GameController (<=12 buttons):
        # 0:A, 1:B, 2:X, 3:Y, 4:LB, 5:RB, 6:View(Back), 7:Menu(Start), 8:Guide, 9:LS, 10:RS, 11:Share
        if self.is_xbox and self.joystick.get_numbuttons() <= 12:
            xbox_raw_map = {
                0: 0,   # A
                1: 1,   # B
                2: 2,   # X
                3: 3,   # Y
                4: 9,   # LB -> L1 (9)
                5: 10,  # RB -> R1 (10)
                6: 4,   # View -> Share/Create (4)
                7: 6,   # Menu -> Options (6)
                9: 7,   # LS -> L3 (7)
                10: 8,  # RS -> R3 (8)
                11: 15, # Share -> Misc1 (15)
            }
            return xbox_raw_map.get(raw_button)
        return raw_button

    @property
    def connected_name(self) -> str:
        if self.sdl_ctrl is not None:
            try:
                name = getattr(self.sdl_ctrl, "name", None)
                if callable(name):
                    name = name()
                if name:
                    return str(name)
            except Exception:
                pass
        if self.joystick is not None:
            try:
                return self.joystick.get_name()
            except Exception:
                return ""
        return ""

    def rumble(self, low_freq: float = 0.4, high_freq: float = 0.6, duration_ms: int = 120) -> None:
        """Trigger Xbox / PS5 controller haptic rumble if connected."""
        if not self.rumble_enabled:
            return
        lo = max(0.0, min(1.0, low_freq))
        hi = max(0.0, min(1.0, high_freq))
        if self.joystick is not None:
            try:
                self.joystick.rumble(lo, hi, duration_ms)
                return
            except Exception:
                pass
        if self.sdl_ctrl is not None:
            try:
                self.sdl_ctrl.rumble(lo, hi, duration_ms)
            except Exception:
                pass

    def _apply_deadzone(self, val: float) -> float:
        if abs(val) < self.DEADZONE:
            return 0.0
        sign = 1.0 if val > 0 else -1.0
        norm = (abs(val) - self.DEADZONE) / (1.0 - self.DEADZONE)
        # Slight precision curve so fine docking adjustments are easy on Xbox & DualSense sticks
        return sign * (norm ** 1.35)

    def poll_flight_controls(self, keys: pygame.key.ScancodeWrapper) -> ControlState:
        """Poll continuous flight controls (roll, pitch, throttle, laser fire)."""
        state = ControlState(
            controller_name=self.connected_name,
            controller_connected=(self.joystick is not None or self.sdl_ctrl is not None),
        )

        # --- BBC Model B Keyboard Flight Controls ---
        if keys[pygame.K_COMMA] or keys[pygame.K_LEFT]:
            state.roll -= 1.0
        if keys[pygame.K_PERIOD] or keys[pygame.K_RIGHT]:
            state.roll += 1.0

        if keys[pygame.K_s] or keys[pygame.K_UP]:
            state.pitch -= 1.0
        if keys[pygame.K_x] or keys[pygame.K_DOWN]:
            state.pitch += 1.0

        if keys[pygame.K_SPACE]:
            state.speed_delta += 1.0
        if keys[pygame.K_SLASH]:
            state.speed_delta -= 1.0

        if keys[pygame.K_a]:
            state.fire_laser = True

        # --- Path 1: Canonical SDL2 GameController (Xbox Bluetooth & PS5 DualSense) ---
        if self.sdl_ctrl is not None:
            try:
                lx = self._apply_deadzone(self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_LEFTX) / 32767.0)
                ly = self._apply_deadzone(self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_LEFTY) / 32767.0)
                pitch_input = -ly if self.invert_pitch_stick else ly
                if abs(lx) > abs(state.roll):
                    state.roll = lx
                if abs(pitch_input) > abs(state.pitch):
                    state.pitch = pitch_input

                # Right Stick X (horizontal) for throttle (Right = Accelerate, Left = Decelerate)
                rx = self._apply_deadzone(self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_RIGHTX) / 32767.0)
                if abs(rx) > 0.2:
                    state.speed_delta = rx

                # Analog Triggers (LT/L2 and RT/R2: 0..32767 in SDL_GameController)
                l2 = self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_TRIGGERLEFT) / 32767.0
                r2 = self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_TRIGGERRIGHT) / 32767.0
                if r2 > 0.35:
                    state.fire_laser = True
                if l2 > 0.35:
                    state.speed_delta = -l2

                # Buttons: A/Cross (fire), LB/L1 (slow down), RB/R1 (speed up)
                if self.sdl_ctrl.get_button(pygame.CONTROLLER_BUTTON_A):
                    state.fire_laser = True
                if self.sdl_ctrl.get_button(pygame.CONTROLLER_BUTTON_LEFTSHOULDER):
                    state.speed_delta = -1.0
                if self.sdl_ctrl.get_button(pygame.CONTROLLER_BUTTON_RIGHTSHOULDER):
                    state.speed_delta = 1.0
            except Exception:
                pass

        # --- Path 2: Fallback Raw pygame.joystick.Joystick ---
        elif self.joystick is not None:
            try:
                num_axes = self.joystick.get_numaxes()
                if num_axes >= 2:
                    lx = self._apply_deadzone(self.joystick.get_axis(0))
                    ly = self._apply_deadzone(self.joystick.get_axis(1))
                    pitch_input = -ly if self.invert_pitch_stick else ly
                    if abs(lx) > abs(state.roll):
                        state.roll = lx
                    if abs(pitch_input) > abs(state.pitch):
                        state.pitch = pitch_input

                if num_axes >= 3:
                    rx = self._apply_deadzone(self.joystick.get_axis(2))
                    if abs(rx) > 0.2:
                        state.speed_delta = rx

                if num_axes >= 6:
                    l2 = (self.joystick.get_axis(4) + 1.0) * 0.5
                    r2 = (self.joystick.get_axis(5) + 1.0) * 0.5
                    if r2 > 0.35:
                        state.fire_laser = True
                    if l2 > 0.35:
                        state.speed_delta = -l2

                num_buttons = self.joystick.get_numbuttons()
                if num_buttons > 0 and self.joystick.get_button(0):  # A / Cross
                    state.fire_laser = True
                if self.is_xbox and num_buttons <= 12:
                    if num_buttons > 4 and self.joystick.get_button(4):  # LB
                        state.speed_delta = -1.0
                    if num_buttons > 5 and self.joystick.get_button(5):  # RB
                        state.speed_delta = 1.0
                else:
                    if num_buttons > 9 and self.joystick.get_button(9):  # L1 / LB
                        state.speed_delta = -1.0
                    if num_buttons > 10 and self.joystick.get_button(10):  # R1 / RB
                        state.speed_delta = 1.0
            except Exception:
                pass

        state.roll = max(-1.0, min(1.0, state.roll))
        state.pitch = max(-1.0, min(1.0, state.pitch))
        state.speed_delta = max(-1.0, min(1.0, state.speed_delta))
        return state

    def get_chart_cursor_delta(self, keys: pygame.key.ScancodeWrapper) -> tuple[float, float]:
        """Return (dx, dy) for moving the crosshairs on Short/Long Range Charts."""
        dx, dy = 0.0, 0.0
        if keys[pygame.K_LEFT] or keys[pygame.K_COMMA]:
            dx -= 1.0
        if keys[pygame.K_RIGHT] or keys[pygame.K_PERIOD]:
            dx += 1.0
        if keys[pygame.K_UP] or keys[pygame.K_s]:
            dy -= 1.0
        if keys[pygame.K_DOWN] or keys[pygame.K_x]:
            dy += 1.0

        if self.sdl_ctrl is not None:
            try:
                lx = self._apply_deadzone(self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_LEFTX) / 32767.0)
                ly = self._apply_deadzone(self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_LEFTY) / 32767.0)
                rx = self._apply_deadzone(self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_RIGHTX) / 32767.0)
                ry = self._apply_deadzone(self.sdl_ctrl.get_axis(pygame.CONTROLLER_AXIS_RIGHTY) / 32767.0)
                for ax_x, ax_y in ((lx, ly), (rx, ry)):
                    if abs(ax_x) > abs(dx):
                        dx = ax_x
                    if abs(ax_y) > abs(dy):
                        dy = ax_y
                if self.sdl_ctrl.get_button(pygame.CONTROLLER_BUTTON_DPAD_UP):
                    dy = -1.0
                if self.sdl_ctrl.get_button(pygame.CONTROLLER_BUTTON_DPAD_DOWN):
                    dy = 1.0
                if self.sdl_ctrl.get_button(pygame.CONTROLLER_BUTTON_DPAD_LEFT):
                    dx = -1.0
                if self.sdl_ctrl.get_button(pygame.CONTROLLER_BUTTON_DPAD_RIGHT):
                    dx = 1.0
            except Exception:
                pass
        elif self.joystick is not None:
            try:
                if self.joystick.get_numaxes() >= 2:
                    lx = self._apply_deadzone(self.joystick.get_axis(0))
                    ly = self._apply_deadzone(self.joystick.get_axis(1))
                    if abs(lx) > abs(dx):
                        dx = lx
                    if abs(ly) > abs(dy):
                        dy = ly
                if self.joystick.get_numaxes() >= 4:
                    rx = self._apply_deadzone(self.joystick.get_axis(2))
                    ry = self._apply_deadzone(self.joystick.get_axis(3))
                    if abs(rx) > abs(dx):
                        dx = rx
                    if abs(ry) > abs(dy):
                        dy = ry
                if self.joystick.get_numhats() > 0:
                    hx, hy = self.joystick.get_hat(0)
                    if hx != 0:
                        dx = float(hx)
                    if hy != 0:
                        dy = float(-hy)
                nb = self.joystick.get_numbuttons()
                if nb >= 15:
                    if self.joystick.get_button(11):
                        dy = -1.0
                    if self.joystick.get_button(12):
                        dy = 1.0
                    if self.joystick.get_button(13):
                        dx = -1.0
                    if self.joystick.get_button(14):
                        dx = 1.0
            except Exception:
                pass
        return dx, dy
