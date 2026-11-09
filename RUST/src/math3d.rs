//! 3D Vector Mathematics, Orthonormal Orientation Matrices (TIDY),
//! Backface Hidden-Line Removal (BACKFACE), and Perspective Wireframe Projection (LL9).

use crate::ships_data::ShipBlueprint;

pub type Vec3 = (f64, f64, f64);

pub fn vec_add(a: Vec3, b: Vec3) -> Vec3 {
    (a.0 + b.0, a.1 + b.1, a.2 + b.2)
}

pub fn vec_sub(a: Vec3, b: Vec3) -> Vec3 {
    (a.0 - b.0, a.1 - b.1, a.2 - b.2)
}

pub fn vec_scale(v: Vec3, s: f64) -> Vec3 {
    (v.0 * s, v.1 * s, v.2 * s)
}

pub fn vec_dot(a: Vec3, b: Vec3) -> f64 {
    a.0 * b.0 + a.1 * b.1 + a.2 * b.2
}

pub fn vec_cross(a: Vec3, b: Vec3) -> Vec3 {
    (
        a.1 * b.2 - a.2 * b.1,
        a.2 * b.0 - a.0 * b.2,
        a.0 * b.1 - a.1 * b.0,
    )
}

pub fn vec_length(v: Vec3) -> f64 {
    (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).sqrt()
}

pub fn vec_normalize(v: Vec3) -> Vec3 {
    let mag = vec_length(v);
    if mag < 1e-9 {
        return (0.0, 0.0, 1.0);
    }
    (v.0 / mag, v.1 / mag, v.2 / mag)
}

#[derive(Clone, Copy, Debug)]
pub struct Orientation {
    pub sidev: Vec3,
    pub roofv: Vec3,
    pub nosev: Vec3,
}

impl Default for Orientation {
    fn default() -> Self {
        Self {
            sidev: (1.0, 0.0, 0.0),
            roofv: (0.0, 1.0, 0.0),
            nosev: (0.0, 0.0, 1.0),
        }
    }
}

impl Orientation {
    pub fn tidy(&mut self) {
        self.nosev = vec_normalize(self.nosev);
        let dot_rn = vec_dot(self.roofv, self.nosev);
        let rx = self.roofv.0 - dot_rn * self.nosev.0;
        let ry = self.roofv.1 - dot_rn * self.nosev.1;
        let rz = self.roofv.2 - dot_rn * self.nosev.2;
        self.roofv = vec_normalize((rx, ry, rz));
        self.sidev = vec_cross(self.roofv, self.nosev);
    }

    pub fn rotate_local(&mut self, pitch: f64, roll: f64, yaw: f64) {
        if pitch.abs() > 1e-7 {
            let (cp, sp) = (pitch.cos(), pitch.sin());
            let new_nose = vec_add(vec_scale(self.nosev, cp), vec_scale(self.roofv, sp));
            let new_roof = vec_sub(vec_scale(self.roofv, cp), vec_scale(self.nosev, sp));
            self.nosev = new_nose;
            self.roofv = new_roof;
        }
        if roll.abs() > 1e-7 {
            let (cr, sr) = (roll.cos(), roll.sin());
            let new_roof = vec_add(vec_scale(self.roofv, cr), vec_scale(self.sidev, sr));
            let new_side = vec_sub(vec_scale(self.sidev, cr), vec_scale(self.roofv, sr));
            self.roofv = new_roof;
            self.sidev = new_side;
        }
        if yaw.abs() > 1e-7 {
            let (cy, sy) = (yaw.cos(), yaw.sin());
            let new_nose = vec_add(vec_scale(self.nosev, cy), vec_scale(self.sidev, sy));
            let new_side = vec_sub(vec_scale(self.sidev, cy), vec_scale(self.nosev, sy));
            self.nosev = new_nose;
            self.sidev = new_side;
        }
        self.tidy();
    }

    pub fn local_to_world(&self, v: Vec3) -> Vec3 {
        let (lx, ly, lz) = v;
        (
            lx * self.sidev.0 + ly * self.roofv.0 + lz * self.nosev.0,
            lx * self.sidev.1 + ly * self.roofv.1 + lz * self.nosev.1,
            lx * self.sidev.2 + ly * self.roofv.2 + lz * self.nosev.2,
        )
    }

    pub fn world_to_local(&self, v: Vec3) -> Vec3 {
        (
            vec_dot(v, self.sidev),
            vec_dot(v, self.roofv),
            vec_dot(v, self.nosev),
        )
    }
}

pub fn rotate_point_by_player(pos: Vec3, roll_angle: f64, pitch_angle: f64) -> Vec3 {
    let (mut x, mut y, mut z) = pos;
    if roll_angle.abs() > 1e-8 {
        let (cr, sr) = (roll_angle.cos(), roll_angle.sin());
        let nx = x * cr - y * sr;
        let ny = x * sr + y * cr;
        x = nx;
        y = ny;
    }
    if pitch_angle.abs() > 1e-8 {
        let (cp, sp) = (pitch_angle.cos(), pitch_angle.sin());
        let ny = y * cp - z * sp;
        let nz = y * sp + z * cp;
        y = ny;
        z = nz;
    }
    (x, y, z)
}

pub fn transform_for_view(pos: Vec3, orient: Orientation, view_dir: &str) -> (Vec3, Orientation) {
    if view_dir == "FRONT" {
        return (pos, orient);
    }

    let map_vec = |v: Vec3| -> Vec3 {
        let (vx, vy, vz) = v;
        match view_dir {
            "REAR" => (-vx, vy, -vz),
            "LEFT" => (vz, vy, -vx),
            "RIGHT" => (-vz, vy, vx),
            _ => v,
        }
    };

    let new_orient = Orientation {
        sidev: map_vec(orient.sidev),
        roofv: map_vec(orient.roofv),
        nosev: map_vec(orient.nosev),
    };
    (map_vec(pos), new_orient)
}

pub fn project_ship_edges(
    blueprint: &ShipBlueprint,
    ship_pos: Vec3,
    ship_orient: Orientation,
    fov_scale: f64,
    center_x: f64,
    center_y: f64,
    backface_culling: bool,
) -> Vec<(f64, f64, f64, f64)> {
    let (_sx, _sy, sz) = ship_pos;
    if sz + blueprint.size_radius < 15.0 {
        return Vec::new();
    }

    let viewer_local = ship_orient.world_to_local((-ship_pos.0, -ship_pos.1, -ship_pos.2));

    let face_visible: Vec<bool> = if backface_culling {
        blueprint
            .faces
            .iter()
            .map(|&(nx, ny, nz, px, py, pz)| {
                let vx = viewer_local.0 - px;
                let vy = viewer_local.1 - py;
                let vz = viewer_local.2 - pz;
                (nx * vx + ny * vy + nz * vz) > 0.0
            })
            .collect()
    } else {
        vec![true; blueprint.faces.len()]
    };

    let world_verts: Vec<Vec3> = blueprint
        .vertices
        .iter()
        .map(|&lv| {
            let wv = ship_orient.local_to_world(lv);
            (wv.0 + ship_pos.0, wv.1 + ship_pos.1, wv.2 + ship_pos.2)
        })
        .collect();

    let near_z = 16.0;
    let mut segments = Vec::new();

    for &(v0_idx, v1_idx, f0, f1) in &blueprint.edges {
        if backface_culling && f0 >= 0 && f1 >= 0 {
            let vis0 = face_visible.get(f0 as usize).copied().unwrap_or(false);
            let vis1 = face_visible.get(f1 as usize).copied().unwrap_or(false);
            if !vis0 && !vis1 {
                continue;
            }
        }

        let (mut x0, mut y0, mut z0) = world_verts[v0_idx];
        let (mut x1, mut y1, mut z1) = world_verts[v1_idx];

        if z0 < near_z && z1 < near_z {
            continue;
        }
        if z0 < near_z {
            let t = (near_z - z0) / (z1 - z0);
            x0 += t * (x1 - x0);
            y0 += t * (y1 - y0);
            z0 = near_z;
        } else if z1 < near_z {
            let t = (near_z - z1) / (z0 - z1);
            x1 += t * (x0 - x1);
            y1 += t * (y0 - y1);
            z1 = near_z;
        }

        let px0 = center_x + (x0 * fov_scale) / z0;
        let py0 = center_y - (y0 * fov_scale) / z0;
        let px1 = center_x + (x1 * fov_scale) / z1;
        let py1 = center_y - (y1 * fov_scale) / z1;

        if px0.abs() > 2000.0 && px1.abs() > 2000.0 {
            continue;
        }
        if py0.abs() > 2000.0 && py1.abs() > 2000.0 {
            continue;
        }

        segments.push((px0, py0, px1, py1));
    }

    segments
}
