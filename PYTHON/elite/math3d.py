"""
3D Vector & Matrix Math, Perspective Projection, and Hidden-Line Removal (LL9 / BACKFACE).

Implements the 3D coordinate system of BBC Model B Elite:
- Viewer space: +X is right, +Y is up, +Z is forward into the screen.
- Each ship has an orthonormal 3x3 orientation basis:
  - sidev (right vector, X)
  - roofv (up vector, Y)
  - nosev (forward vector, Z)
- Player roll rotates viewer space around Z; player pitch rotates around X.
- Hidden-line removal (BACKFACE): for a convex ship hull, face i with outward
  normal N_i and reference point P_i is visible from the viewer (at origin) if
  and only if dot(P_world, N_world) < 0. An edge shared by face A and face B
  is drawn if face A is visible OR face B is visible (or if it is an
  unconditional detail edge with face index -1).
"""

from __future__ import annotations
from dataclasses import dataclass, field
import math
from typing import List, Tuple

from .ships_data import ShipBlueprint

Vec3 = Tuple[float, float, float]


def vec_add(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def vec_sub(a: Vec3, b: Vec3) -> Vec3:
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vec_scale(a: Vec3, s: float) -> Vec3:
    return (a[0] * s, a[1] * s, a[2] * s)


def vec_dot(a: Vec3, b: Vec3) -> float:
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def vec_cross(a: Vec3, b: Vec3) -> Vec3:
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def vec_length(a: Vec3) -> float:
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def vec_normalize(a: Vec3) -> Vec3:
    length = vec_length(a)
    if length < 1e-9:
        return (0.0, 0.0, 1.0)
    return (a[0] / length, a[1] / length, a[2] / length)


@dataclass
class Orientation:
    """
    Orthonormal 3x3 orientation basis matching BBC Elite's INWK orientation vectors:
    - sidev: local X axis (right)
    - roofv: local Y axis (up)
    - nosev: local Z axis (forward nose direction)
    """
    sidev: Vec3 = (1.0, 0.0, 0.0)
    roofv: Vec3 = (0.0, 1.0, 0.0)
    nosev: Vec3 = (0.0, 0.0, 1.0)

    def tidy(self) -> None:
        """Orthonormalise orientation vectors (BBC Elite TIDY routine)."""
        self.nosev = vec_normalize(self.nosev)
        # Make roofv orthogonal to nosev
        dot_rn = vec_dot(self.roofv, self.nosev)
        rx = self.roofv[0] - dot_rn * self.nosev[0]
        ry = self.roofv[1] - dot_rn * self.nosev[1]
        rz = self.roofv[2] - dot_rn * self.nosev[2]
        self.roofv = vec_normalize((rx, ry, rz))
        # sidev = roofv x nosev (or right-handed X = Y x Z)
        self.sidev = vec_normalize(vec_cross(self.roofv, self.nosev))

    def rotate_local(self, pitch: float, roll: float, yaw: float = 0.0) -> None:
        """Rotate orientation in its own local frame (MVS4)."""
        if abs(roll) > 1e-7:
            c, s = math.cos(roll), math.sin(roll)
            new_side = (
                self.sidev[0] * c + self.roofv[0] * s,
                self.sidev[1] * c + self.roofv[1] * s,
                self.sidev[2] * c + self.roofv[2] * s,
            )
            new_roof = (
                self.roofv[0] * c - self.sidev[0] * s,
                self.roofv[1] * c - self.sidev[1] * s,
                self.roofv[2] * c - self.sidev[2] * s,
            )
            self.sidev, self.roofv = new_side, new_roof

        if abs(pitch) > 1e-7:
            c, s = math.cos(pitch), math.sin(pitch)
            new_nose = (
                self.nosev[0] * c + self.roofv[0] * s,
                self.nosev[1] * c + self.roofv[1] * s,
                self.nosev[2] * c + self.roofv[2] * s,
            )
            new_roof = (
                self.roofv[0] * c - self.nosev[0] * s,
                self.roofv[1] * c - self.nosev[1] * s,
                self.roofv[2] * c - self.nosev[2] * s,
            )
            self.nosev, self.roofv = new_nose, new_roof

        if abs(yaw) > 1e-7:
            c, s = math.cos(yaw), math.sin(yaw)
            new_nose = (
                self.nosev[0] * c + self.sidev[0] * s,
                self.nosev[1] * c + self.sidev[1] * s,
                self.nosev[2] * c + self.sidev[2] * s,
            )
            new_side = (
                self.sidev[0] * c - self.nosev[0] * s,
                self.sidev[1] * c - self.nosev[1] * s,
                self.sidev[2] * c - self.nosev[2] * s,
            )
            self.nosev, self.sidev = new_nose, new_side

        self.tidy()

    def local_to_world(self, v: Vec3) -> Vec3:
        """Transform a vector from ship-local coordinates to viewer/world space."""
        return (
            v[0] * self.sidev[0] + v[1] * self.roofv[0] + v[2] * self.nosev[0],
            v[0] * self.sidev[1] + v[1] * self.roofv[1] + v[2] * self.nosev[1],
            v[0] * self.sidev[2] + v[1] * self.roofv[2] + v[2] * self.nosev[2],
        )

    def world_to_local(self, v: Vec3) -> Vec3:
        """Transform a vector from viewer/world space to ship-local coordinates."""
        return (
            vec_dot(v, self.sidev),
            vec_dot(v, self.roofv),
            vec_dot(v, self.nosev),
        )


def rotate_point_by_player(pos: Vec3, roll: float, pitch: float) -> Vec3:
    """
    Apply player's roll and pitch delta to a world-space point (MVEIT).
    In BBC Elite, the player sits at the origin (0, 0, 0) looking down +Z,
    and rolling/pitching the Cobra rotates the universe around the player.
    """
    x, y, z = pos
    if abs(roll) > 1e-7:
        cr, sr = math.cos(roll), math.sin(roll)
        x, y = x * cr - y * sr, x * sr + y * cr
    if abs(pitch) > 1e-7:
        cp, sp = math.cos(pitch), math.sin(pitch)
        y, z = y * cp - z * sp, y * sp + z * cp
    return (x, y, z)


def transform_for_view(pos: Vec3, orient: Orientation, view_dir: str) -> Tuple[Vec3, Orientation]:
    """
    Transform a world-space position and orientation for Front, Rear, Left, or Right views.
    - FRONT: ( x,  y,  z)
    - REAR:  (-x,  y, -z)
    - LEFT:  ( z,  y, -x)
    - RIGHT: (-z,  y,  x)
    """
    if view_dir == "FRONT":
        return pos, orient

    def rot_v(v: Vec3) -> Vec3:
        x, y, z = v
        if view_dir == "REAR":
            return (-x, y, -z)
        if view_dir == "LEFT":
            return (z, y, -x)
        if view_dir == "RIGHT":
            return (-z, y, x)
        return v

    new_orient = Orientation(
        sidev=rot_v(orient.sidev),
        roofv=rot_v(orient.roofv),
        nosev=rot_v(orient.nosev),
    )
    return rot_v(pos), new_orient


def project_ship_edges(
    blueprint: ShipBlueprint,
    ship_pos: Vec3,
    ship_orient: Orientation,
    *,
    fov_scale: float = 128.0,
    center_x: float = 128.0,
    center_y: float = 96.0,
    backface_culling: bool = True,
) -> List[Tuple[float, float, float, float]]:
    """
    Execute BBC Elite's LL9 ship projection & hidden-line removal routine.
    Returns a list of 2D line segments (x1, y1, x2, y2) in BBC 256x192 space-view
    coordinates.
    """
    # Quick frustum / behind-camera rejection
    if ship_pos[2] + blueprint.size_radius < 20.0:
        return []

    # Transform viewer position (origin 0,0,0) into ship-local coordinates!
    # Wait: doing backface culling in ship-local coordinates is how BBC Elite
    # makes LL9 so fast! Vector from ship origin to viewer is -ship_pos.
    rel_viewer = (-ship_pos[0], -ship_pos[1], -ship_pos[2])
    viewer_local = ship_orient.world_to_local(rel_viewer)

    # Determine visibility of each face in ship-local coordinates:
    # A face with outward normal N and point P is visible if dot(viewer_local - P, N) > 0
    face_visible: List[bool] = []
    if backface_culling:
        for nx, ny, nz, px, py, pz in blueprint.faces:
            vx = viewer_local[0] - px
            vy = viewer_local[1] - py
            vz = viewer_local[2] - pz
            face_visible.append((vx * nx + vy * ny + vz * nz) > 0.0)
    else:
        face_visible = [True] * len(blueprint.faces)

    # Transform all vertices to world space
    world_verts: List[Vec3] = []
    for lv in blueprint.vertices:
        wv = ship_orient.local_to_world(lv)
        world_verts.append((wv[0] + ship_pos[0], wv[1] + ship_pos[1], wv[2] + ship_pos[2]))

    segments: List[Tuple[float, float, float, float]] = []
    near_z = 16.0

    for v0_idx, v1_idx, f0, f1 in blueprint.edges:
        if backface_culling and f0 >= 0 and f1 >= 0:
            if not (face_visible[f0] or face_visible[f1]):
                continue
        elif backface_culling and f0 >= 0 and f1 < 0:
            if not face_visible[f0]:
                continue

        p0 = world_verts[v0_idx]
        p1 = world_verts[v1_idx]

        x0, y0, z0 = p0
        x1, y1, z1 = p1

        # Near-plane Z clipping
        if z0 < near_z and z1 < near_z:
            continue
        if z0 < near_z:
            t = (near_z - z0) / (z1 - z0)
            x0 = x0 + t * (x1 - x0)
            y0 = y0 + t * (y1 - y0)
            z0 = near_z
        elif z1 < near_z:
            t = (near_z - z1) / (z0 - z1)
            x1 = x1 + t * (x0 - x1)
            y1 = y1 + t * (y0 - y1)
            z1 = near_z

        sx0 = center_x + (x0 * fov_scale) / z0
        sy0 = center_y - (y0 * fov_scale) / z0
        sx1 = center_x + (x1 * fov_scale) / z1
        sy1 = center_y - (y1 * fov_scale) / z1

        segments.append((sx0, sy0, sx1, sy1))

    return segments
