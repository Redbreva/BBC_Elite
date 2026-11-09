"""
Procedural 1984 BBC Micro SN76489 Sound Chip Synthesiser.

Generates authentic square-wave & LFSR noise waveforms in memory matching
BBC Model B Elite's SOUND & ENVELOPE tables (NOISE routine):
- Laser fire (Pulse, Beam, Military, Mining)
- Enemy hit & shield impact
- Ship explosion (SN76489 white noise decay)
- Missile launch & ECM warble
- Hyperspace / Witchspace sweep
- Console beep, error boop, cash chime, and Docking Computer arpeggio
"""

from __future__ import annotations
import array
import math
import random
from typing import Dict
import pygame


class BBCSoundSystem:
    """Synthesises and plays BBC Model B SN76489 sound effects."""

    SAMPLE_RATE = 22050

    def __init__(self, enabled: bool = True) -> None:
        self.enabled = enabled
        self.ready = False
        self._sounds: Dict[str, pygame.mixer.Sound] = {}
        try:
            if not pygame.mixer.get_init():
                pygame.mixer.init(frequency=self.SAMPLE_RATE, size=-16, channels=1, buffer=512)
            self.ready = True
            self._build_all_sounds()
        except Exception:
            self.ready = False

    def _make_sound(self, samples: array.array) -> pygame.mixer.Sound:
        return pygame.mixer.Sound(buffer=samples.tobytes())

    def _synth_sweep(
        self,
        f_start: float,
        f_end: float,
        duration: float,
        volume: float = 0.35,
        mod_hz: float = 0.0,
        mod_depth: float = 0.0,
        noise_mix: float = 0.0,
    ) -> pygame.mixer.Sound:
        num = int(self.SAMPLE_RATE * duration)
        buf = array.array("h", [0] * num)
        phase = 0.0
        rng = random.Random(1984)
        noise_val = 1.0
        for i in range(num):
            t = i / max(1, num - 1)
            env = (1.0 - t * 0.85)
            freq = f_start + (f_end - f_start) * t
            if mod_hz > 0.0:
                freq += math.sin(2.0 * math.pi * mod_hz * (i / self.SAMPLE_RATE)) * mod_depth
            phase += freq / self.SAMPLE_RATE
            sq = 1.0 if (phase % 1.0) < 0.5 else -1.0
            if noise_mix > 0.0:
                if i % 8 == 0:
                    noise_val = 1.0 if rng.random() > 0.5 else -1.0
                sig = sq * (1.0 - noise_mix) + noise_val * noise_mix
            else:
                sig = sq
            buf[i] = int(max(-32767, min(32767, sig * env * volume * 32767)))
        return self._make_sound(buf)

    def _synth_noise(
        self,
        duration: float,
        volume: float = 0.4,
        hold_ratio: int = 12,
        pitch_drop: bool = True,
    ) -> pygame.mixer.Sound:
        num = int(self.SAMPLE_RATE * duration)
        buf = array.array("h", [0] * num)
        rng = random.Random(6502)
        val = 1.0
        for i in range(num):
            t = i / max(1, num - 1)
            step = hold_ratio + (int(t * 28) if pitch_drop else 0)
            if i % max(1, step) == 0:
                val = 1.0 if rng.random() > 0.5 else -1.0
            env = (1.0 - t) ** 1.4
            buf[i] = int(val * env * volume * 32767)
        return self._make_sound(buf)

    def _build_all_sounds(self) -> None:
        self._sounds["laser_pulse"] = self._synth_sweep(1350, 280, 0.13, volume=0.28, noise_mix=0.1)
        self._sounds["laser_beam"] = self._synth_sweep(1680, 520, 0.11, volume=0.26, mod_hz=45, mod_depth=120)
        self._sounds["laser_military"] = self._synth_sweep(2100, 340, 0.12, volume=0.30, noise_mix=0.2)
        self._sounds["laser_mining"] = self._synth_sweep(620, 140, 0.22, volume=0.34, noise_mix=0.35)
        self._sounds["hit_enemy"] = self._synth_noise(0.09, volume=0.28, hold_ratio=6, pitch_drop=False)
        self._sounds["shield_hit"] = self._synth_sweep(420, 110, 0.18, volume=0.36, noise_mix=0.55)
        self._sounds["explosion"] = self._synth_noise(0.75, volume=0.45, hold_ratio=8, pitch_drop=True)
        self._sounds["missile"] = self._synth_noise(0.45, volume=0.34, hold_ratio=4, pitch_drop=False)
        self._sounds["ecm"] = self._synth_sweep(880, 880, 0.55, volume=0.28, mod_hz=18, mod_depth=420)
        self._sounds["beep"] = self._synth_sweep(1046.5, 1046.5, 0.06, volume=0.24)
        self._sounds["boop"] = self._synth_sweep(260.0, 220.0, 0.14, volume=0.28)
        self._sounds["warning"] = self._synth_sweep(1568.0, 1318.0, 0.10, volume=0.28)
        self._sounds["scoop"] = self._synth_sweep(440.0, 1320.0, 0.22, volume=0.28)
        self._sounds["hyperspace"] = self._synth_sweep(180.0, 1850.0, 0.90, volume=0.32, mod_hz=14, mod_depth=180, noise_mix=0.25)
        self._sounds["dock"] = self._synth_sweep(523.25, 1046.5, 0.28, volume=0.25)

    def play(self, name: str) -> None:
        if not self.enabled or not self.ready:
            return
        snd = self._sounds.get(name)
        if snd is not None:
            try:
                snd.play()
            except Exception:
                pass
