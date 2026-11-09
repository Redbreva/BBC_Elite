"""
Authentic 1984 BBC Model B Split-Screen Mode 4 / Mode 5 Renderer.

Renders to an internal 256x248 pixel framebuffer (matching the BBC Elite active
display: 256x192 upper viewport + 256x56 lower dashboard) and scales crisply
to the macOS window with optional CRT scanlines and phosphor monitor modes.
"""

from __future__ import annotations
import math
from typing import List, Optional, Tuple
import pygame

from .commander import (
    Commander,
    EQUIPMENT_CATALOG,
    LASER_DISPLAY_NAMES,
)
from .flight import ExplosionCloud, ShipInstance, SpaceBubble
from .font import BBCBitmapFont
from .galaxy import (
    COMMODITIES,
    PlanetarySystem,
    distance_between,
    generate_market,
)
from .math3d import (
    Orientation,
    Vec3,
    project_ship_edges,
    transform_for_view,
)
from .ships_data import SHIP_BLUEPRINTS, ShipBlueprint

# Authentic BBC Micro Palette Colours
COL_BLACK = (0, 0, 0)
COL_WHITE = (255, 255, 255)
COL_RED = (245, 28, 28)
COL_YELLOW = (252, 244, 32)
COL_GREEN = (32, 240, 40)
COL_CYAN = (40, 235, 235)
COL_ORANGE = (255, 145, 24)
COL_DIM_GRAY = (85, 85, 85)


class BBCRenderer:
    """Renders the 256x248 BBC Model B framebuffer and scales to window."""

    LOGICAL_W = 256
    LOGICAL_H = 248
    VIEW_W = 256
    VIEW_H = 192
    DASH_Y = 192
    DASH_H = 56

    HI_SCALE = 4
    HI_W = 1024
    HI_H = 992
    HI_VIEW_W = 1024
    HI_VIEW_H = 768
    HI_DASH_Y = 768
    HI_DASH_H = 224

    def __init__(self) -> None:
        self.fb = pygame.Surface((self.LOGICAL_W, self.LOGICAL_H))
        self.hi_fb = pygame.Surface((self.HI_W, self.HI_H))
        self.composite_fb = pygame.Surface((self.HI_W, self.HI_H + 64))
        self.font = BBCBitmapFont()
        self.scanlines_enabled: bool = True
        self.backface_culling: bool = True
        # Monitor phosphor mode: "CLASSIC" (RGB + Monochrome top), "GREEN", "AMBER"
        self.phosphor_mode: str = "CLASSIC"
        # Graphics mode: False = Authentic BBC 256x248, True = Hi-Res Vector Mode (Phase 1: Line Drawing)
        self.hires_mode: bool = False

    def clear_viewport(self) -> None:
        self.fb.fill(COL_BLACK)
        # Outer white border around the 256x192 space viewport
        pygame.draw.rect(self.fb, COL_WHITE, (0, 0, self.LOGICAL_W, self.VIEW_H), 1)
        if self.hires_mode:
            self.hi_fb.fill(COL_BLACK, (0, 0, self.HI_VIEW_W, self.HI_VIEW_H))
            pygame.draw.rect(self.hi_fb, COL_WHITE, (0, 0, self.HI_VIEW_W, self.HI_VIEW_H), 1)

    # ------------------------------------------------------------------
    # UPPER VIEWPORT: 3D SPACE FLIGHT (256x192 BBC or 1024x768 Hi-Res)
    # ------------------------------------------------------------------
    def render_space_view(
        self,
        bubble: SpaceBubble,
        view_dir: str,
        firing_laser_frames: int,
        hyperspace_rings: Optional[List[Tuple[float, float, float]]] = None,
    ) -> None:
        self.clear_viewport()

        scale = self.HI_SCALE if self.hires_mode else 1
        surf = self.hi_fb if self.hires_mode else self.fb
        view_w = self.LOGICAL_W * scale
        view_h = self.VIEW_H * scale
        cx = 128.0 * scale
        cy = 96.0 * scale
        fov = 128.0 * scale

        # Clip all 3D drawing strictly inside upper viewport
        clip_rect = pygame.Rect(1, 1, view_w - 2, view_h - 2)
        surf.set_clip(clip_rect)

        if bubble.energy_bomb_flash > 0.0:
            if int(bubble.energy_bomb_flash * 30) % 2 == 0:
                surf.fill(COL_WHITE, clip_rect)

        # 1. Stardust particles
        for star in bubble.stars:
            spos, _ = transform_for_view(star, Orientation(), view_dir)
            if spos[2] > 12.0:
                sx = cx + (spos[0] * fov) / spos[2]
                sy = cy - (spos[1] * fov) / spos[2]
                isx, isy = int(sx), int(sy)
                if 1 <= isx < view_w - 2 and 1 <= isy < view_h - 2:
                    surf.set_at((isx, isy), COL_WHITE)
                    if spos[2] < 110.0:
                        surf.set_at((isx + 1, isy), COL_WHITE)
                        if self.hires_mode:
                            surf.set_at((isx, isy + 1), COL_WHITE)
                            surf.set_at((isx + 1, isy + 1), COL_WHITE)

        # 2. Sun (Authentic scanline-filled disc) & Planet (Wireframe circle)
        if not bubble.witchspace:
            self._draw_celestial_body(bubble.sun_pos, bubble.sun_radius, view_dir, is_sun=True, surf=surf, scale=scale, cx=cx, cy=cy, fov=fov)
            self._draw_celestial_body(bubble.planet_pos, bubble.planet_radius, view_dir, is_sun=False, surf=surf, scale=scale, cx=cx, cy=cy, fov=fov)

        # 3. Sort 3D ships back-to-front by distance and draw wireframes
        sorted_ships = sorted(
            bubble.ships,
            key=lambda s: s.pos[0] ** 2 + s.pos[1] ** 2 + s.pos[2] ** 2,
            reverse=True,
        )
        for ship in sorted_ships:
            vpos, vorient = transform_for_view(ship.pos, ship.orient, view_dir)
            segments = project_ship_edges(
                ship.blueprint,
                vpos,
                vorient,
                fov_scale=fov,
                center_x=cx,
                center_y=cy,
                backface_culling=self.backface_culling,
            )
            if self.hires_mode:
                for x0, y0, x1, y1 in segments:
                    pygame.draw.aaline(surf, COL_WHITE, (x0, y0), (x1, y1))
            else:
                for x0, y0, x1, y1 in segments:
                    pygame.draw.line(surf, COL_WHITE, (int(x0), int(y0)), (int(x1), int(y1)), 1)

            # Enemy laser fire flash toward player
            if ship.firing_laser_timer > 0.0 and vpos[2] > 20.0:
                gun_local = ship.blueprint.vertices[ship.blueprint.gun_vertex]
                gun_world = vorient.local_to_world(gun_local)
                gx = vpos[0] + gun_world[0]
                gy = vpos[1] + gun_world[1]
                gz = max(20.0, vpos[2] + gun_world[2])
                sx = cx + (gx * fov) / gz
                sy = cy - (gy * fov) / gz
                tx = int(20 * scale if sx < cx else (256 - 20) * scale)
                ty = int((192 - 7) * scale if sy > cy else 10 * scale)
                if self.hires_mode:
                    pygame.draw.aaline(surf, COL_WHITE, (sx, sy), (tx, ty))
                else:
                    pygame.draw.line(surf, COL_WHITE, (int(sx), int(sy)), (tx, ty), 1)

        # 4. Explosion particle clouds (BBC EXPLODE routine)
        for exp in bubble.explosions:
            epos, _ = transform_for_view(exp.pos, Orientation(), view_dir)
            if epos[2] <= 20.0:
                continue
            for offset, vel in exp.particles:
                px = epos[0] + offset[0] + vel[0] * exp.age
                py = epos[1] + offset[1] + vel[1] * exp.age
                pz = epos[2] + offset[2] + vel[2] * exp.age
                if pz > 20.0:
                    sx = cx + (px * fov) / pz
                    sy = cy - (py * fov) / pz
                    isx, isy = int(sx), int(sy)
                    if 1 <= isx < view_w - 2 and 1 <= isy < view_h - 2:
                        surf.set_at((isx, isy), COL_WHITE)
                        if self.hires_mode:
                            surf.set_at((isx + 1, isy), COL_WHITE)
                            surf.set_at((isx, isy + 1), COL_WHITE)
                            surf.set_at((isx + 1, isy + 1), COL_WHITE)

        # 5. Hyperspace tunnel rings (if jumping)
        if hyperspace_rings:
            for rx, ry, rr in hyperspace_rings:
                if rr > 2:
                    if self.hires_mode:
                        pygame.draw.circle(surf, COL_WHITE, (int(rx * scale), int(ry * scale)), int(rr * scale), 1)
                    else:
                        pygame.draw.circle(surf, COL_WHITE, (int(rx), int(ry)), int(rr), 1)

        # 6. View Crosshairs (Front, Rear, Left, Right)
        self._draw_crosshairs(view_dir, surf=surf, scale=scale, cx=cx, cy=cy)

        # 7. Player Laser Beams (Twin beams from lower corners to center crosshairs)
        if firing_laser_frames > 0:
            self._draw_player_laser_beams(bubble.cmdr.lasers.get(view_dir, "PULSE_LASER"), surf=surf, scale=scale, cx=cx, cy=cy)

        # View label at top center (when not FRONT or briefly shown)
        view_titles = {
            "FRONT": "FRONT VIEW",
            "REAR": "REAR VIEW",
            "LEFT": "LEFT VIEW",
            "RIGHT": "RIGHT VIEW",
        }
        if view_dir != "FRONT":
            self.font.draw_text(surf, view_titles[view_dir], 128, 6, COL_WHITE, center_x=True)

        surf.set_clip(None)

    def _draw_celestial_body(
        self,
        pos: Vec3,
        radius: float,
        view_dir: str,
        is_sun: bool,
        surf: Optional[pygame.Surface] = None,
        scale: int = 1,
        cx: float = 128.0,
        cy: float = 96.0,
        fov: float = 128.0,
    ) -> None:
        target = surf if surf is not None else self.fb
        vpos, _ = transform_for_view(pos, Orientation(), view_dir)
        if vpos[2] <= 120.0:
            return
        sx = cx + (vpos[0] * fov) / vpos[2]
        sy = cy - (vpos[1] * fov) / vpos[2]
        sr = (radius * fov) / vpos[2]
        isx, isy, isr = int(sx), int(sy), int(sr)
        view_w = self.LOGICAL_W * scale
        view_h = self.VIEW_H * scale
        if isr < 2 or isr > 600 * scale:
            return
        if isx + isr < 0 or isx - isr > view_w or isy + isr < 0 or isy - isr > view_h:
            return

        if is_sun:
            for dy in range(-isr, isr + 1):
                py = isy + dy
                if py < 1 or py >= view_h - 1:
                    continue
                half_w = int(math.sqrt(max(0, isr * isr - dy * dy)))
                fringe = ((py // scale) * 37) & 3
                pygame.draw.line(
                    target,
                    COL_WHITE,
                    (max(1, isx - half_w - fringe * scale), py),
                    (min(view_w - 2, isx + half_w + fringe * scale), py),
                    1,
                )
        else:
            pygame.draw.circle(target, COL_WHITE, (isx, isy), isr, 1)
            if isr >= 12 * scale:
                rect = pygame.Rect(isx - isr, isy - isr // 3, isr * 2, (isr * 2) // 3)
                pygame.draw.arc(target, COL_WHITE, rect, math.pi, 2.0 * math.pi, 1)

    def _draw_crosshairs(
        self,
        view_dir: str,
        surf: Optional[pygame.Surface] = None,
        scale: int = 1,
        cx: float = 128.0,
        cy: float = 96.0,
    ) -> None:
        target = surf if surf is not None else self.fb
        icx, icy = int(cx), int(cy)
        s = scale
        if view_dir == "FRONT":
            pygame.draw.line(target, COL_WHITE, (icx - 12 * s, icy), (icx - 4 * s, icy), 1)
            pygame.draw.line(target, COL_WHITE, (icx + 4 * s, icy), (icx + 12 * s, icy), 1)
            pygame.draw.line(target, COL_WHITE, (icx, icy - 12 * s), (icx, icy - 4 * s), 1)
            pygame.draw.line(target, COL_WHITE, (icx, icy + 4 * s), (icx, icy + 12 * s), 1)
        elif view_dir == "REAR":
            pygame.draw.line(target, COL_WHITE, (icx - 10 * s, icy - 6 * s), (icx - 4 * s, icy), 1)
            pygame.draw.line(target, COL_WHITE, (icx - 10 * s, icy + 6 * s), (icx - 4 * s, icy), 1)
            pygame.draw.line(target, COL_WHITE, (icx + 10 * s, icy - 6 * s), (icx + 4 * s, icy), 1)
            pygame.draw.line(target, COL_WHITE, (icx + 10 * s, icy + 6 * s), (icx + 4 * s, icy), 1)
        else:
            pygame.draw.rect(target, COL_WHITE, (icx - 7 * s, icy - 7 * s, 15 * s, 15 * s), 1)
            pygame.draw.line(target, COL_WHITE, (icx - 13 * s, icy), (icx - 7 * s, icy), 1)
            pygame.draw.line(target, COL_WHITE, (icx + 7 * s, icy), (icx + 13 * s, icy), 1)

    def _draw_player_laser_beams(
        self,
        laser_type: str,
        surf: Optional[pygame.Surface] = None,
        scale: int = 1,
        cx: float = 128.0,
        cy: float = 96.0,
    ) -> None:
        target = surf if surf is not None else self.fb
        icx, icy = int(cx), int(cy)
        s = scale
        y_bot = (self.VIEW_H - 3) * s
        if self.hires_mode:
            pygame.draw.aaline(target, COL_WHITE, (6 * s, y_bot), (icx - 2 * s, icy + 1 * s))
            pygame.draw.aaline(target, COL_WHITE, (self.HI_VIEW_W - 6 * s, y_bot), (icx + 2 * s, icy + 1 * s))
            if laser_type in ("BEAM_LASER", "MILITARY_LASER", "MINING_LASER"):
                pygame.draw.aaline(target, COL_WHITE, (18 * s, y_bot), (icx - 1 * s, icy + 2 * s))
                pygame.draw.aaline(target, COL_WHITE, (self.HI_VIEW_W - 18 * s, y_bot), (icx + 1 * s, icy + 2 * s))
        else:
            pygame.draw.line(target, COL_WHITE, (6, 189), (icx - 2, icy + 1), 1)
            pygame.draw.line(target, COL_WHITE, (250, 189), (icx + 2, icy + 1), 1)
            if laser_type in ("BEAM_LASER", "MILITARY_LASER", "MINING_LASER"):
                pygame.draw.line(target, COL_WHITE, (18, 189), (icx - 1, icy + 2), 1)
                pygame.draw.line(target, COL_WHITE, (238, 189), (icx + 1, icy + 2), 1)

    # ------------------------------------------------------------------
    # LOWER DASHBOARD: AUTHENTIC 4-COLOUR BBC MODE 5 HUD (256 x 56)
    # ------------------------------------------------------------------
    def render_dashboard(self, bubble: SpaceBubble, cmdr: Commander) -> None:
        if self.hires_mode:
            self._render_dashboard_hires(bubble, cmdr)
        else:
            self._render_dashboard_bbc(bubble, cmdr)

    def _render_dashboard_bbc(self, bubble: SpaceBubble, cmdr: Commander) -> None:
        y0 = self.DASH_Y
        pygame.draw.rect(self.fb, COL_BLACK, (0, y0, self.LOGICAL_W, self.DASH_H))
        pygame.draw.rect(self.fb, COL_WHITE, (0, y0, self.LOGICAL_W, self.DASH_H), 1)

        # Vertical dividers separating Left Gauges (0..63), Scanner (64..191), Right Gauges (192..255)
        pygame.draw.line(self.fb, COL_WHITE, (64, y0), (64, y0 + self.DASH_H - 1), 1)
        pygame.draw.line(self.fb, COL_WHITE, (191, y0), (191, y0 + self.DASH_H - 1), 1)

        # --- LEFT GAUGES: FS, AS, FU, CT, LT, AL + 4 Missiles ---
        self._draw_bar_gauge("FS", y0 + 4, bubble.front_shield / 255.0, left_side=True, warn_low=True)
        self._draw_bar_gauge("AS", y0 + 11, bubble.aft_shield / 255.0, left_side=True, warn_low=True)
        self._draw_bar_gauge("FU", y0 + 18, cmdr.fuel_tenths / 70.0, left_side=True, fixed_col=COL_YELLOW)
        self._draw_bar_gauge("CT", y0 + 25, bubble.cabin_temp / 255.0, left_side=True, warn_high=True)
        self._draw_bar_gauge("LT", y0 + 32, bubble.laser_temp / 255.0, left_side=True, warn_high=True)
        self._draw_bar_gauge("AL", y0 + 39, bubble.altitude / 255.0, left_side=True, warn_low=True)

        # Missile indicators ('M' + 4 blocks at y0 + 47)
        self.font.draw_text(self.fb, "M", 4, y0 + 46, COL_YELLOW)
        for m_idx in range(4):
            mx = 18 + m_idx * 11
            my = y0 + 47
            if m_idx < cmdr.missiles:
                if m_idx == cmdr.missiles - 1 and bubble.missile_state == "LOCKED":
                    m_col = COL_RED
                elif m_idx == cmdr.missiles - 1 and bubble.missile_state == "SEEKING":
                    m_col = COL_YELLOW
                else:
                    m_col = COL_GREEN
                pygame.draw.rect(self.fb, m_col, (mx, my, 8, 6))
            else:
                pygame.draw.rect(self.fb, COL_RED, (mx, my, 8, 6), 1)

        # --- CENTER: 3D SCANNER, COMPASS & SAFE ZONE / ECM INDICATORS ---
        # Safe zone 'S' / ECM 'E' / Docking Computer 'C' on bottom-left/top-left of scanner panel
        if bubble.ecm_timer > 0.0:
            self.font.draw_text(self.fb, "E", 68, y0 + 4, COL_YELLOW)
        if bubble.in_safe_zone:
            self.font.draw_text(self.fb, "S", 68, y0 + 44, COL_GREEN)
        elif bubble.docking_computer_on:
            self.font.draw_text(self.fb, "C", 68, y0 + 44, COL_YELLOW)

        # 3D Compass (top-right of center panel, center at (179, y0 + 11), radius 8)
        comp_cx, comp_cy, comp_r = 179, y0 + 11, 8
        pygame.draw.circle(self.fb, COL_WHITE, (comp_cx, comp_cy), comp_r, 1)
        st = bubble.get_station()
        compass_target = st.pos if st is not None else bubble.planet_pos
        t_norm = self._normalize_safe(compass_target)
        dot_x = int(comp_cx + t_norm[0] * (comp_r - 2))
        dot_y = int(comp_cy - t_norm[1] * (comp_r - 2))
        if t_norm[2] >= 0:
            # Target is in front of us: solid bright marker
            pygame.draw.rect(self.fb, COL_YELLOW, (dot_x - 1, dot_y - 1, 3, 3))
        else:
            # Target is behind us: green hollow/cross marker
            pygame.draw.rect(self.fb, COL_GREEN, (dot_x - 2, dot_y - 2, 4, 4), 1)

        # 3D Elliptical Radar Scanner (center at (128, y0 + 31), rx=54, ry=19)
        sc_cx, sc_cy, sc_rx, sc_ry = 128, y0 + 31, 54, 19
        scanner_rect = pygame.Rect(sc_cx - sc_rx, sc_cy - sc_ry, sc_rx * 2, sc_ry * 2)
        pygame.draw.ellipse(self.fb, COL_RED, scanner_rect, 1)
        # Forward field-of-view V-lines inside scanner
        fov_x = int(sc_rx * 0.6)
        fov_y = int(sc_ry * 0.8)
        pygame.draw.line(self.fb, COL_RED, (sc_cx, sc_cy), (sc_cx - fov_x, sc_cy - fov_y), 1)
        pygame.draw.line(self.fb, COL_RED, (sc_cx, sc_cy), (sc_cx + fov_x, sc_cy - fov_y), 1)
        pygame.draw.line(self.fb, COL_RED, (sc_cx - sc_rx, sc_cy), (sc_cx + sc_rx - 1, sc_cy), 1)

        # Plot each ship in the bubble on the 3D scanner with vertical height stalks!
        max_scan_range = 2800.0
        for ship in bubble.ships:
            sx_norm = max(-1.0, min(1.0, ship.pos[0] / max_scan_range))
            sz_norm = max(-1.0, min(1.0, ship.pos[2] / max_scan_range))
            sy_norm = max(-1.0, min(1.0, ship.pos[1] / (max_scan_range * 0.6)))

            # Constrain (sx_norm, sz_norm) inside unit circle
            mag_xz = math.hypot(sx_norm, sz_norm)
            if mag_xz > 0.95:
                sx_norm = (sx_norm / mag_xz) * 0.95
                sz_norm = (sz_norm / mag_xz) * 0.95

            base_x = int(sc_cx + sx_norm * (sc_rx - 4))
            base_y = int(sc_cy - sz_norm * (sc_ry - 3))
            stalk_h = int(sy_norm * 14)
            head_y = max(y0 + 3, min(y0 + self.DASH_H - 4, base_y - stalk_h))

            if ship.role == "station":
                col = COL_GREEN
            elif ship.role == "missile":
                col = COL_RED
            elif ship.hostile:
                col = COL_YELLOW
            else:
                col = COL_WHITE

            pygame.draw.line(self.fb, col, (base_x, base_y), (base_x, head_y), 1)
            pygame.draw.rect(self.fb, col, (base_x - 1, head_y - 1, 3, 2))

        # --- RIGHT GAUGES: SP (Speed), RL (Roll), DC (Dive/Climb), Energy Banks 1..4 ---
        self._draw_bar_gauge("SP", y0 + 4, bubble.speed / bubble.MAX_SPEED, left_side=False, warn_high=False)
        self._draw_center_tick_gauge("RL", y0 + 11, bubble.roll_rate)
        self._draw_center_tick_gauge("DC", y0 + 18, bubble.pitch_rate)

        # 4 Stacked Energy Banks (at y0 + 26, 33, 40, 47)
        # Total energy is 0..255 across 4 banks of 64 each (Bank 4 is top, Bank 1 is bottom)
        for bank_idx in range(4):
            # bank_idx 0 = top bar (192..255), bank_idx 3 = bottom bar (0..63)
            bank_num = bank_idx + 1
            by = y0 + 26 + bank_idx * 7
            threshold_low = (3 - bank_idx) * 64.0
            fill = max(0.0, min(1.0, (bubble.energy - threshold_low) / 64.0))
            self.font.draw_text(self.fb, str(bank_num), 194, by - 1, COL_RED)
            pygame.draw.rect(self.fb, COL_RED, (204, by, 48, 5), 1)
            bar_w = int(fill * 46)
            if bar_w > 0:
                col = COL_YELLOW if (bank_idx < 3 or fill > 0.35) else COL_RED
                pygame.draw.rect(self.fb, col, (205, by + 1, bar_w, 3))

    def _render_dashboard_hires(self, bubble: SpaceBubble, cmdr: Commander) -> None:
        y0 = self.HI_DASH_Y
        w = self.HI_W
        h = self.HI_DASH_H
        COL_DARK_RED = (180, 30, 30)

        # Black background & crisp white border
        pygame.draw.rect(self.hi_fb, COL_BLACK, (0, y0, w, h))
        pygame.draw.rect(self.hi_fb, COL_WHITE, (0, y0, w, h), 2)

        # Dividers separating Left Gauges (0..255), Scanner (256..767), Right Gauges (768..1023)
        pygame.draw.line(self.hi_fb, COL_WHITE, (256, y0), (256, y0 + h - 1), 2)
        pygame.draw.line(self.hi_fb, COL_WHITE, (768, y0), (768, y0 + h - 1), 2)

        # --- LEFT GAUGES: FS, AS, FU, CT, LT, AL ---
        left_specs = [
            ("FS", y0 + 14, bubble.front_shield / 255.0, True, False, None),
            ("AS", y0 + 42, bubble.aft_shield / 255.0, True, False, None),
            ("FU", y0 + 70, cmdr.fuel_tenths / 70.0, False, False, COL_YELLOW),
            ("CT", y0 + 98, bubble.cabin_temp / 255.0, False, True, None),
            ("LT", y0 + 126, bubble.laser_temp / 255.0, False, True, None),
            ("AL", y0 + 154, bubble.altitude / 255.0, True, False, None),
        ]
        for label, gy, val, warn_low, warn_high, fixed_col in left_specs:
            self.font.draw_text(self.hi_fb, label, 16, gy - 2, COL_RED, hires=True, scale=1)
            ratio = max(0.0, min(1.0, val))
            pygame.draw.rect(self.hi_fb, COL_DARK_RED, (64, gy, 176, 18), 1)
            fill_w = int(ratio * 172)
            if fill_w > 0:
                if fixed_col is not None:
                    col = fixed_col
                elif warn_low and ratio < 0.28:
                    col = COL_RED
                elif warn_high and ratio > 0.75:
                    col = COL_RED
                else:
                    col = COL_YELLOW
                pygame.draw.rect(self.hi_fb, col, (66, gy + 2, fill_w, 14))

        # --- 4 MISSILE BAYS at y0 + 184 ---
        self.font.draw_text(self.hi_fb, "M", 18, y0 + 182, COL_YELLOW, hires=True, scale=1)
        for m_idx in range(4):
            mx = 64 + m_idx * 44
            my = y0 + 184
            pygame.draw.rect(self.hi_fb, COL_DARK_RED, (mx, my, 36, 22), 1)
            if m_idx < cmdr.missiles:
                if m_idx == cmdr.missiles - 1 and bubble.missile_state == "LOCKED":
                    m_col = COL_RED
                elif m_idx == cmdr.missiles - 1 and bubble.missile_state == "SEEKING":
                    m_col = COL_YELLOW
                else:
                    m_col = COL_GREEN
                pygame.draw.rect(self.hi_fb, m_col, (mx + 2, my + 2, 32, 18))

        # --- CENTER: 3D SCANNER & COMPASS ---
        # Safe zone 'S' / ECM 'E' / Docking Computer 'C'
        if bubble.ecm_timer > 0.0:
            self.font.draw_text(self.hi_fb, "E", 272, y0 + 14, COL_YELLOW, hires=True, scale=1)
        if bubble.in_safe_zone:
            self.font.draw_text(self.hi_fb, "S", 272, y0 + 180, COL_GREEN, hires=True, scale=1)
        elif bubble.docking_computer_on:
            self.font.draw_text(self.hi_fb, "C", 272, y0 + 180, COL_YELLOW, hires=True, scale=1)

        # 3D Compass (top-right of center panel, center at (716, y0 + 44), radius 28)
        comp_cx, comp_cy, comp_r = 716, y0 + 44, 28
        c_pts = []
        for deg in range(48):
            rad = math.radians(deg * 360.0 / 48.0)
            c_pts.append((comp_cx + comp_r * math.cos(rad), comp_cy + comp_r * math.sin(rad)))
        for i in range(len(c_pts)):
            pygame.draw.aaline(self.hi_fb, COL_WHITE, c_pts[i], c_pts[(i + 1) % len(c_pts)])
        pygame.draw.line(self.hi_fb, (100, 100, 100), (comp_cx - 4, comp_cy), (comp_cx + 4, comp_cy), 1)
        pygame.draw.line(self.hi_fb, (100, 100, 100), (comp_cx, comp_cy - 4), (comp_cx, comp_cy + 4), 1)

        st = bubble.get_station()
        compass_target = st.pos if st is not None else bubble.planet_pos
        t_norm = self._normalize_safe(compass_target)
        dot_x = int(comp_cx + t_norm[0] * (comp_r - 6))
        dot_y = int(comp_cy - t_norm[1] * (comp_r - 6))
        if t_norm[2] >= 0:
            pygame.draw.circle(self.hi_fb, COL_YELLOW, (dot_x, dot_y), 4)
        else:
            pygame.draw.circle(self.hi_fb, COL_GREEN, (dot_x, dot_y), 5, 2)

        # 3D Elliptical Radar Scanner (center at 512, y0 + 124, rx=216, ry=76)
        sc_cx, sc_cy = 512, y0 + 124
        sc_rx, sc_ry = 216, 76
        ellipse_pts = []
        for deg in range(96):
            rad = math.radians(deg * 360.0 / 96.0)
            ellipse_pts.append((sc_cx + sc_rx * math.cos(rad), sc_cy + sc_ry * math.sin(rad)))
        for i in range(len(ellipse_pts)):
            pygame.draw.aaline(self.hi_fb, COL_RED, ellipse_pts[i], ellipse_pts[(i + 1) % len(ellipse_pts)])

        # Forward FOV lines & Center horizontal plane
        fov_sin, fov_cos = 0.6, 0.8
        pygame.draw.aaline(self.hi_fb, COL_RED, (sc_cx, sc_cy), (sc_cx - sc_rx * fov_sin, sc_cy - sc_ry * fov_cos))
        pygame.draw.aaline(self.hi_fb, COL_RED, (sc_cx, sc_cy), (sc_cx + sc_rx * fov_sin, sc_cy - sc_ry * fov_cos))
        pygame.draw.aaline(self.hi_fb, COL_RED, (sc_cx - sc_rx, sc_cy), (sc_cx + sc_rx, sc_cy))

        # Plot 3D ship contacts on scanner with anti-aliased altitude stalks
        max_scan_range = 2800.0
        for ship in bubble.ships:
            sx_norm = max(-1.0, min(1.0, ship.pos[0] / max_scan_range))
            sz_norm = max(-1.0, min(1.0, ship.pos[2] / max_scan_range))
            sy_norm = max(-1.0, min(1.0, ship.pos[1] / (max_scan_range * 0.6)))

            mag_xz = math.hypot(sx_norm, sz_norm)
            if mag_xz > 0.95:
                sx_norm = (sx_norm / mag_xz) * 0.95
                sz_norm = (sz_norm / mag_xz) * 0.95

            base_x = int(sc_cx + sx_norm * (sc_rx - 16))
            base_y = int(sc_cy - sz_norm * (sc_ry - 12))
            stalk_h = int(sy_norm * 54)
            head_y = max(y0 + 12, min(y0 + h - 12, base_y - stalk_h))

            if ship.role == "station":
                col = COL_GREEN
            elif ship.role == "missile":
                col = COL_RED
            elif ship.hostile:
                col = COL_YELLOW
            else:
                col = COL_WHITE

            # Draw anti-aliased stalk & base point
            pygame.draw.aaline(self.hi_fb, col, (base_x, base_y), (base_x, head_y))
            pygame.draw.rect(self.hi_fb, col, (base_x - 1, base_y - 1, 3, 3))

            # Draw head target blip
            if ship.role == "station":
                diamond = [(base_x, head_y - 6), (base_x + 6, head_y), (base_x, head_y + 6), (base_x - 6, head_y)]
                pygame.draw.polygon(self.hi_fb, col, diamond)
            else:
                pygame.draw.rect(self.hi_fb, col, (base_x - 3, head_y - 2, 7, 5))

        # --- RIGHT GAUGES: SP, RL, DC, Energy Banks 1..4 ---
        # SP (Speed)
        self.font.draw_text(self.hi_fb, "SP", 780, y0 + 14, COL_RED, hires=True, scale=1)
        pygame.draw.rect(self.hi_fb, COL_DARK_RED, (830, y0 + 16, 170, 18), 1)
        sp_ratio = max(0.0, min(1.0, bubble.speed / bubble.MAX_SPEED))
        sp_w = int(sp_ratio * 166)
        if sp_w > 0:
            pygame.draw.rect(self.hi_fb, COL_YELLOW, (832, y0 + 18, sp_w, 14))

        # RL (Roll indicator)
        self.font.draw_text(self.hi_fb, "RL", 780, y0 + 42, COL_RED, hires=True, scale=1)
        pygame.draw.line(self.hi_fb, COL_DARK_RED, (830, y0 + 53), (1000, y0 + 53), 2)
        pygame.draw.line(self.hi_fb, COL_DARK_RED, (915, y0 + 46), (915, y0 + 60), 2)
        rl_val = max(-1.0, min(1.0, bubble.roll_rate))
        rl_x = int(915 + rl_val * 78)
        pygame.draw.line(self.hi_fb, COL_YELLOW, (rl_x, y0 + 45), (rl_x, y0 + 61), 3)

        # DC (Dive/Climb pitch indicator)
        self.font.draw_text(self.hi_fb, "DC", 780, y0 + 70, COL_RED, hires=True, scale=1)
        pygame.draw.line(self.hi_fb, COL_DARK_RED, (830, y0 + 81), (1000, y0 + 81), 2)
        pygame.draw.line(self.hi_fb, COL_DARK_RED, (915, y0 + 74), (915, y0 + 88), 2)
        dc_val = max(-1.0, min(1.0, bubble.pitch_rate))
        dc_x = int(915 + dc_val * 78)
        pygame.draw.line(self.hi_fb, COL_YELLOW, (dc_x, y0 + 73), (dc_x, y0 + 89), 3)

        # 4 Energy Banks
        for bank_idx in range(4):
            bank_num = bank_idx + 1
            by = y0 + 104 + bank_idx * 28
            threshold_low = (3 - bank_idx) * 64.0
            fill = max(0.0, min(1.0, (bubble.energy - threshold_low) / 64.0))
            self.font.draw_text(self.hi_fb, str(bank_num), 784, by + 1, COL_RED, hires=True, scale=1)
            pygame.draw.rect(self.hi_fb, COL_DARK_RED, (830, by, 170, 20), 1)
            bar_w = int(fill * 166)
            if bar_w > 0:
                col = COL_YELLOW if (bank_idx < 3 or fill > 0.35) else COL_RED
                pygame.draw.rect(self.hi_fb, col, (832, by + 2, bar_w, 16))

    def _draw_bar_gauge(
        self,
        label: str,
        y: int,
        ratio: float,
        *,
        left_side: bool,
        warn_low: bool = False,
        warn_high: bool = False,
        fixed_col: Optional[Tuple[int, int, int]] = None,
    ) -> None:
        ratio = max(0.0, min(1.0, ratio))
        lx = 3 if left_side else 194
        bx = 21 if left_side else 212
        bw = 40

        self.font.draw_text(self.fb, label, lx, y - 1, COL_RED)
        pygame.draw.rect(self.fb, COL_BLACK, (bx, y, bw, 5))
        fill_w = int(ratio * bw)
        if fill_w > 0:
            if fixed_col is not None:
                col = fixed_col
            elif warn_low and ratio < 0.28:
                col = COL_RED
            elif warn_high and ratio > 0.75:
                col = COL_RED
            else:
                col = COL_YELLOW
            pygame.draw.rect(self.fb, col, (bx, y, fill_w, 5))

    def _draw_center_tick_gauge(self, label: str, y: int, val: float) -> None:
        val = max(-1.0, min(1.0, val))
        self.font.draw_text(self.fb, label, 194, y - 1, COL_RED)
        bx, bw = 212, 40
        center_x = bx + bw // 2
        pygame.draw.line(self.fb, COL_RED, (bx, y + 2), (bx + bw, y + 2), 1)
        pygame.draw.line(self.fb, COL_RED, (center_x, y), (center_x, y + 4), 1)
        tick_x = int(center_x + val * (bw // 2 - 2))
        pygame.draw.line(self.fb, COL_YELLOW, (tick_x, y), (tick_x, y + 4), 2)

    @staticmethod
    def _normalize_safe(v: Vec3) -> Vec3:
        mag = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
        if mag < 1e-6:
            return (0.0, 0.0, 1.0)
        return (v[0] / mag, v[1] / mag, v[2] / mag)

    @property
    def active_surface(self) -> pygame.Surface:
        return self.hi_fb if self.hires_mode else self.fb

    @property
    def active_scale(self) -> int:
        return self.HI_SCALE if self.hires_mode else 1

    def _draw_line(
        self,
        surf: pygame.Surface,
        color: Tuple[int, int, int],
        p1: Tuple[float, float],
        p2: Tuple[float, float],
        width: int = 1,
    ) -> None:
        if self.hires_mode and (surf == self.hi_fb or surf.get_width() >= self.HI_W):
            s = self.HI_SCALE
            pygame.draw.line(surf, color, (int(p1[0] * s), int(p1[1] * s)), (int(p2[0] * s), int(p2[1] * s)), max(1, width * (s // 2)))
        else:
            pygame.draw.line(surf, color, (int(p1[0]), int(p1[1])), (int(p2[0]), int(p2[1])), width)

    def _draw_rect(
        self,
        surf: pygame.Surface,
        color: Tuple[int, int, int],
        rect: Tuple[int, int, int, int],
        width: int = 0,
    ) -> None:
        rx, ry, rw, rh = rect
        if self.hires_mode and (surf == self.hi_fb or surf.get_width() >= self.HI_W):
            s = self.HI_SCALE
            w_px = width * (s // 2) if width > 0 else 0
            pygame.draw.rect(surf, color, (rx * s, ry * s, rw * s, rh * s), w_px)
        else:
            pygame.draw.rect(surf, color, (rx, ry, rw, rh), width)

    def _draw_circle(
        self,
        surf: pygame.Surface,
        color: Tuple[int, int, int],
        center: Tuple[float, float],
        radius: float,
        width: int = 0,
    ) -> None:
        cx, cy = center
        if self.hires_mode and (surf == self.hi_fb or surf.get_width() >= self.HI_W):
            s = self.HI_SCALE
            w_px = width * (s // 2) if width > 0 else 0
            pygame.draw.circle(surf, color, (int(cx * s), int(cy * s)), int(radius * s), max(1, w_px) if width > 0 else 0)
        else:
            pygame.draw.circle(surf, color, (int(cx), int(cy)), int(radius), width)

    # ------------------------------------------------------------------
    # MENU SCREENS (Rendered inside the Upper Viewport)
    # ------------------------------------------------------------------
    def _draw_menu_header(self, title: str) -> None:
        self.clear_viewport()
        surf = self.active_surface
        self.font.draw_text(surf, title, 128, 4, COL_YELLOW, center_x=True)
        self._draw_line(surf, COL_WHITE, (1, 14), (254, 14), 1)

    def render_title_screen(
        self,
        blueprint: ShipBlueprint,
        ship_pos: Vec3,
        ship_orient: Orientation,
        controller_name: str,
        banner_msg: Optional[str] = None,
    ) -> None:
        self.clear_viewport()
        surf = self.active_surface

        self.font.draw_text(surf, "--- E L I T E ---", 128, 5, COL_YELLOW, center_x=True)
        self._draw_line(surf, COL_WHITE, (1, 15), (254, 15), 1)

        # Clip 3D rotating ship inside title box
        if self.hires_mode:
            clip_hi = pygame.Rect(4, 64, self.HI_VIEW_W - 8, 480)
            self.hi_fb.fill(COL_BLACK, clip_hi)
            self.hi_fb.set_clip(clip_hi)
            segments_hi = project_ship_edges(
                blueprint,
                ship_pos,
                ship_orient,
                fov_scale=512.0,
                center_x=512.0,
                center_y=360.0,
                backface_culling=self.backface_culling,
            )
            for x0, y0, x1, y1 in segments_hi:
                pygame.draw.aaline(self.hi_fb, COL_WHITE, (x0, y0), (x1, y1))
            self.hi_fb.set_clip(None)
        else:
            clip_rect = pygame.Rect(1, 16, self.LOGICAL_W - 2, self.VIEW_H - 18)
            self.fb.set_clip(clip_rect)
            segments = project_ship_edges(
                blueprint,
                ship_pos,
                ship_orient,
                center_x=128.0,
                center_y=90.0,
                backface_culling=self.backface_culling,
            )
            for x0, y0, x1, y1 in segments:
                pygame.draw.line(self.fb, COL_WHITE, (int(x0), int(y0)), (int(x1), int(y1)), 1)
            self.fb.set_clip(None)

        self.font.draw_text(surf, blueprint.name.upper(), 128, 138, COL_GREEN, center_x=True)
        self.font.draw_text(surf, "ACORNSOFT 1984 BELL & BRABEN", 128, 150, COL_WHITE, center_x=True)
        if controller_name:
            if "xbox" in controller_name.lower():
                self.font.draw_text(surf, "XBOX CONTROLLER READY - PRESS A", 128, 162, COL_YELLOW, center_x=True)
            else:
                self.font.draw_text(surf, "PS5 CONTROLLER READY - PRESS X", 128, 162, COL_YELLOW, center_x=True)
        else:
            self.font.draw_text(surf, "PRESS SPACE/FIRE OR Y TO LOAD", 128, 162, COL_YELLOW, center_x=True)
        if banner_msg:
            self.font.draw_text(surf, banner_msg, 128, 176, COL_YELLOW, center_x=True)
        else:
            mode_tag = "F12: BBC" if self.hires_mode else "F12: HI-RES"
            self.font.draw_text(surf, f"TAB: LAB  F10: LOAD  {mode_tag}", 128, 176, COL_CYAN, center_x=True)

    def render_commander_status(self, cmdr: Commander, system: PlanetarySystem, target_sys: PlanetarySystem, condition: str) -> None:
        self._draw_menu_header(f"COMMANDER {cmdr.name}")
        surf = self.active_surface
        y = 20
        self.font.draw_text(surf, f"Present System  : {system.name.capitalize()}", 6, y, COL_WHITE); y += 10
        self.font.draw_text(surf, f"Hyperspace Syst : {target_sys.name.capitalize()}", 6, y, COL_WHITE); y += 10
        cond_col = COL_GREEN if condition in ("DOCKED", "GREEN") else (COL_YELLOW if condition == "YELLOW" else COL_RED)
        self.font.draw_text(surf, f"Condition       : {condition.capitalize()}", 6, y, cond_col); y += 10
        self.font.draw_text(surf, f"Fuel            : {cmdr.fuel_tenths / 10.0:.1f} Light Years", 6, y, COL_WHITE); y += 10
        self.font.draw_text(surf, f"Cash            : {cmdr.format_credits()} Cr", 6, y, COL_YELLOW); y += 10
        self.font.draw_text(surf, f"Legal Status    : {cmdr.legal_string}", 6, y, COL_WHITE); y += 10
        self.font.draw_text(surf, f"Rating          : {cmdr.rating_string}", 6, y, COL_GREEN); y += 13

        self.font.draw_text(surf, "EQUIPMENT:", 6, y, COL_YELLOW); y += 10
        eq_lines: List[str] = []
        for view, ltype in cmdr.lasers.items():
            if ltype != "NONE":
                eq_lines.append(f"{view.capitalize()} {LASER_DISPLAY_NAMES[ltype]} Laser")
        if cmdr.large_cargo_bay:
            eq_lines.append("Large Cargo Bay")
        if cmdr.ecm_system:
            eq_lines.append("E.C.M. System")
        if cmdr.fuel_scoops:
            eq_lines.append("Fuel Scoops")
        if cmdr.escape_capsule:
            eq_lines.append("Escape Capsule")
        if cmdr.energy_bomb:
            eq_lines.append("Energy Bomb")
        if cmdr.naval_energy_unit:
            eq_lines.append("Naval Energy Unit")
        elif cmdr.extra_energy_unit:
            eq_lines.append("Extra Energy Unit")
        if cmdr.docking_computer:
            eq_lines.append("Docking Computers")
        if cmdr.galactic_hyperdrive:
            eq_lines.append("Galactic Hyperdrive")

        for line in eq_lines[:7]:
            self.font.draw_text(surf, f" - {line}", 8, y, COL_WHITE)
            y += 9

    def render_system_data(self, system: PlanetarySystem) -> None:
        self._draw_menu_header(f"DATA ON {system.name}")
        surf = self.active_surface
        y = 22
        self.font.draw_text(surf, f"Economy   : {system.economy_name}", 6, y, COL_WHITE); y += 12
        self.font.draw_text(surf, f"Government: {system.government_name}", 6, y, COL_WHITE); y += 12
        self.font.draw_text(surf, f"Tech.Level: {system.display_tech_level}", 6, y, COL_WHITE); y += 12
        self.font.draw_text(surf, f"Population: {system.population / 10.0:.1f} Billion", 6, y, COL_WHITE); y += 12
        self.font.draw_text(surf, f"          ({system.species})", 6, y, COL_YELLOW); y += 12
        self.font.draw_text(surf, f"Gross Prod: {system.productivity} M CR", 6, y, COL_WHITE); y += 12
        self.font.draw_text(surf, f"Av.Radius : {system.radius} km", 6, y, COL_WHITE); y += 16

        self.font.draw_wrapped(surf, system.description, 6, y, max_cols=30, color=COL_GREEN, line_height=10)

    def render_market_screen(
        self,
        system: PlanetarySystem,
        cmdr: Commander,
        mode: str,  # "PRICES", "BUY", "SELL"
        selected_idx: int,
        market_quantities: Optional[List[int]] = None,
    ) -> None:
        if self.hires_mode:
            titles = {
                "PRICES": f"{system.name} MARKET PRICES",
                "BUY": f"BUY CARGO (CASH: {cmdr.format_credits()} Cr  FREE: {cmdr.cargo_tonnes_free}t)",
                "SELL": f"SELL CARGO (CASH: {cmdr.format_credits()} Cr  FREE: {cmdr.cargo_tonnes_free}t)",
            }
        else:
            titles = {
                "PRICES": f"{system.name} MARKET PRICES",
                "BUY": f"BUY CARGO ({cmdr.format_credits()} Cr)",
                "SELL": f"SELL CARGO (FREE: {cmdr.cargo_tonnes_free}t)",
            }
        self._draw_menu_header(titles.get(mode, f"{system.name} MARKET PRICES"))
        surf = self.active_surface
        self.font.draw_text(surf, "COMMODITY     PRICE  AVAIL HOLD", 4, 17, COL_YELLOW)

        prices, gen_quantities = generate_market(system, cmdr.market_fluct)
        quantities = market_quantities if market_quantities is not None else gen_quantities
        y = 27
        for idx, item in enumerate(COMMODITIES):
            is_sel = (mode in ("BUY", "SELL")) and (idx == selected_idx)
            row_col = COL_GREEN if is_sel else COL_WHITE
            if is_sel:
                self._draw_rect(surf, (35, 35, 35), (2, y - 1, 252, 9))

            p_str = f"{prices[idx] / 10.0:5.1f}"
            q_str = f"{quantities[idx]:2d}{item.unit_str:<2}" if quantities[idx] > 0 else "  - "
            h_str = f"{cmdr.cargo[idx]:2d}{item.unit_str}" if cmdr.cargo[idx] > 0 else " -"
            prefix = ">" if is_sel else " "
            line = f"{prefix}{item.name:<12}{p_str}  {q_str}  {h_str}"
            self.font.draw_text(surf, line[:31], 3, y, row_col)
            y += 9

        if mode in ("BUY", "SELL"):
            action_hint = "X/RET/RIGHT: BUY 1  LEFT: SELL" if mode == "BUY" else "X/RET: SELL ALL  LEFT: SELL 1"
            self.font.draw_text(surf, action_hint, 128, 182, COL_YELLOW, center_x=True)

    def render_inventory(self, cmdr: Commander) -> None:
        self._draw_menu_header("INVENTORY")
        surf = self.active_surface
        y = 22
        self.font.draw_text(surf, f"Fuel : {cmdr.fuel_tenths / 10.0:.1f} Light Years", 8, y, COL_WHITE); y += 11
        self.font.draw_text(surf, f"Cash : {cmdr.format_credits()} Cr", 8, y, COL_YELLOW); y += 14
        self.font.draw_text(surf, f"Cargo Bay ({cmdr.cargo_tonnes_used}/{cmdr.cargo_capacity}t used):", 8, y, COL_GREEN); y += 12

        any_cargo = False
        for idx, qty in enumerate(cmdr.cargo):
            if qty > 0:
                any_cargo = True
                good = COMMODITIES[idx]
                self.font.draw_text(surf, f" {good.name:<15} {qty:3d} {good.unit_str}", 10, y, COL_WHITE)
                y += 10
        if not any_cargo:
            self.font.draw_text(surf, " None", 10, y, COL_WHITE)

    def render_equip_ship(
        self,
        system: PlanetarySystem,
        cmdr: Commander,
        selected_idx: int,
        laser_mount_prompt: Optional[str] = None,
    ) -> None:
        self._draw_menu_header(f"EQUIP SHIP (CASH: {cmdr.format_credits()} Cr)")
        surf = self.active_surface
        avail_items = [
            item for item in EQUIPMENT_CATALOG
            if item.tech_level <= system.display_tech_level or item.key in ("FUEL", "MISSILE")
        ]

        y = 20
        for idx, item in enumerate(avail_items):
            is_sel = idx == selected_idx
            if is_sel:
                self._draw_rect(surf, (35, 35, 35), (2, y - 1, 252, 10))
            col = COL_GREEN if is_sel else COL_WHITE
            if item.key == "FUEL":
                needed = max(0, cmdr.max_fuel_tenths - cmdr.fuel_tenths)
                cost_str = f"{(needed * item.price) / 10.0:6.1f}"
                label = f"Fuel (+{needed / 10.0:.1f} LY)"
            else:
                cost_str = f"{item.price / 10.0:6.1f}"
                label = item.name
            prefix = ">" if is_sel else " "
            self.font.draw_text(surf, f"{prefix}{label:<21}{cost_str} Cr", 4, y, col)
            y += 11

        if laser_mount_prompt:
            self._draw_rect(surf, COL_BLACK, (14, 148, 228, 36))
            self._draw_rect(surf, COL_YELLOW, (14, 148, 228, 36), 1)
            self.font.draw_text(surf, f"MOUNT {laser_mount_prompt}:", 128, 154, COL_YELLOW, center_x=True)
            self.font.draw_text(surf, "D-PAD / 1:FR 2:RR 3:LF 4:RT", 128, 168, COL_WHITE, center_x=True)
        else:
            self.font.draw_text(surf, "UP/DN: SELECT  X/RETURN: FIT", 128, 181, COL_YELLOW, center_x=True)

    def render_short_range_chart(
        self,
        galaxy: List[PlanetarySystem],
        cmdr: Commander,
        cursor_x: float,
        cursor_y: float,
    ) -> None:
        self._draw_menu_header("SHORT RANGE CHART")
        surf = self.active_surface
        scale = self.active_scale
        curr = galaxy[cmdr.curr_system]
        target = galaxy[cmdr.target_system]

        clip_rect = pygame.Rect(2 * scale, 16 * scale, 252 * scale, 156 * scale)
        surf.set_clip(clip_rect)

        cx_center, cy_center = 128, 94
        scale_x, scale_y = 3.2, 1.6

        # Fuel range circle (7.0 LY max = 17.5 dx units -> 56 px radius)
        fuel_px = int((cmdr.fuel_tenths / 4.0) * scale_x)
        if fuel_px > 2:
            self._draw_circle(surf, COL_GREEN, (cx_center, cy_center), fuel_px, 1)

        # Plot nearby systems
        for sys_obj in galaxy:
            dx = sys_obj.x - curr.x
            dy = sys_obj.y - curr.y
            if abs(dx) <= 38 and abs(dy) <= 46:
                sx = int(cx_center + dx * scale_x)
                sy = int(cy_center + dy * scale_y)
                dot_r = 2 if (sys_obj.economy <= 2) else 1
                self._draw_circle(surf, COL_YELLOW, (sx, sy), dot_r)
                self.font.draw_text(surf, sys_obj.name.capitalize(), sx + 4, sy - 4, COL_WHITE)

        # Draw current system cross
        self._draw_line(surf, COL_RED, (cx_center - 5, cy_center), (cx_center + 5, cy_center), 1)
        self._draw_line(surf, COL_RED, (cx_center, cy_center - 5), (cx_center, cy_center + 5), 1)

        # Draw movable target crosshairs
        tx = int(cx_center + (cursor_x - curr.x) * scale_x)
        ty = int(cy_center + (cursor_y - curr.y) * scale_y)
        self._draw_line(surf, COL_WHITE, (tx - 7, ty), (tx + 7, ty), 1)
        self._draw_line(surf, COL_WHITE, (tx, ty - 7), (tx, ty + 7), 1)

        surf.set_clip(None)
        dist = distance_between(curr, target)
        self._draw_line(surf, COL_WHITE, (1, 173), (254, 173), 1)
        self.font.draw_text(
            surf,
            f"{target.name.capitalize()}  Distance: {dist / 10.0:.1f} LY",
            8,
            178,
            COL_YELLOW,
        )

    def render_long_range_chart(
        self,
        galaxy: List[PlanetarySystem],
        cmdr: Commander,
        cursor_x: float,
        cursor_y: float,
        search_query: str = "",
    ) -> None:
        self._draw_menu_header(f"GALACTIC CHART {cmdr.galaxy_num}")
        surf = self.active_surface
        scale = self.active_scale
        curr = galaxy[cmdr.curr_system]
        target = galaxy[cmdr.target_system]

        chart_y0 = 18
        chart_h = 128  # y from 0..255 mapped to 128 px
        for sys_obj in galaxy:
            sx = sys_obj.x
            sy = chart_y0 + (sys_obj.y // 2)
            if self.hires_mode:
                pygame.draw.rect(surf, COL_WHITE, (sx * scale, sy * scale, 2, 2))
            else:
                self.fb.set_at((sx, sy), COL_WHITE)

        # Fuel range circle around current system
        curr_sx = curr.x
        curr_sy = chart_y0 + (curr.y // 2)
        fuel_r = int(cmdr.fuel_tenths / 4.0)
        if fuel_r > 1:
            self._draw_circle(surf, COL_GREEN, (curr_sx, curr_sy), fuel_r, 1)

        # Target crosshairs
        tx = int(max(2, min(253, cursor_x)))
        ty = int(chart_y0 + max(0, min(127, cursor_y / 2.0)))
        self._draw_line(surf, COL_YELLOW, (tx - 5, ty), (tx + 5, ty), 1)
        self._draw_line(surf, COL_YELLOW, (tx, ty - 5), (tx, ty + 5), 1)

        self._draw_line(surf, COL_WHITE, (1, 150), (254, 150), 1)
        dist = distance_between(curr, target)
        self.font.draw_text(
            surf,
            f"{target.name.capitalize()} ({dist / 10.0:.1f} LY) TL:{target.display_tech_level}",
            6,
            155,
            COL_YELLOW,
        )
        if search_query:
            self.font.draw_text(surf, f"FIND PLANET: {search_query}_", 6, 170, COL_GREEN)
        else:
            self.font.draw_text(surf, "STICK/ARROWS: MOVE  O: FIND", 6, 170, COL_WHITE)

    def render_save_load_menu(
        self,
        saves: List[str],
        selected_idx: int,
        status_msg: str = "",
    ) -> None:
        self._draw_menu_header("COMMANDER DISC CATALOGUE")
        surf = self.active_surface
        y = 22
        self.font.draw_text(surf, "SELECT COMMANDER TO LOAD/SAVE:", 8, y, COL_YELLOW); y += 14

        for idx, fname in enumerate(saves):
            is_sel = idx == selected_idx
            if is_sel:
                self._draw_rect(surf, (35, 35, 35), (4, y - 1, 248, 11))
            col = COL_GREEN if is_sel else COL_WHITE
            prefix = "> " if is_sel else "  "
            self.font.draw_text(surf, f"{prefix}{fname}", 8, y, col)
            y += 12

        self.font.draw_text(surf, "X/RETURN: LOAD   S: SAVE CURRENT", 128, 160, COL_YELLOW, center_x=True)
        self.font.draw_text(surf, "N: RESET NEW JAMESON AT LAVE", 128, 172, COL_WHITE, center_x=True)
        if status_msg:
            self.font.draw_text(surf, status_msg, 128, 182, COL_GREEN, center_x=True)

    def render_lab_overlay(
        self,
        selected_idx: int,
        ship_code: str,
        ship_orient: Orientation,
        fps_mode: str,
        controller_name: str,
    ) -> None:
        """Render the interactive BBC Disc Elite Experimentation & Ship Lab (TAB key)."""
        self._draw_menu_header("BBC ELITE EXPERIMENT LAB")
        surf = self.active_surface
        bp = SHIP_BLUEPRINTS[ship_code]

        if self.hires_mode:
            clip_hi = pygame.Rect(480, 70, 520, 500)
            self.hi_fb.fill(COL_BLACK, clip_hi)
            self.hi_fb.set_clip(clip_hi)
            segments_hi = project_ship_edges(
                bp,
                (48.0, 12.0, max(190.0, bp.size_radius * 2.2)),
                ship_orient,
                fov_scale=512.0,
                center_x=185.0 * 4,
                center_y=78.0 * 4,
                backface_culling=self.backface_culling,
            )
            for x0, y0, x1, y1 in segments_hi:
                pygame.draw.aaline(self.hi_fb, COL_WHITE, (x0, y0), (x1, y1))
            self.hi_fb.set_clip(None)
        else:
            segments = project_ship_edges(
                bp,
                (48.0, 12.0, max(190.0, bp.size_radius * 2.2)),
                ship_orient,
                center_x=185.0,
                center_y=78.0,
                backface_culling=self.backface_culling,
            )
            for x0, y0, x1, y1 in segments:
                pygame.draw.line(self.fb, COL_WHITE, (int(x0), int(y0)), (int(x1), int(y1)), 1)

        options = [
            f"1. Ship: {bp.name}",
            "2. Spawn Ship Ahead",
            "3. +5000 Cr & Full Kit",
            "4. Refill Fuel/Shields",
            f"5. Hidden-Line: {'ON' if self.backface_culling else 'OFF'}",
            f"6. Timing: {fps_mode}",
            f"7. Monitor: {self.phosphor_mode}",
            f"8. Graphics: {'HI-RES VECTOR (F12)' if self.hires_mode else 'BBC 1984 (F12)'}",
            "9. Jump to Witchspace",
            "0. Dock Immediately",
        ]
        y = 20
        for idx, text in enumerate(options):
            is_sel = idx == selected_idx
            col = COL_GREEN if is_sel else COL_YELLOW if idx == 0 else COL_WHITE
            prefix = ">" if is_sel else " "
            self.font.draw_text(surf, f"{prefix}{text[:24]}", 4, y, col)
            y += 12

        self._draw_line(surf, COL_WHITE, (1, 146), (254, 146), 1)
        self.font.draw_text(
            surf,
            f"V:{len(bp.vertices)} E:{len(bp.edges)} F:{len(bp.faces)} SPD:{int(bp.max_speed)}",
            6,
            151,
            COL_GREEN,
        )
        pad_txt = f"PAD: {controller_name[:22]}" if controller_name else "PAD: CONNECT PS5/XBOX PAD"
        self.font.draw_text(surf, pad_txt, 6, 164, COL_YELLOW)
        self.font.draw_text(surf, "L/R: CHANGE SHIP  X/RET: APPLY", 6, 177, COL_WHITE)

    def render_mission_briefing(self, title: str, lines: List[str], ship_bp: Optional[ShipBlueprint], ship_orient: Orientation) -> None:
        self._draw_menu_header(title)
        surf = self.active_surface
        if ship_bp is not None:
            if self.hires_mode:
                segments_hi = project_ship_edges(
                    ship_bp,
                    (0.0, 26.0, 210.0),
                    ship_orient,
                    fov_scale=512.0,
                    center_x=512.0,
                    center_y=248.0,
                    backface_culling=self.backface_culling,
                )
                for x0, y0, x1, y1 in segments_hi:
                    pygame.draw.aaline(surf, COL_WHITE, (x0, y0), (x1, y1))
            else:
                segments = project_ship_edges(
                    ship_bp,
                    (0.0, 26.0, 210.0),
                    ship_orient,
                    center_x=128.0,
                    center_y=62.0,
                    backface_culling=self.backface_culling,
                )
                for x0, y0, x1, y1 in segments:
                    pygame.draw.line(self.fb, COL_WHITE, (int(x0), int(y0)), (int(x1), int(y1)), 1)

        y = 96 if ship_bp is not None else 26
        for line in lines:
            y = self.font.draw_wrapped(surf, line, 6, y, max_cols=30, color=COL_YELLOW, line_height=10)
            y += 2
        self.font.draw_text(surf, "PRESS SPACE OR X TO CONTINUE", 128, 180, COL_GREEN, center_x=True)

    def render_in_flight_banner(self, message: str) -> None:
        if not message:
            return
        surf = self.active_surface
        self.font.draw_text(surf, message, 128, 174, COL_YELLOW, center_x=True)

    # ------------------------------------------------------------------
    # WINDOW SCALING & CRT SCANLINE POST-PROCESSING
    # ------------------------------------------------------------------
    def present(
        self,
        window: pygame.Surface,
        in_flight: bool = False,
        is_overlay: bool = False,
        strip_surf: Optional[pygame.Surface] = None,
    ) -> None:
        win_w, win_h = window.get_size()
        has_strip = strip_surf is not None
        strip_h = strip_surf.get_height() if has_strip else 0
        logical_w = self.HI_W
        logical_h = self.HI_H + strip_h

        scale = min(win_w / logical_w, win_h / logical_h)
        target_w = int(logical_w * scale)
        target_h = int(logical_h * scale)
        ox = (win_w - target_w) // 2
        oy = (win_h - target_h) // 2

        window.fill(COL_BLACK)

        if self.hires_mode:
            work_surf = self.hi_fb
            if self.phosphor_mode != "CLASSIC":
                work_surf = self._apply_phosphor_tint(self.hi_fb, self.phosphor_mode)

            if not has_strip:
                if target_w == self.HI_W and target_h == self.HI_H:
                    window.blit(work_surf, (ox, oy))
                else:
                    scaled = pygame.transform.scale(work_surf, (target_w, target_h))
                    window.blit(scaled, (ox, oy))
            else:
                self.composite_fb.blit(work_surf, (0, 0))
                self.composite_fb.blit(strip_surf, (0, self.HI_H))
                if target_w == logical_w and target_h == logical_h:
                    window.blit(self.composite_fb, (ox, oy))
                else:
                    scaled = pygame.transform.scale(self.composite_fb, (target_w, target_h))
                    window.blit(scaled, (ox, oy))

            pygame.display.flip()
            return

        # BBC Mode (Authentic 1984 256x248 with CRT scanlines)
        work_surf = self.fb
        if self.phosphor_mode != "CLASSIC":
            work_surf = self._apply_phosphor_tint(self.fb, self.phosphor_mode)

        game_scaled = pygame.transform.scale(work_surf, (self.HI_W, self.HI_H))
        if self.scanlines_enabled:
            for sy in range(0, self.HI_H, 4):
                pygame.draw.line(game_scaled, (12, 12, 12), (0, sy), (self.HI_W, sy), 1)

        if not has_strip:
            if target_w == self.HI_W and target_h == self.HI_H:
                window.blit(game_scaled, (ox, oy))
            else:
                scaled = pygame.transform.scale(game_scaled, (target_w, target_h))
                window.blit(scaled, (ox, oy))
        else:
            self.composite_fb.blit(game_scaled, (0, 0))
            self.composite_fb.blit(strip_surf, (0, self.HI_H))
            if target_w == logical_w and target_h == logical_h:
                window.blit(self.composite_fb, (ox, oy))
            else:
                scaled = pygame.transform.scale(self.composite_fb, (target_w, target_h))
                window.blit(scaled, (ox, oy))

        pygame.display.flip()

    @staticmethod
    def _apply_phosphor_tint(src: pygame.Surface, mode: str) -> pygame.Surface:
        tinted = src.copy()
        tint_col = (60, 255, 90) if mode == "GREEN" else (255, 185, 45)
        tinted.fill(tint_col, special_flags=pygame.BLEND_RGB_MULT)
        return tinted
