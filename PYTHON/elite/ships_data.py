"""
Authentic 1984 BBC Micro Disc Elite 3D Ship Blueprints (XX21).

Includes all ships from the Acornsoft BBC Model B Disc release (both docked/
safe-zone flight and deep-space / Witchspace blueprints):
- Stations: Coriolis Station, Dodo Station
- Traders & Pirates: Cobra Mk III, Cobra Mk I, Python, Boa, Anaconda,
  Fer-de-Lance, Asp Mk II, Sidewinder, Mamba, Krait, Adder, Gecko,
  Moray Star Boat, Worm, Wolf Mk II
- GalCop & Shuttles: Viper, Orbit Shuttle, Transporter
- Disc Mission Ships: Constrictor (Mission 1), Cougar
- Aliens: Thargoid Invasion Ship, Thargon Drone
- Ordnance & Objects: Missile, Asteroid, Boulder, Splinter,
  Cargo Canister, Alloy Plate, Escape Capsule

Each blueprint stores:
- vertices: list of (x, y, z) in ship-space coordinates
- edges: list of (v1, v2, face1, face2) where face1/face2 index into faces
  (or -1 if an edge is always visible, e.g. laser barrel / antenna / slot detail)
- faces: list of (nx, ny, nz, px, py, pz) outward surface normal & reference point
  for Bell & Braben's BACKFACE hidden-line removal algorithm.
"""

from __future__ import annotations
from dataclasses import dataclass
import math
from typing import Dict, List, Tuple


@dataclass(frozen=True)
class ShipBlueprint:
    id_code: str
    name: str
    role: str  # "station", "trader", "pirate", "cop", "bounty_hunter", "thargoid", "thargon", "missile", "asteroid", "cargo", "shuttle", "boss"
    vertices: List[Tuple[float, float, float]]
    edges: List[Tuple[int, int, int, int]]  # (v0, v1, face_a, face_b); -1 = always visible
    faces: List[Tuple[float, float, float, float, float, float]]  # (nx, ny, nz, ref_x, ref_y, ref_z)
    max_speed: float
    turn_rate: float
    energy: int
    laser_power: int
    missiles: int
    bounty: int          # In 0.1 Cr (e.g. 50 = 5.0 Cr, 1500 = 150.0 Cr)
    scoopable: bool
    size_radius: float
    gun_vertex: int = 0


def _build_convex_hull_blueprint(
    id_code: str,
    name: str,
    role: str,
    vertices: List[Tuple[float, float, float]],
    polygons: List[List[int]],
    extra_edges: List[Tuple[int, int, int]] | None = None,
    *,
    max_speed: float = 28.0,
    turn_rate: float = 1.0,
    energy: int = 120,
    laser_power: int = 2,
    missiles: int = 1,
    bounty: int = 100,
    scoopable: bool = False,
    gun_vertex: int = 0,
) -> ShipBlueprint:
    """
    Build a ShipBlueprint with outward face normals and edge-to-face adjacency
    for authentic BBC Elite hidden-line removal (BACKFACE).
    extra_edges is an optional list of (v0, v1, face_idx) for surface details
    such as the docking slot, engine exhausts, or laser gun barrels.
    """
    # Compute geometric center to ensure normals point strictly outward
    cx = sum(v[0] for v in vertices) / len(vertices)
    cy = sum(v[1] for v in vertices) / len(vertices)
    cz = sum(v[2] for v in vertices) / len(vertices)

    faces: List[Tuple[float, float, float, float, float, float]] = []
    edge_map: Dict[Tuple[int, int], List[int]] = {}

    for f_idx, poly in enumerate(polygons):
        p0 = vertices[poly[0]]
        p1 = vertices[poly[1]]
        p2 = vertices[poly[2]]

        ux, uy, uz = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
        vx, vy, vz = p2[0] - p0[0], p2[1] - p0[1], p2[2] - p0[2]
        nx = uy * vz - uz * vy
        ny = uz * vx - ux * vz
        nz = ux * vy - uy * vx
        mag = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
        nx, ny, nz = nx / mag, ny / mag, nz / mag

        # Face centroid
        fcx = sum(vertices[i][0] for i in poly) / len(poly)
        fcy = sum(vertices[i][1] for i in poly) / len(poly)
        fcz = sum(vertices[i][2] for i in poly) / len(poly)

        # Ensure normal points outward from hull center
        if (nx * (fcx - cx) + ny * (fcy - cy) + nz * (fcz - cz)) < 0:
            nx, ny, nz = -nx, -ny, -nz

        faces.append((nx, ny, nz, p0[0], p0[1], p0[2]))

        n = len(poly)
        for i in range(n):
            a, b = poly[i], poly[(i + 1) % n]
            key = (min(a, b), max(a, b))
            edge_map.setdefault(key, []).append(f_idx)

    edges: List[Tuple[int, int, int, int]] = []
    for (a, b), flist in edge_map.items():
        f0 = flist[0]
        f1 = flist[1] if len(flist) > 1 else flist[0]
        edges.append((a, b, f0, f1))

    if extra_edges:
        for a, b, f_idx in extra_edges:
            edges.append((a, b, f_idx, f_idx))

    max_r = max(math.sqrt(v[0] ** 2 + v[1] ** 2 + v[2] ** 2) for v in vertices)
    return ShipBlueprint(
        id_code=id_code,
        name=name,
        role=role,
        vertices=vertices,
        edges=edges,
        faces=faces,
        max_speed=max_speed,
        turn_rate=turn_rate,
        energy=energy,
        laser_power=laser_power,
        missiles=missiles,
        bounty=bounty,
        scoopable=scoopable,
        size_radius=max_r,
        gun_vertex=gun_vertex,
    )


def _create_blueprints() -> Dict[str, ShipBlueprint]:
    bp: Dict[str, ShipBlueprint] = {}

    # 1. CORIOLIS SPACE STATION (Authentic BBC cuboctahedron + docking slot on front +Z face)
    s = 160.0
    cor_verts = [
        # 0..3: Front square (+Z face where docking slot lives)
        (-s,  0.0,  s), (0.0,  s,  s), ( s,  0.0,  s), (0.0, -s,  s),
        # 4..7: Back square (-Z face)
        (-s,  0.0, -s), (0.0,  s, -s), ( s,  0.0, -s), (0.0, -s, -s),
        # 8..11: Middle ring (Z = 0)
        (-s,  s,  0.0), ( s,  s,  0.0), ( s, -s,  0.0), (-s, -s,  0.0),
        # 12..15: Docking slot rectangle on Front face (+Z = s)
        (-36.0, -12.0, s), (-36.0,  12.0, s), ( 36.0,  12.0, s), ( 36.0, -12.0, s),
    ]
    cor_polys = [
        [0, 1, 2, 3],      # Face 0: Front (+Z) with docking slot
        [4, 7, 6, 5],      # Face 1: Back (-Z)
        [1, 9, 5, 8],      # Top (+Y)
        [3, 11, 7, 10],    # Bottom (-Y)
        [2, 10, 6, 9],     # Right (+X)
        [0, 8, 4, 11],     # Left (-X)
        # 8 Triangular bevels
        [0, 8, 1], [1, 9, 2], [2, 10, 3], [3, 11, 0],
        [4, 5, 8], [5, 6, 9], [6, 7, 10], [7, 4, 11],
    ]
    cor_extra = [
        (12, 13, 0), (13, 14, 0), (14, 15, 0), (15, 12, 0),  # Docking bay slot on face 0
    ]
    bp["CORIOLIS"] = _build_convex_hull_blueprint(
        "CORIOLIS", "Coriolis Station", "station",
        cor_verts, cor_polys, cor_extra,
        max_speed=0.0, turn_rate=0.4, energy=255, laser_power=0, missiles=0, bounty=0
    )

    # 2. DODO SPACE STATION (Disc-exclusive Dodecahedron station)
    d = 155.0
    dodo_verts = [
        (-70, -70,  130), ( 70, -70,  130), ( 70,  70,  130), (-70,  70,  130),
        (-130, -110, 40), (  0, -155,  40), (130, -110,  40), (155,   0,  40),
        (130,  110,  40), (  0,  155,  40), (-130, 110,  40), (-155,  0,  40),
        (-130, -110, -40),(  0, -155, -40), (130, -110, -40), (155,   0, -40),
        (130,  110, -40), (  0,  155, -40), (-130, 110, -40), (-155,  0, -40),
        (-70, -70, -130), ( 70, -70, -130), ( 70,  70, -130), (-70,  70, -130),
        # 24..27: Docking slot on face 0 (+Z)
        (-36, -12, 130), (-36, 12, 130), (36, 12, 130), (36, -12, 130),
    ]
    dodo_polys = [
        [0, 1, 2, 3],           # Face 0: Front (+Z) with slot
        [20, 23, 22, 21],       # Back (-Z)
        [0, 4, 5, 6, 1],
        [1, 6, 7, 8, 2],
        [2, 8, 9, 10, 3],
        [3, 10, 11, 4, 0],
        [4, 12, 13, 5],
        [5, 13, 14, 6],
        [6, 14, 15, 7],
        [7, 15, 16, 8],
        [8, 16, 17, 9],
        [9, 17, 18, 10],
        [10, 18, 19, 11],
        [11, 19, 12, 4],
        [20, 21, 14, 13, 12],
        [21, 22, 16, 15, 14],
        [22, 23, 18, 17, 16],
        [23, 20, 12, 19, 18],
    ]
    dodo_extra = [(24, 25, 0), (25, 26, 0), (26, 27, 0), (27, 24, 0)]
    bp["DODO"] = _build_convex_hull_blueprint(
        "DODO", "Dodo Station", "station",
        dodo_verts, dodo_polys, dodo_extra,
        max_speed=0.0, turn_rate=0.45, energy=255, laser_power=0, missiles=0, bounty=0
    )

    # 3. COBRA MK III (Authentic 1984 Acornsoft coordinates scaled for world units)
    cobra3_verts = [
        (  32,   0,  76), ( -32,   0,  76), (   0,  26,  24), (-120,  -3,  -8),
        ( 120,  -3,  -8), ( -88,  16, -40), (  88,  16, -40), (-128,  -8, -40),
        ( 128,  -8, -40), (   0,  26, -40), ( -32, -24, -40), (  32, -24, -40),
        ( -36,   8, -40), (  -8,  12, -40), (   8,  12, -40), (  36,   8, -40),
        (  36, -12, -40), (   8, -16, -40), (  -8, -16, -40), ( -36, -12, -40),
        (   0,   0,  76), (   0,   0,  92),  # 20..21 Front laser barrel
    ]
    cobra3_polys = [
        [0, 2, 1],          # 0: Nose upper deck
        [0, 4, 6, 2],       # 1: Right upper hull
        [1, 2, 5, 3],       # 2: Left upper hull
        [2, 6, 9, 5],       # 3: Rear upper canopy deck
        [4, 8, 6],          # 4: Right wingtip upper
        [3, 5, 7],          # 5: Left wingtip upper
        [0, 1, 10, 11],     # 6: Belly center
        [0, 11, 8, 4],      # 7: Right lower hull
        [1, 3, 7, 10],      # 8: Left lower hull
        [5, 9, 6, 8, 11, 10, 7],  # 9: Aft transom plate
    ]
    cobra3_extra = [
        (20, 21, -1),  # Laser gun barrel
        (12, 13, 9), (13, 18, 9), (18, 19, 9), (19, 12, 9),  # Left engine exhaust
        (14, 15, 9), (15, 16, 9), (16, 17, 9), (17, 14, 9),  # Right engine exhaust
    ]
    bp["COBRA_MK3"] = _build_convex_hull_blueprint(
        "COBRA_MK3", "Cobra Mk III", "trader",
        cobra3_verts, cobra3_polys, cobra3_extra,
        max_speed=28.0, turn_rate=1.0, energy=150, laser_power=2, missiles=3, bounty=200, gun_vertex=21
    )

    # 4. COBRA MK I
    cobra1_verts = [
        ( 24,  0,  64), (-24,  0,  64), (  0, 20,  16), (-90,  0,  -8),
        ( 90,  0,  -8), (-70, 14, -36), ( 70, 14, -36), (-96, -8, -36),
        ( 96, -8, -36), (  0, 20, -36), (-24,-18, -36), ( 24,-18, -36),
        (  0,  0,  64), (  0,  0,  78),
    ]
    cobra1_polys = [
        [0, 2, 1], [0, 4, 6, 2], [1, 2, 5, 3], [2, 6, 9, 5],
        [4, 8, 6], [3, 5, 7], [0, 1, 10, 11], [0, 11, 8, 4],
        [1, 3, 7, 10], [5, 9, 6, 8, 11, 10, 7],
    ]
    bp["COBRA_MK1"] = _build_convex_hull_blueprint(
        "COBRA_MK1", "Cobra Mk I", "pirate",
        cobra1_verts, cobra1_polys, [(12, 13, -1)],
        max_speed=26.0, turn_rate=0.95, energy=95, laser_power=1, missiles=1, bounty=100, gun_vertex=13
    )

    # 5. VIPER (GalCop Police Cruiser)
    viper_verts = [
        (  0,  0,  72), (  0, 16,  24), (  0,-16,  24),
        (-48,  0, -40), ( 48,  0, -40), (-24, 18, -40),
        ( 24, 18, -40), (-24,-18, -40), ( 24,-18, -40),
        (  0,  0,  88),
    ]
    viper_polys = [
        [0, 5, 1], [0, 1, 6], [1, 5, 6],
        [0, 2, 7], [0, 8, 2], [2, 8, 7],
        [0, 3, 5], [0, 7, 3], [0, 6, 4], [0, 4, 8],
        [3, 7, 8, 4, 6, 5],
    ]
    bp["VIPER"] = _build_convex_hull_blueprint(
        "VIPER", "Viper", "cop",
        viper_verts, viper_polys, [(0, 9, -1)],
        max_speed=32.0, turn_rate=1.25, energy=120, laser_power=3, missiles=1, bounty=0, gun_vertex=9
    )

    # 6. PYTHON (Heavy Freighter / Pirate)
    python_verts = [
        (  0,   0, 112), (  0,  32,  32), (  0, -32,  32),
        (-64,   0,   0), ( 64,   0,   0), (  0,  36, -48),
        (  0, -36, -48), (-48,  18, -88), ( 48,  18, -88),
        (-48, -18, -88), ( 48, -18, -88), (  0,   0, 128),
    ]
    python_polys = [
        [0, 3, 1], [0, 1, 4], [0, 2, 3], [0, 4, 2],
        [1, 3, 7, 5], [1, 5, 8, 4], [2, 6, 9, 3], [2, 4, 10, 6],
        [3, 9, 7], [4, 8, 10], [5, 7, 9, 6, 10, 8],
    ]
    bp["PYTHON"] = _build_convex_hull_blueprint(
        "PYTHON", "Python", "trader",
        python_verts, python_polys, [(0, 11, -1)],
        max_speed=20.0, turn_rate=0.65, energy=200, laser_power=2, missiles=2, bounty=300, gun_vertex=11
    )

    # 7. BOA CLASS CRUISER (Disc-exclusive)
    boa_verts = [
        (  0,   0, 124), (  0,  28,  40), (  0, -24,  40),
        (-56,  -8, -20), ( 56,  -8, -20), (-42,  26, -76),
        ( 42,  26, -76), (-56, -20, -76), ( 56, -20, -76),
        (  0,  34, -76), (  0,   0, 140),
    ]
    boa_polys = [
        [0, 3, 1], [0, 1, 4], [0, 2, 3], [0, 4, 2],
        [1, 3, 5], [1, 6, 4], [1, 5, 9, 6],
        [2, 7, 8], [2, 3, 7], [2, 8, 4],
        [3, 5, 7], [4, 8, 6], [5, 7, 8, 6, 9],
    ]
    bp["BOA"] = _build_convex_hull_blueprint(
        "BOA", "Boa", "trader",
        boa_verts, boa_polys, [(0, 10, -1)],
        max_speed=24.0, turn_rate=0.75, energy=220, laser_power=2, missiles=3, bounty=350, gun_vertex=10
    )

    # 8. ANACONDA (Disc-exclusive Giant Freighter)
    ana_verts = [
        (  0,   0, 140), (-24,  20,  60), ( 24,  20,  60),
        ( 24, -20,  60), (-24, -20,  60), (-52,  34, -85),
        ( 52,  34, -85), ( 52, -34, -85), (-52, -34, -85),
        (  0,   0, 158),
    ]
    ana_polys = [
        [0, 2, 1], [0, 3, 2], [0, 4, 3], [0, 1, 4],
        [1, 2, 6, 5], [2, 3, 7, 6], [3, 4, 8, 7], [4, 1, 5, 8],
        [5, 6, 7, 8],
    ]
    bp["ANACONDA"] = _build_convex_hull_blueprint(
        "ANACONDA", "Anaconda", "trader",
        ana_verts, ana_polys, [(0, 9, -1)],
        max_speed=14.0, turn_rate=0.45, energy=250, laser_power=3, missiles=4, bounty=500, gun_vertex=9
    )

    # 9. FER-DE-LANCE (Bounty Hunter Cruiser)
    fdl_verts = [
        (  0,   0,  96), (-42,  -4, -12), ( 42,  -4, -12),
        (  0,  22, -20), (  0, -16, -20), (-28,  12, -56),
        ( 28,  12, -56), (-20, -16, -56), ( 20, -16, -56),
        (  0,   0, 114),
    ]
    fdl_polys = [
        [0, 3, 1], [0, 2, 3], [0, 1, 4], [0, 4, 2],
        [3, 5, 1], [3, 2, 6], [3, 6, 5],
        [4, 1, 7], [4, 8, 2], [4, 7, 8],
        [1, 5, 7], [2, 8, 6], [5, 6, 8, 7],
    ]
    bp["FER_DE_LANCE"] = _build_convex_hull_blueprint(
        "FER_DE_LANCE", "Fer-de-Lance", "bounty_hunter",
        fdl_verts, fdl_polys, [(0, 9, -1)],
        max_speed=30.0, turn_rate=1.1, energy=160, laser_power=3, missiles=2, bounty=400, gun_vertex=9
    )

    # 10. ASP MK II (Disc-exclusive Military/Pirate)
    asp_verts = [
        (  0,   4,  76), (-36,   0,  36), ( 36,   0,  36),
        (-76,  -4, -16), ( 76,  -4, -16), (  0,  22,  -8),
        (  0, -18,  -8), (-44,  10, -44), ( 44,  10, -44),
        (-44, -10, -44), ( 44, -10, -44), (  0,   4,  92),
    ]
    asp_polys = [
        [0, 5, 1], [0, 2, 5], [1, 5, 7, 3], [2, 4, 8, 5], [5, 8, 7],
        [0, 1, 6], [0, 6, 2], [1, 3, 9, 6], [2, 6, 10, 4], [6, 9, 10],
        [3, 7, 9], [4, 10, 8], [7, 8, 10, 9],
    ]
    bp["ASP_MK2"] = _build_convex_hull_blueprint(
        "ASP_MK2", "Asp Mk II", "pirate",
        asp_verts, asp_polys, [(0, 11, -1)],
        max_speed=32.0, turn_rate=1.2, energy=150, laser_power=3, missiles=1, bounty=350, gun_vertex=11
    )

    # 11. SIDEWINDER (Fast Scout Fighter)
    side_verts = [
        (-28,  0,  36), ( 28,  0,  36), (  0, 14,   0), (  0,-14,   0),
        (-64,  6, -28), ( 64,  6, -28), (-64, -6, -28), ( 64, -6, -28),
        (  0,  0,  36), (  0,  0,  52),
    ]
    side_polys = [
        [0, 1, 2], [0, 2, 4], [1, 5, 2], [2, 5, 4],
        [0, 3, 1], [0, 6, 3], [1, 3, 7], [3, 6, 7],
        [0, 4, 6], [1, 7, 5], [4, 5, 7, 6],
    ]
    bp["SIDEWINDER"] = _build_convex_hull_blueprint(
        "SIDEWINDER", "Sidewinder", "pirate",
        side_verts, side_polys, [(8, 9, -1)],
        max_speed=31.0, turn_rate=1.35, energy=70, laser_power=1, missiles=0, bounty=70, gun_vertex=9
    )

    # 12. MAMBA (Pirate Interceptor)
    mamba_verts = [
        (  0,  0,  68), (-28,  0,  44), ( 28,  0,  44),
        (  0, 16,  -8), (  0,-12,  -8), (-68, -4, -36),
        ( 68, -4, -36), (-32, 14, -36), ( 32, 14, -36),
        (  0,  0,  84),
    ]
    mamba_polys = [
        [0, 3, 1], [0, 2, 3], [1, 3, 7, 5], [2, 6, 8, 3], [3, 8, 7],
        [0, 1, 4], [0, 4, 2], [1, 5, 4], [2, 4, 6],
        [5, 7, 8, 6, 4],
    ]
    bp["MAMBA"] = _build_convex_hull_blueprint(
        "MAMBA", "Mamba", "pirate",
        mamba_verts, mamba_polys, [(0, 9, -1)],
        max_speed=30.0, turn_rate=1.25, energy=90, laser_power=2, missiles=2, bounty=150, gun_vertex=9
    )

    # 13. KRAIT (Pirate Assault Craft)
    krait_verts = [
        (  0,   0,  72), (  0,  18,  12), (  0, -18,  12),
        (-76,   0, -16), ( 76,   0, -16), (  0,  18, -44),
        (  0, -18, -44), (-76,   0,  40), ( 76,   0,  40),
        (  0,   0,  88),
    ]
    krait_polys = [
        [0, 3, 1], [0, 1, 4], [0, 2, 3], [0, 4, 2],
        [1, 3, 5], [1, 5, 4], [2, 6, 3], [2, 4, 6],
        [3, 6, 5], [4, 5, 6],
    ]
    bp["KRAIT"] = _build_convex_hull_blueprint(
        "KRAIT", "Krait", "pirate",
        krait_verts, krait_polys, [(0, 9, -1), (3, 7, -1), (4, 8, -1)],
        max_speed=29.0, turn_rate=1.3, energy=85, laser_power=2, missiles=0, bounty=120, gun_vertex=9
    )

    # 14. ADDER (Light Smuggler)
    adder_verts = [
        (-18,  0,  48), ( 18,  0,  48), (-36,  8,   0), ( 36,  8,   0),
        (-36, -8,   0), ( 36, -8,   0), (-28, 12, -36), ( 28, 12, -36),
        (-28,-12, -36), ( 28,-12, -36), (  0,  0,  48), (  0,  0,  62),
    ]
    adder_polys = [
        [0, 1, 3, 2], [2, 3, 7, 6],
        [0, 4, 5, 1], [4, 8, 9, 5],
        [0, 2, 4], [2, 6, 8, 4],
        [1, 5, 3], [3, 5, 9, 7],
        [6, 7, 9, 8],
    ]
    bp["ADDER"] = _build_convex_hull_blueprint(
        "ADDER", "Adder", "pirate",
        adder_verts, adder_polys, [(10, 11, -1)],
        max_speed=25.0, turn_rate=1.15, energy=75, laser_power=1, missiles=1, bounty=60, gun_vertex=11
    )

    # 15. GECKO (Fast Pirate Fighter)
    gecko_verts = [
        (-16,  2,  46), ( 16,  2,  46), (  0, 14,   8), (  0,-12,   8),
        (-56,  4, -26), ( 56,  4, -26), (-32,-12, -26), ( 32,-12, -26),
        (  0,  2,  46), (  0,  2,  60),
    ]
    gecko_polys = [
        [0, 1, 2], [0, 2, 4], [1, 5, 2], [2, 5, 4],
        [0, 3, 1], [0, 6, 3], [1, 3, 7], [3, 6, 7],
        [0, 4, 6], [1, 7, 5], [4, 5, 7, 6],
    ]
    bp["GECKO"] = _build_convex_hull_blueprint(
        "GECKO", "Gecko", "pirate",
        gecko_verts, gecko_polys, [(8, 9, -1)],
        max_speed=30.0, turn_rate=1.35, energy=70, laser_power=1, missiles=1, bounty=85, gun_vertex=9
    )

    # 16. MORAY STAR BOAT (Disc-exclusive)
    moray_verts = [
        (  0,  0,  64), (-28,  0,  40), ( 28,  0,  40),
        (  0, 22,  -4), (  0,-16,  -4), (-64,  0, -28),
        ( 64,  0, -28), (-28, 12, -44), ( 28, 12, -44),
        (  0,-14, -44), (  0,  0,  80),
    ]
    moray_polys = [
        [0, 3, 1], [0, 2, 3], [1, 3, 5], [2, 6, 3], [3, 7, 5], [3, 6, 8], [3, 8, 7],
        [0, 1, 4], [0, 4, 2], [1, 5, 4], [2, 4, 6], [4, 5, 9], [4, 9, 6],
        [5, 7, 8, 6, 9],
    ]
    bp["MORAY"] = _build_convex_hull_blueprint(
        "MORAY", "Moray Star Boat", "pirate",
        moray_verts, moray_polys, [(0, 10, -1)],
        max_speed=26.0, turn_rate=1.05, energy=110, laser_power=2, missiles=1, bounty=125, gun_vertex=10
    )

    # 17. WORM (Disc-exclusive Landing Craft)
    worm_verts = [
        (  0, -6,  38), (-18, -6,  14), ( 18, -6,  14),
        (  0, 12,   4), (-22, -6, -24), ( 22, -6, -24),
        (  0, 10, -24),
    ]
    worm_polys = [
        [0, 3, 1], [0, 2, 3], [1, 3, 6, 4], [2, 5, 6, 3],
        [0, 1, 4, 5, 2], [4, 6, 5],
    ]
    bp["WORM"] = _build_convex_hull_blueprint(
        "WORM", "Worm", "pirate",
        worm_verts, worm_polys,
        max_speed=22.0, turn_rate=1.1, energy=50, laser_power=1, missiles=0, bounty=50, gun_vertex=0
    )

    # 18. WOLF MK II (Disc-exclusive Heavy Fighter)
    wolf_verts = [
        (  0,  0,  76), (-26,  6,  20), ( 26,  6,  20),
        (  0, 20,  -8), (  0,-16,   0), (-68, -4, -36),
        ( 68, -4, -36), (-28, 16, -40), ( 28, 16, -40),
        (  0,  0,  94),
    ]
    wolf_polys = [
        [0, 2, 1], [1, 2, 3], [1, 3, 7, 5], [2, 6, 8, 3], [3, 8, 7],
        [0, 1, 4], [0, 4, 2], [1, 5, 4], [2, 4, 6],
        [5, 7, 8, 6, 4],
    ]
    bp["WOLF_MK2"] = _build_convex_hull_blueprint(
        "WOLF_MK2", "Wolf Mk II", "pirate",
        wolf_verts, wolf_polys, [(0, 9, -1)],
        max_speed=31.0, turn_rate=1.25, energy=140, laser_power=2, missiles=3, bounty=250, gun_vertex=9
    )

    # 19. CONSTRICTOR (Disc Mission 1 Experimental Stealth Ship)
    con_verts = [
        (  0,   0,  84), (-22,   8,  28), ( 22,   8,  28),
        (  0,  22, -16), (-64,  -6, -44), ( 64,  -6, -44),
        (-28,  14, -44), ( 28,  14, -44), (  0, -18, -44),
        (  0,   0, 102),
    ]
    con_polys = [
        [0, 2, 1], [1, 2, 3], [1, 3, 6, 4], [2, 5, 7, 3], [3, 7, 6],
        [0, 1, 4, 8], [0, 8, 5, 2],
        [4, 6, 7, 5, 8],
    ]
    bp["CONSTRICTOR"] = _build_convex_hull_blueprint(
        "CONSTRICTOR", "Constrictor", "boss",
        con_verts, con_polys, [(0, 9, -1)],
        max_speed=35.0, turn_rate=1.45, energy=255, laser_power=4, missiles=4, bounty=2500, gun_vertex=9
    )

    # 20. COUGAR (Disc Rare Ship)
    cougar_verts = [
        (  0,  0,  70), (-56,  0, -10), ( 56,  0, -10),
        (  0, 20, -28), (  0,-18, -28), (-40, 10, -40),
        ( 40, 10, -40), (-40,-10, -40), ( 40,-10, -40),
        (  0,  0,  88),
    ]
    cougar_polys = [
        [0, 3, 1], [0, 2, 3], [1, 3, 5], [2, 6, 3], [3, 6, 5],
        [0, 1, 4], [0, 4, 2], [1, 7, 4], [2, 4, 8], [4, 7, 8],
        [1, 5, 7], [2, 8, 6], [5, 6, 8, 7],
    ]
    bp["COUGAR"] = _build_convex_hull_blueprint(
        "COUGAR", "Cougar", "boss",
        cougar_verts, cougar_polys, [(0, 9, -1)],
        max_speed=34.0, turn_rate=1.35, energy=240, laser_power=4, missiles=4, bounty=1500, gun_vertex=9
    )

    # 21. THARGOID INVASION SHIP (Authentic octagonal alien saucer)
    tharg_verts = []
    for i in range(8):
        ang = (i + 0.5) * (math.pi / 4.0)
        tharg_verts.append((95.0 * math.cos(ang), 14.0, 95.0 * math.sin(ang)))
    for i in range(8):
        ang = (i + 0.5) * (math.pi / 4.0)
        tharg_verts.append((115.0 * math.cos(ang), -10.0, 115.0 * math.sin(ang)))
    tharg_verts.append((0.0, 34.0, 0.0))   # 16: Top dome peak
    tharg_verts.append((0.0, -24.0, 0.0))  # 17: Bottom hull peak

    tharg_polys = [
        list(range(0, 8)),           # Upper octagon
        list(range(15, 7, -1)),      # Lower octagon
    ]
    for i in range(8):
        ni = (i + 1) % 8
        tharg_polys.append([i, i + 8, ni + 8, ni])
        tharg_polys.append([16, ni, i])
        tharg_polys.append([17, i + 8, ni + 8])

    bp["THARGOID"] = _build_convex_hull_blueprint(
        "THARGOID", "Thargoid", "thargoid",
        tharg_verts, tharg_polys,
        max_speed=33.0, turn_rate=1.35, energy=240, laser_power=3, missiles=0, bounty=500, gun_vertex=2
    )

    # 22. THARGON DRONE (Scoopable as Alien Items!)
    thargon_verts = [
        (  0,  0,  28), (-24,  0, -16), ( 24,  0, -16),
        (  0, 12,  -6), (  0,-12,  -6),
    ]
    thargon_polys = [
        [0, 3, 1], [0, 2, 3], [0, 1, 4], [0, 4, 2],
        [1, 3, 2], [1, 2, 4],
    ]
    bp["THARGON"] = _build_convex_hull_blueprint(
        "THARGON", "Thargon", "thargon",
        thargon_verts, thargon_polys,
        max_speed=31.0, turn_rate=1.5, energy=45, laser_power=1, missiles=0, bounty=50, scoopable=True, gun_vertex=0
    )

    # 23. ORBIT SHUTTLE & TRANSPORTER
    shuttle_verts = [
        (  0,  0,  44), (-18, 14, -24), ( 18, 14, -24),
        ( 18,-14, -24), (-18,-14, -24),
    ]
    shuttle_polys = [
        [0, 2, 1], [0, 3, 2], [0, 4, 3], [0, 1, 4], [1, 2, 3, 4],
    ]
    bp["SHUTTLE"] = _build_convex_hull_blueprint(
        "SHUTTLE", "Orbit Shuttle", "shuttle",
        shuttle_verts, shuttle_polys,
        max_speed=16.0, turn_rate=0.7, energy=60, laser_power=0, missiles=0, bounty=0
    )

    trans_verts = [
        (-16,  8,  36), ( 16,  8,  36), ( 16, -8,  36), (-16, -8,  36),
        (-28, 12, -28), ( 28, 12, -28), ( 28,-12, -28), (-28,-12, -28),
    ]
    trans_polys = [
        [0, 1, 2, 3], [4, 7, 6, 5],
        [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0],
    ]
    bp["TRANSPORTER"] = _build_convex_hull_blueprint(
        "TRANSPORTER", "Transporter", "shuttle",
        trans_verts, trans_polys,
        max_speed=18.0, turn_rate=0.75, energy=65, laser_power=0, missiles=0, bounty=0
    )

    # 24. MISSILE
    mis_verts = [
        ( 0,  0,  26), (-6,  6, -16), ( 6,  6, -16),
        ( 6, -6, -16), (-6, -6, -16),
    ]
    mis_polys = [
        [0, 2, 1], [0, 3, 2], [0, 4, 3], [0, 1, 4], [1, 2, 3, 4],
    ]
    bp["MISSILE"] = _build_convex_hull_blueprint(
        "MISSILE", "Missile", "missile",
        mis_verts, mis_polys,
        max_speed=44.0, turn_rate=2.2, energy=15, laser_power=0, missiles=0, bounty=0
    )

    # 25. ASTEROID, BOULDER & SPLINTER
    ast_verts = [
        (  0,  58,  18), ( 48,  32,  36), ( 56, -16,  24),
        ( 16, -54,  38), (-44, -36,  28), (-56,  18,  26),
        ( 22,  46, -38), ( 52,  -8, -36), (  8, -48, -42),
        (-46, -22, -38), (-34,  38, -36),
    ]
    ast_polys = [
        [0, 1, 2, 3, 4, 5],
        [6, 10, 9, 8, 7],
        [0, 6, 1], [1, 6, 7, 2], [2, 7, 8, 3],
        [3, 8, 9, 4], [4, 9, 10, 5], [5, 10, 6, 0],
    ]
    bp["ASTEROID"] = _build_convex_hull_blueprint(
        "ASTEROID", "Asteroid", "asteroid",
        ast_verts, ast_polys,
        max_speed=4.0, turn_rate=0.3, energy=90, laser_power=0, missiles=0, bounty=5
    )

    boulder_verts = [(x * 0.55, y * 0.55, z * 0.55) for (x, y, z) in ast_verts]
    bp["BOULDER"] = _build_convex_hull_blueprint(
        "BOULDER", "Boulder", "asteroid",
        boulder_verts, ast_polys,
        max_speed=8.0, turn_rate=0.5, energy=40, laser_power=0, missiles=0, bounty=5, scoopable=True
    )

    splinter_verts = [
        ( 0, 14,  0), (-10, -8,  8), ( 10, -8,  8), ( 0, -6, -12),
    ]
    splinter_polys = [
        [0, 1, 2], [0, 2, 3], [0, 3, 1], [1, 3, 2],
    ]
    bp["SPLINTER"] = _build_convex_hull_blueprint(
        "SPLINTER", "Splinter", "cargo",
        splinter_verts, splinter_polys,
        max_speed=10.0, turn_rate=0.6, energy=15, laser_power=0, missiles=0, bounty=0, scoopable=True
    )

    # 26. CARGO CANISTER, ALLOY PLATE & ESCAPE CAPSULE
    can_verts = []
    for z in (16.0, -16.0):
        for i in range(6):
            ang = i * (math.pi / 3.0)
            can_verts.append((10.0 * math.cos(ang), 10.0 * math.sin(ang), z))
    can_polys = [
        [0, 1, 2, 3, 4, 5],
        [11, 10, 9, 8, 7, 6],
    ]
    for i in range(6):
        ni = (i + 1) % 6
        can_polys.append([i, i + 6, ni + 6, ni])
    bp["CARGO"] = _build_convex_hull_blueprint(
        "CARGO", "Cargo Canister", "cargo",
        can_verts, can_polys,
        max_speed=6.0, turn_rate=0.4, energy=20, laser_power=0, missiles=0, bounty=0, scoopable=True
    )

    plate_verts = [
        (-12,  8,  2), ( 12,  8,  2), ( 14, -8, -2), (-10, -8, -2),
        (-12,  8, -2), ( 12,  8, -2),
    ]
    plate_polys = [
        [0, 1, 2, 3], [3, 2, 5, 4], [0, 4, 5, 1], [0, 3, 4], [1, 5, 2],
    ]
    bp["PLATE"] = _build_convex_hull_blueprint(
        "PLATE", "Alloy Plate", "cargo",
        plate_verts, plate_polys,
        max_speed=8.0, turn_rate=0.7, energy=15, laser_power=0, missiles=0, bounty=0, scoopable=True
    )

    esc_verts = [
        (  0,  0,  18), (-10,  8, -10), ( 10,  8, -10), (  0,-10, -10),
    ]
    esc_polys = [
        [0, 2, 1], [0, 3, 2], [0, 1, 3], [1, 2, 3],
    ]
    bp["ESCAPE_POD"] = _build_convex_hull_blueprint(
        "ESCAPE_POD", "Escape Capsule", "cargo",
        esc_verts, esc_polys,
        max_speed=10.0, turn_rate=0.5, energy=25, laser_power=0, missiles=0, bounty=0, scoopable=True
    )

    return bp


SHIP_BLUEPRINTS: Dict[str, ShipBlueprint] = _create_blueprints()

# Parade order for the classic 1984 Title Screen rotating ship showcase
TITLE_PARADE_SHIPS: List[str] = [
    "COBRA_MK3",
    "CORIOLIS",
    "VIPER",
    "PYTHON",
    "BOA",
    "FER_DE_LANCE",
    "ASP_MK2",
    "THARGOID",
    "ANACONDA",
    "MAMBA",
    "KRAIT",
    "SIDEWINDER",
    "ADDER",
    "GECKO",
    "MORAY",
    "CONSTRICTOR",
    "COUGAR",
    "DODO",
]
