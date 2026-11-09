"""
3D Space Flight Simulation, AI Tactics (TACTICS), Stardust (STARS),
Solar Corona Fuel Scooping, Cargo Scooping, and Station Docking.
"""

from __future__ import annotations
from dataclasses import dataclass, field
import math
import random
from typing import List, Optional, Tuple

from .commander import Commander, LASER_POWER_MAP
from .galaxy import COMMODITIES, PlanetarySystem
from .math3d import (
    Orientation,
    Vec3,
    rotate_point_by_player,
    vec_add,
    vec_dot,
    vec_length,
    vec_normalize,
    vec_scale,
    vec_sub,
)
from .ships_data import SHIP_BLUEPRINTS, ShipBlueprint


@dataclass
class ExplosionCloud:
    """BBC Elite expanding vertex particle cloud when a ship is destroyed."""
    pos: Vec3
    particles: List[Tuple[Vec3, Vec3]]  # (offset, velocity)
    age: float = 0.0
    duration: float = 1.35


@dataclass
class ShipInstance:
    """An active 3D object in the local space bubble (FRIN / INWK)."""
    uid: int
    blueprint: ShipBlueprint
    pos: Vec3
    orient: Orientation = field(default_factory=Orientation)
    speed: float = 0.0
    roll_rate: float = 0.0
    pitch_rate: float = 0.0
    energy: int = 100
    missiles: int = 0
    hostile: bool = False
    firing_laser_timer: float = 0.0
    ecm_immune: bool = False
    cargo_commodity: Optional[int] = None  # Specific commodity if dropped from a ship

    @property
    def role(self) -> str:
        return self.blueprint.role


class SpaceBubble:
    """Manages all 3D entities, physics, AI, and combat in the current star system."""

    MAX_SPEED = 40.0
    SAFE_ZONE_DIST = 2600.0

    def __init__(self, cmdr: Commander, system: PlanetarySystem, witchspace: bool = False) -> None:
        self.cmdr = cmdr
        self.system = system
        self.witchspace = witchspace
        self.rng = random.Random()
        self._next_uid = 1

        # Player flight state
        self.speed: float = 12.0
        self.roll_rate: float = 0.0   # Current roll indicator (-1.0 .. +1.0)
        self.pitch_rate: float = 0.0  # Current pitch indicator (-1.0 .. +1.0)

        # Shields & 4 Energy Banks (0..64 each, total 256)
        self.front_shield: float = 255.0
        self.aft_shield: float = 255.0
        self.energy: float = 255.0    # 4 banks of 64
        self.laser_temp: float = 0.0  # 0..255
        self.cabin_temp: float = 30.0 # 0..255
        self.altitude: float = 255.0  # 0..255

        # Missile targeting state: "NONE", "SEEKING", "LOCKED"
        self.missile_state: str = "NONE"
        self.missile_target_uid: Optional[int] = None
        self.ecm_timer: float = 0.0
        self.energy_bomb_flash: float = 0.0
        self.docking_computer_on: bool = False

        # Celestial bodies in viewer space
        # Planet is ahead/below on launch; Sun is high & far off to the side/rear
        self.planet_pos: Vec3 = (0.0, -900.0, 6200.0)
        self.planet_radius: float = 1250.0
        self.sun_pos: Vec3 = (-4500.0, 2200.0, -8800.0)
        self.sun_radius: float = 1150.0

        # Active ships & objects (station is a ShipInstance with role="station")
        self.ships: List[ShipInstance] = []
        self.explosions: List[ExplosionCloud] = []

        # 20 3D Stardust particles in viewer space [-240..240, -180..180, 20..360]
        self.stars: List[Vec3] = [
            (
                self.rng.uniform(-240.0, 240.0),
                self.rng.uniform(-180.0, 180.0),
                self.rng.uniform(25.0, 350.0),
            )
            for _ in range(22)
        ]

        self.spawn_timer: float = 6.5
        self.fuel_scoop_accum: float = 0.0

        if self.witchspace:
            # Witchspace has no planet, sun, or station — only Thargoids!
            self.planet_pos = (0.0, 0.0, 999999.0)
            self.sun_pos = (0.0, 0.0, -999999.0)
            self.spawn_ship("THARGOID", (220.0, 60.0, 1600.0), hostile=True)
            self.spawn_ship("THARGOID", (-280.0, -90.0, 2100.0), hostile=True)
        else:
            # Spawn orbiting station
            self._spawn_station_on_launch()

    def _station_blueprint_code(self) -> str:
        # In BBC Disc Elite, high tech systems (Tech Level >= 10) feature the Dodo Station!
        if self.system.display_tech_level >= 10:
            return "DODO"
        return "CORIOLIS"

    def _spawn_station_on_launch(self) -> None:
        """Place the station right behind the player as we launch from its slot."""
        code = self._station_blueprint_code()
        bp = SHIP_BLUEPRINTS[code]
        orient = Orientation(
            sidev=(1.0, 0.0, 0.0),
            roofv=(0.0, 1.0, 0.0),
            nosev=(0.0, 0.0, 1.0),  # Slot (+Z) pointing forward along player's launch trajectory
        )
        station = ShipInstance(
            uid=self._alloc_uid(),
            blueprint=bp,
            pos=(0.0, 0.0, -340.0),
            orient=orient,
            speed=0.0,
            roll_rate=0.35,  # Classic constant station spin around Z axis
            energy=255,
            hostile=False,
        )
        self.ships.append(station)

    def setup_arrival_from_hyperspace(self) -> None:
        """Position planet, sun, and traffic after jumping into a system."""
        self.ships.clear()
        self.explosions.clear()
        self.planet_pos = (0.0, 180.0, 5600.0)
        self.sun_pos = (3600.0, -1400.0, 7400.0)
        self.speed = 16.0
        self.docking_computer_on = False

        # Mission 1: Constrictor showdown at Reesdice (system 36 in Galaxy 2, or tracked target)
        if self.cmdr.mission1_stage in (1, 2) and (
            (self.cmdr.galaxy_num == 1 and self.cmdr.curr_system == 36)
            or (self.cmdr.galaxy_num == 2 and self.cmdr.curr_system == 36)
        ):
            self.spawn_ship("CONSTRICTOR", (0.0, 40.0, 1450.0), hostile=True)
        else:
            # Spawn an ambient asteroid or trader on arrival
            if self.rng.random() < 0.55:
                self.spawn_ship("ASTEROID", (self.rng.uniform(-450, 450), self.rng.uniform(-250, 250), 1750.0))

    def _alloc_uid(self) -> int:
        uid = self._next_uid
        self._next_uid += 1
        return uid

    def get_station(self) -> Optional[ShipInstance]:
        for s in self.ships:
            if s.role == "station":
                return s
        return None

    @property
    def in_safe_zone(self) -> bool:
        st = self.get_station()
        if st is None:
            return False
        return vec_length(st.pos) < self.SAFE_ZONE_DIST

    @property
    def condition_status(self) -> str:
        """Return 'DOCKED', 'GREEN', 'YELLOW', or 'RED'."""
        if any(s.hostile for s in self.ships):
            return "RED"
        if len(self.ships) > 0:
            return "YELLOW"
        return "GREEN"

    @property
    def mass_locked(self) -> bool:
        """Check whether Torus Jump Drive ('J') is mass-locked by nearby ships or station."""
        if self.witchspace or self.in_safe_zone:
            return True
        if vec_length(self.planet_pos) < 2400.0 or vec_length(self.sun_pos) < 2400.0:
            return True
        for s in self.ships:
            if vec_length(s.pos) < 2800.0:
                return True
        return False

    def spawn_ship(
        self,
        blueprint_code: str,
        pos: Optional[Vec3] = None,
        *,
        hostile: Optional[bool] = None,
        cargo_commodity: Optional[int] = None,
    ) -> ShipInstance:
        bp = SHIP_BLUEPRINTS[blueprint_code]
        if pos is None:
            angle = self.rng.uniform(0.0, 2.0 * math.pi)
            r = self.rng.uniform(120.0, 420.0)
            z = self.rng.uniform(1100.0, 1950.0)
            pos = (r * math.cos(angle), r * math.sin(angle), z)

        orient = Orientation()
        orient.rotate_local(
            self.rng.uniform(-0.8, 0.8),
            self.rng.uniform(-1.5, 1.5),
            self.rng.uniform(-0.8, 0.8),
        )

        if hostile is None:
            hostile = bp.role in ("pirate", "thargoid", "thargon", "boss")
            if bp.role == "cop" and self.cmdr.legal_status >= 40:
                hostile = True
            if bp.role == "bounty_hunter" and self.cmdr.legal_status >= 20:
                hostile = True

        ship = ShipInstance(
            uid=self._alloc_uid(),
            blueprint=bp,
            pos=pos,
            orient=orient,
            speed=bp.max_speed * (0.65 if bp.max_speed > 0 else 0.0),
            roll_rate=0.35 if bp.role == "station" else self.rng.uniform(-0.25, 0.25),
            pitch_rate=0.0,
            energy=bp.energy,
            missiles=bp.missiles,
            hostile=hostile,
            ecm_immune=(bp.id_code in ("CONSTRICTOR", "COUGAR", "THARGOID")),
            cargo_commodity=cargo_commodity,
        )
        self.ships.append(ship)
        return ship

    def trigger_energy_bomb(self) -> List[Tuple[str, int]]:
        """Destroy all non-station, non-Constrictor ships in the local bubble."""
        self.energy_bomb_flash = 0.45
        destroyed: List[Tuple[str, int]] = []
        survivors: List[ShipInstance] = []
        for s in self.ships:
            if s.role == "station" or s.blueprint.id_code == "CONSTRICTOR":
                survivors.append(s)
            else:
                self._create_explosion(s)
                if s.blueprint.bounty > 0:
                    destroyed.append((s.blueprint.name, s.blueprint.bounty))
        self.ships = survivors
        return destroyed

    def _create_explosion(self, ship: ShipInstance) -> None:
        particles: List[Tuple[Vec3, Vec3]] = []
        for lv in ship.blueprint.vertices:
            wv = ship.orient.local_to_world(lv)
            for _ in range(2):
                vel = (
                    wv[0] * self.rng.uniform(1.2, 2.8) + self.rng.uniform(-45, 45),
                    wv[1] * self.rng.uniform(1.2, 2.8) + self.rng.uniform(-45, 45),
                    wv[2] * self.rng.uniform(1.2, 2.8) + self.rng.uniform(-45, 45),
                )
                particles.append((wv, vel))
        self.explosions.append(ExplosionCloud(pos=ship.pos, particles=particles))

    def fire_player_laser(self, view_dir: str) -> Tuple[bool, Optional[ShipInstance], bool]:
        """
        Attempt to fire the laser mounted on view_dir ('FRONT', 'REAR', 'LEFT', 'RIGHT').
        Returns (fired, hit_ship, destroyed).
        """
        laser_type = self.cmdr.lasers.get(view_dir, "NONE")
        power = LASER_POWER_MAP.get(laser_type, 0)
        if power <= 0 or self.laser_temp >= 242.0:
            return False, None, False

        heat_cost = 9.5 if laser_type != "MILITARY_LASER" else 7.0
        self.laser_temp = min(255.0, self.laser_temp + heat_cost)

        # Raycast in view_dir
        best_ship: Optional[ShipInstance] = None
        best_z: float = 999999.0

        for s in self.ships:
            # Transform ship position to current view space
            vx, vy, vz = s.pos
            if view_dir == "REAR":
                vx, vy, vz = -vx, vy, -vz
            elif view_dir == "LEFT":
                vx, vy, vz = vz, vy, -vx
            elif view_dir == "RIGHT":
                vx, vy, vz = -vz, vy, vx

            if vz <= 25.0 or vz > 3200.0:
                continue

            # Distance from the center crosshair line (0, 0, vz)
            perp_dist = math.hypot(vx, vy)
            hit_radius = s.blueprint.size_radius * 1.12 + 12.0
            if perp_dist <= hit_radius and vz < best_z:
                best_z = vz
                best_ship = s

        if best_ship is None:
            return True, None, False

        # Apply laser damage
        dmg = power * 5
        if laser_type == "MINING_LASER" and best_ship.role == "asteroid":
            dmg = 45  # Mining lasers shatter asteroids rapidly

        # Constrictor is only damaged by Beam or Military lasers!
        if best_ship.blueprint.id_code == "CONSTRICTOR" and laser_type == "PULSE_LASER":
            dmg = 0

        if best_ship.role == "station":
            # Shooting the station angers GalCop!
            self.cmdr.legal_status = min(255, self.cmdr.legal_status + 15)
            for s in self.ships:
                if s.role == "cop":
                    s.hostile = True
            if sum(1 for s in self.ships if s.role == "cop") < 3:
                self.spawn_ship("VIPER", (0.0, 0.0, -360.0), hostile=True)
            return True, best_ship, False

        best_ship.hostile = True
        if best_ship.role in ("trader", "shuttle", "cop"):
            self.cmdr.legal_status = min(255, self.cmdr.legal_status + 4)

        best_ship.energy -= dmg
        if best_ship.energy <= 0:
            self._destroy_ship(best_ship)
            return True, best_ship, True

        return True, best_ship, False

    def _destroy_ship(self, ship: ShipInstance) -> None:
        if ship in self.ships:
            self.ships.remove(ship)
        self._create_explosion(ship)

        if self.missile_target_uid == ship.uid:
            self.missile_target_uid = None
            if self.missile_state == "LOCKED":
                self.missile_state = "NONE"

        # Spawn debris / cargo / splinters
        if ship.blueprint.id_code == "ASTEROID":
            for _ in range(self.rng.randint(2, 4)):
                offset = (self.rng.uniform(-40, 40), self.rng.uniform(-40, 40), self.rng.uniform(-40, 40))
                self.spawn_ship("SPLINTER", vec_add(ship.pos, offset))
            if self.rng.random() < 0.45:
                self.spawn_ship("BOULDER", ship.pos)
        elif ship.blueprint.id_code == "BOULDER":
            self.spawn_ship("SPLINTER", ship.pos)
        elif ship.role in ("trader", "pirate", "bounty_hunter", "boss"):
            if self.rng.random() < 0.60:
                offset = (self.rng.uniform(-25, 25), self.rng.uniform(-25, 25), self.rng.uniform(-25, 25))
                self.spawn_ship("CARGO", vec_add(ship.pos, offset))
            if self.rng.random() < 0.45:
                offset = (self.rng.uniform(-30, 30), self.rng.uniform(-30, 30), self.rng.uniform(-30, 30))
                self.spawn_ship("PLATE", vec_add(ship.pos, offset))
            if self.rng.random() < 0.20:
                self.spawn_ship("ESCAPE_POD", ship.pos)

        if ship.blueprint.id_code == "CONSTRICTOR":
            self.cmdr.mission1_stage = 3

    def launch_player_missile(self) -> Optional[ShipInstance]:
        if self.cmdr.missiles <= 0 or self.missile_state != "LOCKED" or self.missile_target_uid is None:
            return None
        target = next((s for s in self.ships if s.uid == self.missile_target_uid), None)
        if target is None:
            self.missile_state = "NONE"
            return None

        self.cmdr.missiles -= 1
        self.missile_state = "NONE"
        self.missile_target_uid = None

        # Spawn friendly homing missile aimed at target
        mis = ShipInstance(
            uid=self._alloc_uid(),
            blueprint=SHIP_BLUEPRINTS["MISSILE"],
            pos=(0.0, -14.0, 45.0),
            orient=Orientation(),
            speed=46.0,
            energy=20,
            hostile=False,
            cargo_commodity=target.uid,  # Store target UID in cargo_commodity for player missile!
        )
        self.ships.append(mis)
        return target

    def update(
        self,
        dt: float,
        roll_input: float,
        pitch_input: float,
        speed_delta: float,
    ) -> dict:
        """
        Step the 3D space simulation by dt seconds.
        Returns an events dictionary describing hits, scoops, docking, deaths, or messages.
        """
        events = {
            "docked": False,
            "player_died": False,
            "shield_hit": False,
            "scooped": None,
            "bounty_earned": 0,
            "destroyed_name": None,
            "message": None,
            "ecm_active": self.ecm_timer > 0.0,
        }

        # 1. Update player speed, roll, pitch
        self.roll_rate = roll_input
        self.pitch_rate = pitch_input
        if abs(speed_delta) > 0.01:
            self.speed = max(1.0, min(self.MAX_SPEED, self.speed + speed_delta * 26.0 * dt))

        # 2. Docking Computer Autopilot (if active)
        if self.docking_computer_on:
            dock_done = self._update_docking_computer(dt)
            if dock_done:
                events["docked"] = True
                return events

        # Convert roll/pitch input to radians for this frame
        # Roll rotates viewer space around Z; pitch rotates around X
        roll_ang = self.roll_rate * 1.95 * dt
        pitch_ang = self.pitch_rate * 1.55 * dt
        forward_step = self.speed * 18.0 * dt

        # 3. Cool laser & recharge shields/energy banks
        self.laser_temp = max(0.0, self.laser_temp - 28.0 * dt)
        if self.ecm_timer > 0.0:
            self.ecm_timer = max(0.0, self.ecm_timer - dt)
            self.energy = max(0.0, self.energy - 12.0 * dt)
        if self.energy_bomb_flash > 0.0:
            self.energy_bomb_flash = max(0.0, self.energy_bomb_flash - dt)

        recharge_rate = 7.0
        if self.cmdr.naval_energy_unit:
            recharge_rate = 22.0
        elif self.cmdr.extra_energy_unit:
            recharge_rate = 14.0

        self.energy = min(255.0, self.energy + recharge_rate * dt)
        if self.front_shield < 255.0 and self.energy > 32.0:
            delta = min(255.0 - self.front_shield, 12.0 * dt)
            self.front_shield += delta
            self.energy -= delta * 0.35
        if self.aft_shield < 255.0 and self.energy > 32.0:
            delta = min(255.0 - self.aft_shield, 12.0 * dt)
            self.aft_shield += delta
            self.energy -= delta * 0.35

        # 4. Move Planet & Sun relative to player
        if not self.witchspace:
            px, py, pz = self.planet_pos
            pz -= forward_step
            self.planet_pos = rotate_point_by_player((px, py, pz), roll_ang, pitch_ang)

            sx, sy, sz = self.sun_pos
            sz -= forward_step
            self.sun_pos = rotate_point_by_player((sx, sy, sz), roll_ang, pitch_ang)

            # Altitude above planet or sun surface
            p_dist = max(0.0, vec_length(self.planet_pos) - self.planet_radius)
            s_dist = max(0.0, vec_length(self.sun_pos) - self.sun_radius)
            min_surf = min(p_dist, s_dist)
            self.altitude = max(0.0, min(255.0, (min_surf / 2200.0) * 255.0))

            # Cabin temperature from solar proximity + Solar Corona Fuel Scooping!
            if s_dist < 1400.0:
                self.cabin_temp = min(255.0, 30.0 + (1.0 - s_dist / 1400.0) * 245.0)
                if (
                    self.cmdr.fuel_scoops
                    and self.cabin_temp > 155.0
                    and self.cmdr.fuel_tenths < self.cmdr.max_fuel_tenths
                ):
                    self.fuel_scoop_accum += dt * 4.5
                    if self.fuel_scoop_accum >= 1.0:
                        self.fuel_scoop_accum -= 1.0
                        self.cmdr.fuel_tenths = min(self.cmdr.max_fuel_tenths, self.cmdr.fuel_tenths + 1)
                        events["scooped"] = "FUEL SCOOPED"
            else:
                self.cabin_temp = max(30.0, self.cabin_temp - 35.0 * dt)

            if self.altitude <= 1.0 or self.cabin_temp >= 254.0:
                events["player_died"] = True
                return events

            # Spawn station when approaching within safe-zone range of the planet
            if self.get_station() is None and p_dist < 2400.0:
                code = self._station_blueprint_code()
                st_orient = Orientation()
                # Point station docking slot (+Z) generally toward the planet
                to_planet = vec_normalize(self.planet_pos)
                st_orient.nosev = to_planet
                st_orient.tidy()
                self.ships.append(
                    ShipInstance(
                        uid=self._alloc_uid(),
                        blueprint=SHIP_BLUEPRINTS[code],
                        pos=(self.planet_pos[0] * 0.35, self.planet_pos[1] * 0.35 + 220.0, 1950.0),
                        orient=st_orient,
                        speed=0.0,
                        roll_rate=0.35,
                        energy=255,
                    )
                )

        # 5. Update Stardust particles (STARS routine)
        for i, star in enumerate(self.stars):
            sx, sy, sz = star
            sz -= forward_step * 0.45
            sx, sy, sz = rotate_point_by_player((sx, sy, sz), roll_ang, pitch_ang)
            if sz < 20.0:
                sz += 320.0
                sx = self.rng.uniform(-220.0, 220.0)
                sy = self.rng.uniform(-160.0, 160.0)
            elif sz > 350.0:
                sz -= 320.0
            if abs(sx) > 250.0:
                sx = -sx * 0.9
            if abs(sy) > 190.0:
                sy = -sy * 0.9
            self.stars[i] = (sx, sy, sz)

        # 6. Missile Seeking Lock Check
        if self.missile_state == "SEEKING":
            for s in self.ships:
                if s.role == "station":
                    continue
                if s.pos[2] > 40.0 and math.hypot(s.pos[0], s.pos[1]) < s.blueprint.size_radius * 1.6 + 28.0:
                    self.missile_state = "LOCKED"
                    self.missile_target_uid = s.uid
                    events["message"] = f"TARGET LOCKED: {s.blueprint.name.upper()}"
                    break

        # 7. Update all ships in the local bubble (MVEIT + TACTICS)
        ships_to_remove: List[ShipInstance] = []
        for s in list(self.ships):
            if s.firing_laser_timer > 0.0:
                s.firing_laser_timer = max(0.0, s.firing_laser_timer - dt)

            # Rotate ship position and orientation by player's roll/pitch & forward movement
            sx, sy, sz = s.pos
            sz -= forward_step
            s.pos = rotate_point_by_player((sx, sy, sz), roll_ang, pitch_ang)
            s.orient.sidev = rotate_point_by_player(s.orient.sidev, roll_ang, pitch_ang)
            s.orient.roofv = rotate_point_by_player(s.orient.roofv, roll_ang, pitch_ang)
            s.orient.nosev = rotate_point_by_player(s.orient.nosev, roll_ang, pitch_ang)

            # Advance ship along its own nosev
            if s.speed > 0.0:
                step = s.speed * 18.0 * dt
                s.pos = vec_add(s.pos, vec_scale(s.orient.nosev, step))

            # Rotate ship in its own local frame
            s.orient.rotate_local(s.pitch_rate * dt, s.roll_rate * dt)

            # Station Docking & Collision Check
            if s.role == "station":
                dist = vec_length(s.pos)
                if dist < s.blueprint.size_radius * 0.92:
                    # Check if player entered via the front (+Z) docking slot!
                    # Vector from station center to player (at 0,0,0) is -s.pos
                    rel_player = (-s.pos[0], -s.pos[1], -s.pos[2])
                    local_p = s.orient.world_to_local(rel_player)
                    # Slot is on +Z face (local_p[2] > 0), with X in [-42..42], Y in [-18..18]
                    # and player nose (+Z) pointing opposite to station nosev (dot < -0.78)
                    # and player X axis aligned with station X axis (|sidev.x| > 0.72)
                    in_slot_box = (
                        local_p[2] > 60.0
                        and abs(local_p[0]) < 48.0
                        and abs(local_p[1]) < 22.0
                    )
                    approach_cos = s.orient.nosev[2]  # Station nosev Z component (should be < 0 facing player)
                    roll_align = abs(s.orient.sidev[0])
                    if in_slot_box and approach_cos < -0.72 and roll_align > 0.65:
                        events["docked"] = True
                        return events
                    else:
                        # Scraped the station hull or missed the slot angle!
                        events["shield_hit"] = True
                        self._apply_player_damage(45.0, front=True)
                        # Push player back out slightly
                        s.pos = vec_scale(vec_normalize(s.pos), s.blueprint.size_radius * 1.15)
                        if self.energy <= 0.0:
                            events["player_died"] = True
                            return events
                continue

            # Check Cargo / Thargon / Escape Pod Scooping or Collision
            dist = vec_length(s.pos)
            if dist < max(28.0, s.blueprint.size_radius * 0.85):
                if s.role == "missile" and s.hostile:
                    events["shield_hit"] = True
                    self._apply_player_damage(85.0, front=(s.pos[2] >= 0))
                    self._create_explosion(s)
                    ships_to_remove.append(s)
                    if self.energy <= 0.0:
                        events["player_died"] = True
                        return events
                    continue

                # Fuel Scoops: scoopable objects approaching below centerline (pos.y < 8, pos.z > 0)
                if (
                    self.cmdr.fuel_scoops
                    and s.blueprint.scoopable
                    and s.pos[1] < 16.0
                ):
                    scooped_label = self._scoop_object(s)
                    events["scooped"] = scooped_label
                    ships_to_remove.append(s)
                    continue
                elif s.role != "missile":
                    # Hull ramming collision!
                    events["shield_hit"] = True
                    self._apply_player_damage(35.0, front=(s.pos[2] >= 0))
                    s.energy -= 60
                    if s.energy <= 0:
                        self._destroy_ship(s)
                        if s.blueprint.bounty > 0:
                            self.cmdr.credits_tenths += s.blueprint.bounty
                            self.cmdr.score_kills += 1
                            events["bounty_earned"] += s.blueprint.bounty
                            events["destroyed_name"] = s.blueprint.name
                    if self.energy <= 0.0:
                        events["player_died"] = True
                        return events
                    continue

            # Despawn distant non-mission ships
            if dist > 6500.0 and s.blueprint.id_code != "CONSTRICTOR":
                ships_to_remove.append(s)
                continue

            # AI Tactics (TACTICS routine)
            self._run_ai_tactics(s, dt, events)
            if self.energy <= 0.0:
                events["player_died"] = True
                return events

        for r in ships_to_remove:
            if r in self.ships:
                self.ships.remove(r)

        # 8. Update Explosion Clouds
        active_explosions: List[ExplosionCloud] = []
        for exp in self.explosions:
            exp.age += dt
            if exp.age < exp.duration:
                ex, ey, ez = exp.pos
                ez -= forward_step
                exp.pos = rotate_point_by_player((ex, ey, ez), roll_ang, pitch_ang)
                active_explosions.append(exp)
        self.explosions = active_explosions

        # 9. Periodic dynamic encounters outside the station safe zone
        if not self.in_safe_zone:
            self.spawn_timer -= dt
            if self.spawn_timer <= 0.0:
                self.spawn_timer = self.rng.uniform(9.0, 16.0)
                self._spawn_ambient_encounter()

        return events

    def _run_ai_tactics(self, ship: ShipInstance, dt: float, events: dict) -> None:
        """Execute BBC Elite's TACTICS steering and weapon logic for a ship."""
        # ECM destroys active missiles (unless immune)
        if self.ecm_timer > 0.0 and ship.role == "missile" and not ship.ecm_immune:
            self._create_explosion(ship)
            if ship in self.ships:
                self.ships.remove(ship)
            return

        # Player-launched missile homing on target ship
        if ship.role == "missile" and not ship.hostile and ship.cargo_commodity is not None:
            target = next((t for t in self.ships if t.uid == ship.cargo_commodity), None)
            if target is None:
                self._create_explosion(ship)
                if ship in self.ships:
                    self.ships.remove(ship)
                return
            to_target = vec_sub(target.pos, ship.pos)
            dist = vec_length(to_target)
            if dist < target.blueprint.size_radius + 26.0:
                # Missile hit target!
                if target.ecm_immune and self.rng.random() < 0.5:
                    # Target triggers ECM!
                    self.ecm_timer = 1.2
                    self._create_explosion(ship)
                    if ship in self.ships:
                        self.ships.remove(ship)
                    events["message"] = "E.C.M. JAMMING DETECTED"
                    return
                target.energy -= 180
                self._create_explosion(ship)
                if ship in self.ships:
                    self.ships.remove(ship)
                if target.energy <= 0:
                    self._destroy_ship(target)
                    self.cmdr.score_kills += 1
                    if target.blueprint.bounty > 0:
                        self.cmdr.credits_tenths += target.blueprint.bounty
                        events["bounty_earned"] += target.blueprint.bounty
                    events["destroyed_name"] = target.blueprint.name
                return
            self._steer_ship_toward(ship, to_target, dt, turn_mult=2.5)
            return

        # Hostile missile homing on player (at origin 0,0,0)
        if ship.role == "missile" and ship.hostile:
            to_player = (-ship.pos[0], -ship.pos[1], -ship.pos[2])
            self._steer_ship_toward(ship, to_player, dt, turn_mult=2.2)
            return

        # Passive drifting objects (asteroids, cargo, plates)
        if ship.role in ("asteroid", "cargo"):
            return

        # Hostile combat AI (Pirates, Thargoids, Vipers, Constrictor)
        if ship.hostile:
            to_player = (-ship.pos[0], -ship.pos[1], -ship.pos[2])
            dist = vec_length(to_player)
            dir_to_player = vec_normalize(to_player)

            # Evade if very close, otherwise steer to attack player
            if dist < 240.0:
                target_vec = (dir_to_player[0], -dir_to_player[1], -dir_to_player[2])
            else:
                target_vec = dir_to_player

            self._steer_ship_toward(ship, target_vec, dt)

            # Check if player is in front cone of enemy ship
            aim_cos = vec_dot(ship.orient.nosev, dir_to_player)
            if aim_cos > 0.88 and dist < 1750.0 and ship.blueprint.laser_power > 0:
                if self.rng.random() < 1.8 * dt:
                    ship.firing_laser_timer = 0.22
                    events["shield_hit"] = True
                    dmg = ship.blueprint.laser_power * 4.5
                    self._apply_player_damage(dmg, front=(ship.pos[2] >= 0))

            # Thargoids occasionally launch Thargon drones
            if ship.role == "thargoid" and self.rng.random() < 0.08 * dt:
                if sum(1 for s in self.ships if s.role == "thargon") < 4:
                    self.spawn_ship("THARGON", ship.pos, hostile=True)

            # Hostile ships occasionally launch a missile if outside safe zone
            if (
                not self.in_safe_zone
                and ship.missiles > 0
                and dist > 450.0
                and dist < 2000.0
                and self.rng.random() < 0.04 * dt
            ):
                ship.missiles -= 1
                mis = ShipInstance(
                    uid=self._alloc_uid(),
                    blueprint=SHIP_BLUEPRINTS["MISSILE"],
                    pos=ship.pos,
                    orient=Orientation(
                        sidev=ship.orient.sidev,
                        roofv=ship.orient.roofv,
                        nosev=ship.orient.nosev,
                    ),
                    speed=42.0,
                    energy=15,
                    hostile=True,
                )
                self.ships.append(mis)
                events["message"] = "INCOMING MISSILE!"

    def _steer_ship_toward(
        self,
        ship: ShipInstance,
        target_vec: Vec3,
        dt: float,
        turn_mult: float = 1.0,
    ) -> None:
        """Rotate ship toward target_vec using local roofv/sidev dot products (BBC TACTICS)."""
        local_t = ship.orient.world_to_local(vec_normalize(target_vec))
        # Roll so target lies in the ship's local Y-Z pitch plane
        if abs(local_t[0]) > 0.08:
            roll_dir = 1.0 if local_t[0] > 0 else -1.0
            ship.roll_rate = roll_dir * ship.blueprint.turn_rate * 1.2 * turn_mult
        else:
            ship.roll_rate = 0.0

        # Pitch toward target
        pitch_dir = 1.0 if local_t[1] > 0 else -1.0
        if local_t[2] < 0 and abs(local_t[1]) < 0.2:
            pitch_dir = 1.0
        ship.pitch_rate = pitch_dir * ship.blueprint.turn_rate * 0.95 * turn_mult

    def _apply_player_damage(self, dmg: float, front: bool = True) -> None:
        if front:
            if self.front_shield >= dmg:
                self.front_shield -= dmg
            else:
                rem = dmg - self.front_shield
                self.front_shield = 0.0
                self.energy = max(0.0, self.energy - rem)
        else:
            if self.aft_shield >= dmg:
                self.aft_shield -= dmg
            else:
                rem = dmg - self.aft_shield
                self.aft_shield = 0.0
                self.energy = max(0.0, self.energy - rem)

    def _scoop_object(self, ship: ShipInstance) -> str:
        code = ship.blueprint.id_code
        if code == "THARGON":
            if self.cmdr.cargo_tonnes_free > 0:
                self.cmdr.cargo[16] += 1  # Alien Items!
                return "SCOOPED: ALIEN ITEMS (1t)"
            return "CARGO BAY FULL"
        if code == "SPLINTER" or code == "BOULDER":
            if self.cmdr.cargo_tonnes_free > 0:
                self.cmdr.cargo[12] += 1  # Minerals
                return "SCOOPED: MINERALS (1t)"
            return "CARGO BAY FULL"
        if code == "PLATE":
            if self.cmdr.cargo_tonnes_free > 0:
                self.cmdr.cargo[9] += 1   # Alloys
                return "SCOOPED: ALLOYS (1t)"
            return "CARGO BAY FULL"
        if code == "ESCAPE_POD":
            if self.cmdr.cargo_tonnes_free > 0:
                self.cmdr.cargo[3] += 1   # Slaves
                return "SCOOPED: ESCAPE CAPSULE (SLAVES)"
            return "CARGO BAY FULL"
        # Cargo canister: random trade good (0..15)
        good_idx = ship.cargo_commodity if ship.cargo_commodity is not None else self.rng.randint(0, 15)
        good = COMMODITIES[good_idx]
        if good.units == 0 and self.cmdr.cargo_tonnes_free <= 0:
            return "CARGO BAY FULL"
        self.cmdr.cargo[good_idx] += 1
        return f"SCOOPED: {good.name.upper()} (1{good.unit_str})"

    def _spawn_ambient_encounter(self) -> None:
        if len(self.ships) >= 7:
            return
        if self.witchspace:
            self.spawn_ship("THARGOID", hostile=True)
            return

        # Danger depends on system government (0 = Anarchy is full of pirates!)
        danger = 7 - self.system.govtype
        roll = self.rng.random()

        if roll < 0.14 * (danger / 4.0):
            # Pirate pack (1..3 ships)
            pirate_types = ["SIDEWINDER", "MAMBA", "KRAIT", "ADDER", "GECKO", "COBRA_MK1", "ASP_MK2", "WOLF_MK2", "MORAY"]
            count = self.rng.randint(1, min(3, max(1, danger // 2)))
            for _ in range(count):
                p_code = self.rng.choice(pirate_types)
                self.spawn_ship(p_code, hostile=True)
        elif roll < 0.25:
            # Trader (Cobra Mk III, Python, Boa, Anaconda)
            trader_types = ["COBRA_MK3", "PYTHON", "BOA", "ANACONDA", "FER_DE_LANCE"]
            self.spawn_ship(self.rng.choice(trader_types), hostile=False)
        elif roll < 0.32 and self.cmdr.legal_status >= 30:
            # GalCop Viper patrol hunting offender/fugitive
            self.spawn_ship("VIPER", hostile=True)
        elif roll < 0.36:
            # Deep-space Thargoid ambush (rare in normal space!)
            if self.rng.random() < 0.18:
                self.spawn_ship("THARGOID", hostile=True)
            else:
                self.spawn_ship("ASTEROID", hostile=False)

    def _update_docking_computer(self, dt: float) -> bool:
        """
        Smoothly fly toward the station's approach waypoint (+Z front of slot),
        align orientation, and dock automatically.
        """
        st = self.get_station()
        if st is None:
            self.docking_computer_on = False
            return False

        # Approach waypoint is 280 units out in front of the station's +Z docking slot
        dist_to_st = vec_length(st.pos)
        local_player = st.orient.world_to_local((-st.pos[0], -st.pos[1], -st.pos[2]))

        # If we are already aligned in front of the slot, fly straight into the station center
        if local_player[2] > 100.0 and abs(local_player[0]) < 85.0 and abs(local_player[1]) < 85.0:
            waypoint = vec_add(st.pos, vec_scale(st.orient.nosev, 90.0))
        else:
            waypoint = vec_add(st.pos, vec_scale(st.orient.nosev, 360.0))

        # Steer player toward waypoint by rolling/pitching viewer space
        wp_norm = vec_normalize(waypoint)
        # Rotate so waypoint is at (0, 0, +Z)
        if abs(wp_norm[0]) > 0.04:
            self.roll_rate = -1.0 if wp_norm[0] > 0 else 1.0
        else:
            # Match station slot horizontal roll alignment
            self.roll_rate = -st.orient.sidev[1] * 1.4

        if abs(wp_norm[1]) > 0.03 or wp_norm[2] < 0:
            self.pitch_rate = 1.0 if wp_norm[1] > 0 else -1.0
        else:
            self.pitch_rate = 0.0

        self.speed = 14.0 if dist_to_st > 420.0 else 9.0

        if dist_to_st < st.blueprint.size_radius * 0.98 and local_player[2] > 40.0:
            self.docking_computer_on = False
            return True

        return False

    def perform_torus_jump(self) -> Optional[str]:
        """
        Execute in-system Torus Jump Drive ('J' key / R3 on PS5 controller).
        Moves player 1200 units forward toward the planet until mass-locked.
        """
        if self.mass_locked:
            return "MASS LOCKED"

        jump_step = 1150.0
        px, py, pz = self.planet_pos
        self.planet_pos = (px, py, pz - jump_step)
        sx, sy, sz = self.sun_pos
        self.sun_pos = (sx, sy, sz - jump_step)

        # Occasional deep-space encounter interrupting Torus drive
        if self.rng.random() < 0.14:
            self._spawn_ambient_encounter()
            return "JUMP INTERRUPTED"
        return None
