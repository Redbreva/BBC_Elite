"""
Function key label strip for BBC Elite.
Emulates the authentic BBC Micro keyboard template strip with modern clickability.
"""

from typing import List, Optional, Tuple, Dict
import pygame

class FunctionKeyStrip:
    STRIP_HEIGHT = 64
    NUM_BUTTONS = 12

    def __init__(self) -> None:
        self.f_key_font: Optional[pygame.font.Font] = None
        self.label_font: Optional[pygame.font.Font] = None
        self._cache: Dict[Tuple[str, Tuple[int, int, int]], pygame.Surface] = {}
        self._init_fonts()

    def _init_fonts(self) -> None:
        if not pygame.font.get_init():
            try:
                pygame.font.init()
            except Exception:
                return
        sysfonts = ["menlo", "monaco", "sfnsmono", "consolas", "courier", "dejavusansmono", "monospace"]
        try:
            self.f_key_font = pygame.font.SysFont(sysfonts, 12, bold=True)
            self.label_font = pygame.font.SysFont(sysfonts, 11, bold=False)
        except Exception:
            try:
                self.f_key_font = pygame.font.Font(None, 16)
                self.label_font = pygame.font.Font(None, 15)
            except Exception:
                self.f_key_font = None
                self.label_font = None

    def _render_text(self, text: str, font: Optional[pygame.font.Font], color: Tuple[int, int, int]) -> Optional[pygame.Surface]:
        if font is None or not text:
            return None
        key = (text, color)
        surf = self._cache.get(key)
        if surf is None:
            try:
                surf = font.render(text, True, color)
                self._cache[key] = surf
            except Exception:
                return None
        return surf

    def get_button_specs(self, docked: bool, hires_mode: bool) -> List[Tuple[str, str, List[str]]]:
        """
        Returns list of (f_key, num_key, [line1, line2...]) for buttons 0..11.
        """
        if docked:
            b0 = ("F0", "1", ["Launch"])
            b1 = ("F1", "2", ["Buy", "Cargo"])
            b2 = ("F2", "3", ["Sell", "Cargo"])
            b3 = ("F3", "4", ["Equip", "Ship"])
        else:
            b0 = ("F0", "1", ["Front", "View"])
            b1 = ("F1", "2", ["Rear", "View"])
            b2 = ("F2", "3", ["Left", "View"])
            b3 = ("F3", "4", ["Right", "View"])

        target_mode = "BBC Mode" if hires_mode else "Hi-Res"

        return [
            b0,
            b1,
            b2,
            b3,
            ("F4", "5", ["Long Range", "Chart"]),
            ("F5", "6", ["Short Range", "Chart"]),
            ("F6", "7", ["Data On", "System"]),
            ("F7", "8", ["Market", "Prices"]),
            ("F8", "9", ["Status", "Mode"]),
            ("F9", "0", ["Inventory"]),
            ("TAB", "", ["Ship", "Lab"]),
            ("F12", "", [target_mode]),
        ]

    def get_active_button_idx(self, screen_mode: str, view_dir: str, docked: bool) -> Optional[int]:
        if screen_mode == "LAB":
            return 10
        if screen_mode == "FLIGHT":
            if view_dir == "FRONT":
                return 0
            elif view_dir == "REAR":
                return 1
            elif view_dir == "LEFT":
                return 2
            elif view_dir == "RIGHT":
                return 3
            return 0
        if screen_mode == "BUY":
            return 1
        if screen_mode == "SELL":
            return 2
        if screen_mode == "EQUIP":
            return 3
        if screen_mode == "LONG_CHART":
            return 4
        if screen_mode == "SHORT_CHART":
            return 5
        if screen_mode == "SYSTEM_DATA":
            return 6
        if screen_mode == "MARKET_PRICES":
            return 7
        if screen_mode == "STATUS":
            return 8
        if screen_mode == "INVENTORY":
            return 9
        return None

    def get_button_at(self, x: float, y: float, rect: pygame.Rect) -> Optional[int]:
        if not rect.collidepoint(x, y):
            return None
        rel_x = x - rect.x
        btn_w = rect.width / self.NUM_BUTTONS
        idx = int(rel_x // btn_w)
        if 0 <= idx < self.NUM_BUTTONS:
            return idx
        return None

    def render(
        self,
        surface: pygame.Surface,
        rect: pygame.Rect,
        docked: bool,
        screen_mode: str,
        view_dir: str,
        hires_mode: bool,
        hover_idx: Optional[int] = None,
    ) -> None:
        # Background: dark charcoal bezel
        pygame.draw.rect(surface, (16, 17, 22), rect)

        # Top border accent line separating from the game screen
        pygame.draw.line(surface, (70, 75, 95), (rect.x, rect.y), (rect.right, rect.y), 1)

        specs = self.get_button_specs(docked, hires_mode)
        active_idx = self.get_active_button_idx(screen_mode, view_dir, docked)

        btn_w = rect.width / self.NUM_BUTTONS

        for i, (f_k, n_k, lines) in enumerate(specs):
            bx = int(rect.x + i * btn_w)
            bw = int(rect.x + (i + 1) * btn_w) - bx
            btn_r = pygame.Rect(bx + 1, rect.y + 3, bw - 2, rect.height - 6)

            is_active = (i == active_idx)
            is_hover = (i == hover_idx)

            # Colors
            if is_active:
                bg_col = (34, 38, 52)
                border_col = (235, 195, 65)  # Bright amber active border
            elif is_hover:
                bg_col = (28, 30, 42)
                border_col = (130, 140, 170) # Subtle hover highlight
            else:
                bg_col = (21, 22, 29)
                border_col = (46, 49, 62)

            pygame.draw.rect(surface, bg_col, btn_r, border_radius=3)
            pygame.draw.rect(surface, border_col, btn_r, width=1, border_radius=3)

            # Header: Faint Fx + Normal Number Key
            f_col = (175, 80, 80) if f_k.startswith("F") else (110, 130, 170)
            f_surf = self._render_text(f_k, self.f_key_font, f_col)
            if f_surf:
                surface.blit(f_surf, (btn_r.x + 5, btn_r.y + 4))

            if n_k:
                sep_surf = self._render_text("/", self.f_key_font, (80, 85, 105))
                n_col = (255, 235, 100) if is_active else (230, 230, 240)
                n_surf = self._render_text(n_k, self.f_key_font, n_col)
                if sep_surf and f_surf:
                    surface.blit(sep_surf, (btn_r.x + 5 + f_surf.get_width() + 2, btn_r.y + 4))
                if n_surf and sep_surf and f_surf:
                    surface.blit(n_surf, (btn_r.x + 5 + f_surf.get_width() + sep_surf.get_width() + 4, btn_r.y + 4))

            # Action labels (1 or 2 lines)
            lbl_col = (255, 235, 120) if is_active else ((255, 255, 255) if is_hover else (220, 220, 230))
            line_surfs = [self._render_text(line, self.label_font, lbl_col) for line in lines]
            valid_surfs = [s for s in line_surfs if s is not None]

            if valid_surfs:
                line_spacing = 13
                total_h = len(valid_surfs) * line_spacing
                start_y = btn_r.y + 20 + ((btn_r.height - 20) - total_h) // 2
                for j, s in enumerate(valid_surfs):
                    lx = btn_r.x + (btn_r.width - s.get_width()) // 2
                    surface.blit(s, (lx, start_y + j * line_spacing))
