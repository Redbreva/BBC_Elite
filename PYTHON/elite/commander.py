"""
Commander State, Equipment Table (EQP), Combat Ranks, Legal Status,
Disc Version Special Missions, and Commander File Save/Load.
"""

from __future__ import annotations
from dataclasses import dataclass, field
import json
import os
from typing import Dict, List, Optional, Tuple


@dataclass(frozen=True)
class EquipmentItem:
    key: str
    name: str
    tech_level: int      # Minimum display tech level (1..15)
    price: int           # In 0.1 Cr (e.g. 4000 = 400.0 Cr)


# Exact 1984 BBC Disc Elite Equipment Table
EQUIPMENT_CATALOG: List[EquipmentItem] = [
    EquipmentItem("FUEL",            "Fuel",                 1,     2),   # 0.2 Cr per 0.1 LY
    EquipmentItem("MISSILE",         "Missile",              1,   300),   # 30.0 Cr
    EquipmentItem("LARGE_CARGO",     "Large Cargo Bay",      1,  4000),   # 400.0 Cr (20t -> 35t)
    EquipmentItem("ECM",             "E.C.M. System",        2,  6000),   # 600.0 Cr
    EquipmentItem("PULSE_LASER",     "Pulse Lasers",         3,  4000),   # 400.0 Cr
    EquipmentItem("BEAM_LASER",      "Beam Lasers",          4, 10000),   # 1000.0 Cr
    EquipmentItem("FUEL_SCOOPS",     "Fuel Scoops",          5,  5250),   # 525.0 Cr
    EquipmentItem("ESCAPE_CAPSULE",  "Escape Capsule",       6, 10000),   # 1000.0 Cr
    EquipmentItem("ENERGY_BOMB",     "Energy Bomb",          7,  9000),   # 900.0 Cr
    EquipmentItem("ENERGY_UNIT",     "Extra Energy Unit",    8, 15000),   # 1500.0 Cr
    EquipmentItem("DOCKING_COMP",    "Docking Computers",    9, 15000),   # 1500.0 Cr
    EquipmentItem("GAL_HYPERDRIVE",  "Galactic Hyperdrive", 10, 50000),   # 5000.0 Cr
    EquipmentItem("MINING_LASER",    "Mining Lasers",       10,  8000),   # 800.0 Cr
    EquipmentItem("MILITARY_LASER",  "Military Lasers",     10, 60000),   # 6000.0 Cr
]

LASER_POWER_MAP: Dict[str, int] = {
    "NONE": 0,
    "PULSE_LASER": 2,
    "BEAM_LASER": 4,
    "MINING_LASER": 3,
    "MILITARY_LASER": 7,
}

LASER_DISPLAY_NAMES: Dict[str, str] = {
    "NONE": "None",
    "PULSE_LASER": "Pulse",
    "BEAM_LASER": "Beam",
    "MINING_LASER": "Mining",
    "MILITARY_LASER": "Military",
}

VIEW_MOUNTS = ["FRONT", "REAR", "LEFT", "right".upper()]


@dataclass
class Commander:
    """Represents a BBC Disc Elite Commander file."""
    name: str = "JAMESON"
    credits_tenths: int = 1000          # 100.0 Cr
    fuel_tenths: int = 70               # 7.0 Light Years (Max 70)
    galaxy_num: int = 1                 # 1..8
    curr_system: int = 7                # 7 = LAVE
    target_system: int = 7              # Hyperspace cursor target
    cargo: List[int] = field(default_factory=lambda: [0] * 17)
    cargo_capacity: int = 20            # 20t standard, 35t with Large Cargo Bay
    missiles: int = 3                   # Max 4
    legal_status: int = 0               # 0 = Clean, 1..49 = Offender, 50+ = Fugitive
    score_kills: int = 0                # Combat tally
    # Lasers mounted on FRONT, REAR, LEFT, RIGHT
    lasers: Dict[str, str] = field(
        default_factory=lambda: {
            "FRONT": "PULSE_LASER",
            "REAR": "NONE",
            "LEFT": "NONE",
            "RIGHT": "NONE",
        }
    )
    # Boolean equipment flags
    large_cargo_bay: bool = False
    ecm_system: bool = False
    fuel_scoops: bool = False
    escape_capsule: bool = False
    energy_bomb: bool = False
    extra_energy_unit: bool = False
    naval_energy_unit: bool = False     # Disc Mission 2 reward!
    docking_computer: bool = False
    galactic_hyperdrive: bool = False
    market_fluct: int = 0

    # Disc Version Mission Progression
    # Mission 1: Constrictor Hunt (0=not started, 1=briefed/hunting in Gal 1, 2=hunting in Gal 2 (Orerve/Reesdice), 3=destroyed, 4=rewarded)
    mission1_stage: int = 0
    # Mission 2: Thargoid Plans (0=not started, 1=carrying plans to Birera, 2=completed)
    mission2_stage: int = 0

    @property
    def max_fuel_tenths(self) -> int:
        return 70

    @property
    def cargo_grams_used(self) -> int:
        # Exact weight in grams: tonnes (1,000,000g), kg (1,000g for Gold/Platinum), g (1g for Gem-Stones)
        total = 0
        for idx, qty in enumerate(self.cargo):
            if idx in (13, 14):
                total += qty * 1_000
            elif idx == 15:
                total += qty
            else:
                total += qty * 1_000_000
        return total

    @property
    def cargo_grams_free(self) -> int:
        return max(0, self.cargo_capacity * 1_000_000 - self.cargo_grams_used)

    @property
    def cargo_tonnes_used(self) -> int:
        # Any partial tonne occupied by kg/g counts toward the tonnes used
        return (self.cargo_grams_used + 999_999) // 1_000_000

    @property
    def cargo_tonnes_free(self) -> int:
        return max(0, self.cargo_capacity - self.cargo_tonnes_used)

    @property
    def legal_string(self) -> str:
        if self.legal_status == 0:
            return "Clean"
        if self.legal_status < 50:
            return "Offender"
        return "Fugitive"

    @property
    def rating_string(self) -> str:
        k = self.score_kills
        if k < 8:
            return "Harmless"
        if k < 16:
            return "Mostly Harmless"
        if k < 32:
            return "Poor"
        if k < 64:
            return "Average"
        if k < 128:
            return "Above Average"
        if k < 512:
            return "Competent"
        if k < 2560:
            return "Dangerous"
        if k < 6400:
            return "Deadly"
        return "--- E L I T E ---"

    def format_credits(self) -> str:
        return f"{self.credits_tenths / 10.0:.1f}"

    def to_dict(self) -> dict:
        return {
            "name": self.name,
            "credits_tenths": self.credits_tenths,
            "fuel_tenths": self.fuel_tenths,
            "galaxy_num": self.galaxy_num,
            "curr_system": self.curr_system,
            "target_system": self.target_system,
            "cargo": list(self.cargo),
            "cargo_capacity": self.cargo_capacity,
            "missiles": self.missiles,
            "legal_status": self.legal_status,
            "score_kills": self.score_kills,
            "lasers": dict(self.lasers),
            "large_cargo_bay": self.large_cargo_bay,
            "ecm_system": self.ecm_system,
            "fuel_scoops": self.fuel_scoops,
            "escape_capsule": self.escape_capsule,
            "energy_bomb": self.energy_bomb,
            "extra_energy_unit": self.extra_energy_unit,
            "naval_energy_unit": self.naval_energy_unit,
            "docking_computer": self.docking_computer,
            "galactic_hyperdrive": self.galactic_hyperdrive,
            "market_fluct": self.market_fluct,
            "mission1_stage": self.mission1_stage,
            "mission2_stage": self.mission2_stage,
        }

    @classmethod
    def from_dict(cls, data: dict) -> "Commander":
        cmdr = cls()
        for k, v in data.items():
            if hasattr(cmdr, k):
                setattr(cmdr, k, v)
        return cmdr


def ensure_default_saves(saves_dir: str) -> List[str]:
    """Create helpful starter & experimentation Commander files in saves/ if not present."""
    os.makedirs(saves_dir, exist_ok=True)

    presets = {
        "JAMESON.cmdr": Commander(
            name="JAMESON",
            credits_tenths=1000,   # Classic 100.0 Cr at Lave
            fuel_tenths=70,
            galaxy_num=1,
            curr_system=7,
            target_system=7,
        ),
        "MAX_EQUIPPED.cmdr": Commander(
            name="MAX_EQUIPPED",
            credits_tenths=500000,  # 50,000.0 Cr + full kit for experimenting
            fuel_tenths=70,
            galaxy_num=1,
            curr_system=7,
            target_system=129,      # Zaonce targeted
            cargo_capacity=35,
            missiles=4,
            score_kills=600,        # Competent
            lasers={
                "FRONT": "MILITARY_LASER",
                "REAR": "MILITARY_LASER",
                "LEFT": "BEAM_LASER",
                "RIGHT": "MINING_LASER",
            },
            large_cargo_bay=True,
            ecm_system=True,
            fuel_scoops=True,
            escape_capsule=True,
            energy_bomb=True,
            extra_energy_unit=True,
            docking_computer=True,
            galactic_hyperdrive=True,
        ),
        "CONSTRICTOR_HUNT.cmdr": Commander(
            name="CONSTRICTOR",
            credits_tenths=150000,
            fuel_tenths=70,
            galaxy_num=1,
            curr_system=127,        # Orerve (near Constrictor trail)
            target_system=36,       # Reesdice
            cargo_capacity=35,
            missiles=4,
            score_kills=300,
            lasers={
                "FRONT": "MILITARY_LASER",
                "REAR": "BEAM_LASER",
                "LEFT": "PULSE_LASER",
                "RIGHT": "PULSE_LASER",
            },
            large_cargo_bay=True,
            ecm_system=True,
            fuel_scoops=True,
            escape_capsule=True,
            energy_bomb=True,
            extra_energy_unit=True,
            docking_computer=True,
            galactic_hyperdrive=True,
            mission1_stage=1,
        ),
    }

    for filename, cmdr in presets.items():
        path = os.path.join(saves_dir, filename)
        if not os.path.exists(path):
            with open(path, "w", encoding="utf-8") as f:
                json.dump(cmdr.to_dict(), f, indent=2)

    return sorted(f for f in os.listdir(saves_dir) if f.endswith(".cmdr"))
