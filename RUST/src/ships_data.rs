//! Authentic 1984 BBC Micro Disc Elite 3D Ship Blueprints (XX21).

use std::collections::HashMap;
use std::f64::consts::PI;

#[derive(Clone, Debug)]
pub struct ShipBlueprint {
    pub id_code: &'static str,
    pub name: &'static str,
    pub role: &'static str, // "station", "trader", "pirate", "cop", "bounty_hunter", "thargoid", "thargon", "missile", "asteroid", "cargo", "shuttle", "boss"
    pub vertices: Vec<(f64, f64, f64)>,
    pub edges: Vec<(usize, usize, i32, i32)>, // (v0, v1, face_a, face_b); -1 = always visible
    pub faces: Vec<(f64, f64, f64, f64, f64, f64)>, // (nx, ny, nz, ref_x, ref_y, ref_z)
    pub max_speed: f64,
    pub turn_rate: f64,
    pub energy: i32,
    pub laser_power: i32,
    pub missiles: i32,
    pub bounty: i32, // In 0.1 Cr
    pub scoopable: bool,
    pub size_radius: f64,
    pub gun_vertex: usize,
}

#[allow(clippy::too_many_arguments)]
fn build_convex_hull_blueprint(
    id_code: &'static str,
    name: &'static str,
    role: &'static str,
    vertices: Vec<(f64, f64, f64)>,
    polygons: Vec<Vec<usize>>,
    extra_edges: Vec<(usize, usize, i32)>,
    max_speed: f64,
    turn_rate: f64,
    energy: i32,
    laser_power: i32,
    missiles: i32,
    bounty: i32,
    scoopable: bool,
    gun_vertex: usize,
) -> ShipBlueprint {
    let n_verts = vertices.len() as f64;
    let cx: f64 = vertices.iter().map(|v| v.0).sum::<f64>() / n_verts;
    let cy: f64 = vertices.iter().map(|v| v.1).sum::<f64>() / n_verts;
    let cz: f64 = vertices.iter().map(|v| v.2).sum::<f64>() / n_verts;

    let mut faces = Vec::new();
    let mut edge_list: Vec<((usize, usize), Vec<i32>)> = Vec::new();

    for (f_idx, poly) in polygons.iter().enumerate() {
        let p0 = vertices[poly[0]];
        let p1 = vertices[poly[1]];
        let p2 = vertices[poly[2]];

        let (ux, uy, uz) = (p1.0 - p0.0, p1.1 - p0.1, p1.2 - p0.2);
        let (vx, vy, vz) = (p2.0 - p0.0, p2.1 - p0.1, p2.2 - p0.2);
        let mut nx = uy * vz - uz * vy;
        let mut ny = uz * vx - ux * vz;
        let mut nz = ux * vy - uy * vx;
        let mag = (nx * nx + ny * ny + nz * nz).sqrt();
        let mag = if mag < 1e-9 { 1.0 } else { mag };
        nx /= mag;
        ny /= mag;
        nz /= mag;

        let plen = poly.len() as f64;
        let fcx = poly.iter().map(|&i| vertices[i].0).sum::<f64>() / plen;
        let fcy = poly.iter().map(|&i| vertices[i].1).sum::<f64>() / plen;
        let fcz = poly.iter().map(|&i| vertices[i].2).sum::<f64>() / plen;

        if nx * (fcx - cx) + ny * (fcy - cy) + nz * (fcz - cz) < 0.0 {
            nx = -nx;
            ny = -ny;
            nz = -nz;
        }

        faces.push((nx, ny, nz, p0.0, p0.1, p0.2));

        let n = poly.len();
        for i in 0..n {
            let a = poly[i];
            let b = poly[(i + 1) % n];
            let key = (a.min(b), a.max(b));
            if let Some(entry) = edge_list.iter_mut().find(|(k, _)| *k == key) {
                entry.1.push(f_idx as i32);
            } else {
                edge_list.push((key, vec![f_idx as i32]));
            }
        }
    }

    let mut edges = Vec::new();
    for ((a, b), flist) in edge_list {
        let f0 = flist[0];
        let f1 = if flist.len() > 1 { flist[1] } else { flist[0] };
        edges.push((a, b, f0, f1));
    }

    for (a, b, f_idx) in extra_edges {
        edges.push((a, b, f_idx, f_idx));
    }

    let max_r = vertices
        .iter()
        .map(|v| (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).sqrt())
        .fold(0.0_f64, f64::max);

    ShipBlueprint {
        id_code,
        name,
        role,
        vertices,
        edges,
        faces,
        max_speed,
        turn_rate,
        energy,
        laser_power,
        missiles,
        bounty,
        scoopable,
        size_radius: max_r,
        gun_vertex,
    }
}

pub const TITLE_PARADE_SHIPS: &[&str] = &[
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
];

pub const ALL_SHIP_KEYS: &[&str] = &[
    "CORIOLIS",
    "DODO",
    "COBRA_MK3",
    "COBRA_MK1",
    "VIPER",
    "PYTHON",
    "BOA",
    "ANACONDA",
    "FER_DE_LANCE",
    "ASP_MK2",
    "SIDEWINDER",
    "MAMBA",
    "KRAIT",
    "ADDER",
    "GECKO",
    "MORAY",
    "WORM",
    "WOLF_MK2",
    "CONSTRICTOR",
    "COUGAR",
    "THARGOID",
    "THARGON",
    "SHUTTLE",
    "TRANSPORTER",
    "MISSILE",
    "ASTEROID",
    "BOULDER",
    "SPLINTER",
    "CARGO",
    "PLATE",
    "ESCAPE_POD",
];

pub fn create_blueprints() -> HashMap<&'static str, ShipBlueprint> {
    let mut bp = HashMap::new();

    // 1. CORIOLIS SPACE STATION
    let s = 160.0;
    let cor_verts = vec![
        (-s, 0.0, s), (0.0, s, s), (s, 0.0, s), (0.0, -s, s),
        (-s, 0.0, -s), (0.0, s, -s), (s, 0.0, -s), (0.0, -s, -s),
        (-s, s, 0.0), (s, s, 0.0), (s, -s, 0.0), (-s, -s, 0.0),
        (-36.0, -12.0, s), (-36.0, 12.0, s), (36.0, 12.0, s), (36.0, -12.0, s),
    ];
    let cor_polys = vec![
        vec![0, 1, 2, 3],
        vec![4, 7, 6, 5],
        vec![1, 9, 5, 8],
        vec![3, 11, 7, 10],
        vec![2, 10, 6, 9],
        vec![0, 8, 4, 11],
        vec![0, 8, 1], vec![1, 9, 2], vec![2, 10, 3], vec![3, 11, 0],
        vec![4, 5, 8], vec![5, 6, 9], vec![6, 7, 10], vec![7, 4, 11],
    ];
    let cor_extra = vec![(12, 13, 0), (13, 14, 0), (14, 15, 0), (15, 12, 0)];
    bp.insert(
        "CORIOLIS",
        build_convex_hull_blueprint(
            "CORIOLIS", "Coriolis Station", "station",
            cor_verts, cor_polys, cor_extra,
            0.0, 0.4, 255, 0, 0, 0, false, 0,
        ),
    );

    // 2. DODO SPACE STATION
    let dodo_verts = vec![
        (-70.0, -70.0, 130.0), (70.0, -70.0, 130.0), (70.0, 70.0, 130.0), (-70.0, 70.0, 130.0),
        (-130.0, -110.0, 40.0), (0.0, -155.0, 40.0), (130.0, -110.0, 40.0), (155.0, 0.0, 40.0),
        (130.0, 110.0, 40.0), (0.0, 155.0, 40.0), (-130.0, 110.0, 40.0), (-155.0, 0.0, 40.0),
        (-130.0, -110.0, -40.0), (0.0, -155.0, -40.0), (130.0, -110.0, -40.0), (155.0, 0.0, -40.0),
        (130.0, 110.0, -40.0), (0.0, 155.0, -40.0), (-130.0, 110.0, -40.0), (-155.0, 0.0, -40.0),
        (-70.0, -70.0, -130.0), (70.0, -70.0, -130.0), (70.0, 70.0, -130.0), (-70.0, 70.0, -130.0),
        (-36.0, -12.0, 130.0), (-36.0, 12.0, 130.0), (36.0, 12.0, 130.0), (36.0, -12.0, 130.0),
    ];
    let dodo_polys = vec![
        vec![0, 1, 2, 3],
        vec![20, 23, 22, 21],
        vec![0, 4, 5, 6, 1],
        vec![1, 6, 7, 8, 2],
        vec![2, 8, 9, 10, 3],
        vec![3, 10, 11, 4, 0],
        vec![4, 12, 13, 5],
        vec![5, 13, 14, 6],
        vec![6, 14, 15, 7],
        vec![7, 15, 16, 8],
        vec![8, 16, 17, 9],
        vec![9, 17, 18, 10],
        vec![10, 18, 19, 11],
        vec![11, 19, 12, 4],
        vec![20, 21, 14, 13, 12],
        vec![21, 22, 16, 15, 14],
        vec![22, 23, 18, 17, 16],
        vec![23, 20, 12, 19, 18],
    ];
    let dodo_extra = vec![(24, 25, 0), (25, 26, 0), (26, 27, 0), (27, 24, 0)];
    bp.insert(
        "DODO",
        build_convex_hull_blueprint(
            "DODO", "Dodo Station", "station",
            dodo_verts, dodo_polys, dodo_extra,
            0.0, 0.45, 255, 0, 0, 0, false, 0,
        ),
    );

    // 3. COBRA MK III
    let cobra3_verts = vec![
        (32.0, 0.0, 76.0), (-32.0, 0.0, 76.0), (0.0, 26.0, 24.0), (-120.0, -3.0, -8.0),
        (120.0, -3.0, -8.0), (-88.0, 16.0, -40.0), (88.0, 16.0, -40.0), (-128.0, -8.0, -40.0),
        (128.0, -8.0, -40.0), (0.0, 26.0, -40.0), (-32.0, -24.0, -40.0), (32.0, -24.0, -40.0),
        (-36.0, 8.0, -40.0), (-8.0, 12.0, -40.0), (8.0, 12.0, -40.0), (36.0, 8.0, -40.0),
        (36.0, -12.0, -40.0), (8.0, -16.0, -40.0), (-8.0, -16.0, -40.0), (-36.0, -12.0, -40.0),
        (0.0, 0.0, 76.0), (0.0, 0.0, 92.0),
    ];
    let cobra3_polys = vec![
        vec![0, 2, 1],
        vec![0, 4, 6, 2],
        vec![1, 2, 5, 3],
        vec![2, 6, 9, 5],
        vec![4, 8, 6],
        vec![3, 5, 7],
        vec![0, 1, 10, 11],
        vec![0, 11, 8, 4],
        vec![1, 3, 7, 10],
        vec![5, 9, 6, 8, 11, 10, 7],
    ];
    let cobra3_extra = vec![
        (20, 21, -1),
        (12, 13, 9), (13, 18, 9), (18, 19, 9), (19, 12, 9),
        (14, 15, 9), (15, 16, 9), (16, 17, 9), (17, 14, 9),
    ];
    bp.insert(
        "COBRA_MK3",
        build_convex_hull_blueprint(
            "COBRA_MK3", "Cobra Mk III", "trader",
            cobra3_verts, cobra3_polys, cobra3_extra,
            28.0, 1.0, 150, 2, 3, 200, false, 21,
        ),
    );

    // 4. COBRA MK I
    let cobra1_verts = vec![
        (24.0, 0.0, 64.0), (-24.0, 0.0, 64.0), (0.0, 20.0, 16.0), (-90.0, 0.0, -8.0),
        (90.0, 0.0, -8.0), (-70.0, 14.0, -36.0), (70.0, 14.0, -36.0), (-96.0, -8.0, -36.0),
        (96.0, -8.0, -36.0), (0.0, 20.0, -36.0), (-24.0, -18.0, -36.0), (24.0, -18.0, -36.0),
        (0.0, 0.0, 64.0), (0.0, 0.0, 78.0),
    ];
    let cobra1_polys = vec![
        vec![0, 2, 1], vec![0, 4, 6, 2], vec![1, 2, 5, 3], vec![2, 6, 9, 5],
        vec![4, 8, 6], vec![3, 5, 7], vec![0, 1, 10, 11], vec![0, 11, 8, 4],
        vec![1, 3, 7, 10], vec![5, 9, 6, 8, 11, 10, 7],
    ];
    bp.insert(
        "COBRA_MK1",
        build_convex_hull_blueprint(
            "COBRA_MK1", "Cobra Mk I", "pirate",
            cobra1_verts, cobra1_polys, vec![(12, 13, -1)],
            26.0, 0.95, 95, 1, 1, 100, false, 13,
        ),
    );

    // 5. VIPER
    let viper_verts = vec![
        (0.0, 0.0, 72.0), (0.0, 16.0, 24.0), (0.0, -16.0, 24.0),
        (-48.0, 0.0, -40.0), (48.0, 0.0, -40.0), (-24.0, 18.0, -40.0),
        (24.0, 18.0, -40.0), (-24.0, -18.0, -40.0), (24.0, -18.0, -40.0),
        (0.0, 0.0, 88.0),
    ];
    let viper_polys = vec![
        vec![0, 5, 1], vec![0, 1, 6], vec![1, 5, 6],
        vec![0, 2, 7], vec![0, 8, 2], vec![2, 8, 7],
        vec![0, 3, 5], vec![0, 7, 3], vec![0, 6, 4], vec![0, 4, 8],
        vec![3, 7, 8, 4, 6, 5],
    ];
    bp.insert(
        "VIPER",
        build_convex_hull_blueprint(
            "VIPER", "Viper", "cop",
            viper_verts, viper_polys, vec![(0, 9, -1)],
            32.0, 1.25, 120, 3, 1, 0, false, 9,
        ),
    );

    // 6. PYTHON
    let python_verts = vec![
        (0.0, 0.0, 112.0), (0.0, 32.0, 32.0), (0.0, -32.0, 32.0),
        (-64.0, 0.0, 0.0), (64.0, 0.0, 0.0), (0.0, 36.0, -48.0),
        (0.0, -36.0, -48.0), (-48.0, 18.0, -88.0), (48.0, 18.0, -88.0),
        (-48.0, -18.0, -88.0), (48.0, -18.0, -88.0), (0.0, 0.0, 128.0),
    ];
    let python_polys = vec![
        vec![0, 3, 1], vec![0, 1, 4], vec![0, 2, 3], vec![0, 4, 2],
        vec![1, 3, 7, 5], vec![1, 5, 8, 4], vec![2, 6, 9, 3], vec![2, 4, 10, 6],
        vec![3, 9, 7], vec![4, 8, 10], vec![5, 7, 9, 6, 10, 8],
    ];
    bp.insert(
        "PYTHON",
        build_convex_hull_blueprint(
            "PYTHON", "Python", "trader",
            python_verts, python_polys, vec![(0, 11, -1)],
            20.0, 0.65, 200, 2, 2, 300, false, 11,
        ),
    );

    // 7. BOA
    let boa_verts = vec![
        (0.0, 0.0, 124.0), (0.0, 28.0, 40.0), (0.0, -24.0, 40.0),
        (-56.0, -8.0, -20.0), (56.0, -8.0, -20.0), (-42.0, 26.0, -76.0),
        (42.0, 26.0, -76.0), (-56.0, -20.0, -76.0), (56.0, -20.0, -76.0),
        (0.0, 34.0, -76.0), (0.0, 0.0, 140.0),
    ];
    let boa_polys = vec![
        vec![0, 3, 1], vec![0, 1, 4], vec![0, 2, 3], vec![0, 4, 2],
        vec![1, 3, 5], vec![1, 6, 4], vec![1, 5, 9, 6],
        vec![2, 7, 8], vec![2, 3, 7], vec![2, 8, 4],
        vec![3, 5, 7], vec![4, 8, 6], vec![5, 7, 8, 6, 9],
    ];
    bp.insert(
        "BOA",
        build_convex_hull_blueprint(
            "BOA", "Boa", "trader",
            boa_verts, boa_polys, vec![(0, 10, -1)],
            24.0, 0.75, 220, 2, 3, 350, false, 10,
        ),
    );

    // 8. ANACONDA
    let ana_verts = vec![
        (0.0, 0.0, 140.0), (-24.0, 20.0, 60.0), (24.0, 20.0, 60.0),
        (24.0, -20.0, 60.0), (-24.0, -20.0, 60.0), (-52.0, 34.0, -85.0),
        (52.0, 34.0, -85.0), (52.0, -34.0, -85.0), (-52.0, -34.0, -85.0),
        (0.0, 0.0, 158.0),
    ];
    let ana_polys = vec![
        vec![0, 2, 1], vec![0, 3, 2], vec![0, 4, 3], vec![0, 1, 4],
        vec![1, 2, 6, 5], vec![2, 3, 7, 6], vec![3, 4, 8, 7], vec![4, 1, 5, 8],
        vec![5, 6, 7, 8],
    ];
    bp.insert(
        "ANACONDA",
        build_convex_hull_blueprint(
            "ANACONDA", "Anaconda", "trader",
            ana_verts, ana_polys, vec![(0, 9, -1)],
            14.0, 0.45, 250, 3, 4, 500, false, 9,
        ),
    );

    // 9. FER-DE-LANCE
    let fdl_verts = vec![
        (0.0, 0.0, 96.0), (-42.0, -4.0, -12.0), (42.0, -4.0, -12.0),
        (0.0, 22.0, -20.0), (0.0, -16.0, -20.0), (-28.0, 12.0, -56.0),
        (28.0, 12.0, -56.0), (-20.0, -16.0, -56.0), (20.0, -16.0, -56.0),
        (0.0, 0.0, 114.0),
    ];
    let fdl_polys = vec![
        vec![0, 3, 1], vec![0, 2, 3], vec![0, 1, 4], vec![0, 4, 2],
        vec![3, 5, 1], vec![3, 2, 6], vec![3, 6, 5],
        vec![4, 1, 7], vec![4, 8, 2], vec![4, 7, 8],
        vec![1, 5, 7], vec![2, 8, 6], vec![5, 6, 8, 7],
    ];
    bp.insert(
        "FER_DE_LANCE",
        build_convex_hull_blueprint(
            "FER_DE_LANCE", "Fer-de-Lance", "bounty_hunter",
            fdl_verts, fdl_polys, vec![(0, 9, -1)],
            30.0, 1.1, 160, 3, 2, 400, false, 9,
        ),
    );

    // 10. ASP MK II
    let asp_verts = vec![
        (0.0, 4.0, 76.0), (-36.0, 0.0, 36.0), (36.0, 0.0, 36.0),
        (-76.0, -4.0, -16.0), (76.0, -4.0, -16.0), (0.0, 22.0, -8.0),
        (0.0, -18.0, -8.0), (-44.0, 10.0, -44.0), (44.0, 10.0, -44.0),
        (-44.0, -10.0, -44.0), (44.0, -10.0, -44.0), (0.0, 4.0, 92.0),
    ];
    let asp_polys = vec![
        vec![0, 5, 1], vec![0, 2, 5], vec![1, 5, 7, 3], vec![2, 4, 8, 5], vec![5, 8, 7],
        vec![0, 1, 6], vec![0, 6, 2], vec![1, 3, 9, 6], vec![2, 6, 10, 4], vec![6, 9, 10],
        vec![3, 7, 9], vec![4, 10, 8], vec![7, 8, 10, 9],
    ];
    bp.insert(
        "ASP_MK2",
        build_convex_hull_blueprint(
            "ASP_MK2", "Asp Mk II", "pirate",
            asp_verts, asp_polys, vec![(0, 11, -1)],
            32.0, 1.2, 150, 3, 1, 350, false, 11,
        ),
    );

    // 11. SIDEWINDER
    let side_verts = vec![
        (-28.0, 0.0, 36.0), (28.0, 0.0, 36.0), (0.0, 14.0, 0.0), (0.0, -14.0, 0.0),
        (-64.0, 6.0, -28.0), (64.0, 6.0, -28.0), (-64.0, -6.0, -28.0), (64.0, -6.0, -28.0),
        (0.0, 0.0, 36.0), (0.0, 0.0, 52.0),
    ];
    let side_polys = vec![
        vec![0, 1, 2], vec![0, 2, 4], vec![1, 5, 2], vec![2, 5, 4],
        vec![0, 3, 1], vec![0, 6, 3], vec![1, 3, 7], vec![3, 6, 7],
        vec![0, 4, 6], vec![1, 7, 5], vec![4, 5, 7, 6],
    ];
    bp.insert(
        "SIDEWINDER",
        build_convex_hull_blueprint(
            "SIDEWINDER", "Sidewinder", "pirate",
            side_verts, side_polys, vec![(8, 9, -1)],
            31.0, 1.35, 70, 1, 0, 70, false, 9,
        ),
    );

    // 12. MAMBA
    let mamba_verts = vec![
        (0.0, 0.0, 68.0), (-28.0, 0.0, 44.0), (28.0, 0.0, 44.0),
        (0.0, 16.0, -8.0), (0.0, -12.0, -8.0), (-68.0, -4.0, -36.0),
        (68.0, -4.0, -36.0), (-32.0, 14.0, -36.0), (32.0, 14.0, -36.0),
        (0.0, 0.0, 84.0),
    ];
    let mamba_polys = vec![
        vec![0, 3, 1], vec![0, 2, 3], vec![1, 3, 7, 5], vec![2, 6, 8, 3], vec![3, 8, 7],
        vec![0, 1, 4], vec![0, 4, 2], vec![1, 5, 4], vec![2, 4, 6],
        vec![5, 7, 8, 6, 4],
    ];
    bp.insert(
        "MAMBA",
        build_convex_hull_blueprint(
            "MAMBA", "Mamba", "pirate",
            mamba_verts, mamba_polys, vec![(0, 9, -1)],
            30.0, 1.25, 90, 2, 2, 150, false, 9,
        ),
    );

    // 13. KRAIT
    let krait_verts = vec![
        (0.0, 0.0, 72.0), (0.0, 18.0, 12.0), (0.0, -18.0, 12.0),
        (-76.0, 0.0, -16.0), (76.0, 0.0, -16.0), (0.0, 18.0, -44.0),
        (0.0, -18.0, -44.0), (-76.0, 0.0, 40.0), (76.0, 0.0, 40.0),
        (0.0, 0.0, 88.0),
    ];
    let krait_polys = vec![
        vec![0, 3, 1], vec![0, 1, 4], vec![0, 2, 3], vec![0, 4, 2],
        vec![1, 3, 5], vec![1, 5, 4], vec![2, 6, 3], vec![2, 4, 6],
        vec![3, 6, 5], vec![4, 5, 6],
    ];
    bp.insert(
        "KRAIT",
        build_convex_hull_blueprint(
            "KRAIT", "Krait", "pirate",
            krait_verts, krait_polys, vec![(0, 9, -1), (3, 7, -1), (4, 8, -1)],
            29.0, 1.3, 85, 2, 0, 120, false, 9,
        ),
    );

    // 14. ADDER
    let adder_verts = vec![
        (-18.0, 0.0, 48.0), (18.0, 0.0, 48.0), (-36.0, 8.0, 0.0), (36.0, 8.0, 0.0),
        (-36.0, -8.0, 0.0), (36.0, -8.0, 0.0), (-28.0, 12.0, -36.0), (28.0, 12.0, -36.0),
        (-28.0, -12.0, -36.0), (28.0, -12.0, -36.0), (0.0, 0.0, 48.0), (0.0, 0.0, 62.0),
    ];
    let adder_polys = vec![
        vec![0, 1, 3, 2], vec![2, 3, 7, 6],
        vec![0, 4, 5, 1], vec![4, 8, 9, 5],
        vec![0, 2, 4], vec![2, 6, 8, 4],
        vec![1, 5, 3], vec![3, 5, 9, 7],
        vec![6, 7, 9, 8],
    ];
    bp.insert(
        "ADDER",
        build_convex_hull_blueprint(
            "ADDER", "Adder", "pirate",
            adder_verts, adder_polys, vec![(10, 11, -1)],
            25.0, 1.15, 75, 1, 1, 60, false, 11,
        ),
    );

    // 15. GECKO
    let gecko_verts = vec![
        (-16.0, 2.0, 46.0), (16.0, 2.0, 46.0), (0.0, 14.0, 8.0), (0.0, -12.0, 8.0),
        (-56.0, 4.0, -26.0), (56.0, 4.0, -26.0), (-32.0, -12.0, -26.0), (32.0, -12.0, -26.0),
        (0.0, 2.0, 46.0), (0.0, 2.0, 60.0),
    ];
    let gecko_polys = vec![
        vec![0, 1, 2], vec![0, 2, 4], vec![1, 5, 2], vec![2, 5, 4],
        vec![0, 3, 1], vec![0, 6, 3], vec![1, 3, 7], vec![3, 6, 7],
        vec![0, 4, 6], vec![1, 7, 5], vec![4, 5, 7, 6],
    ];
    bp.insert(
        "GECKO",
        build_convex_hull_blueprint(
            "GECKO", "Gecko", "pirate",
            gecko_verts, gecko_polys, vec![(8, 9, -1)],
            30.0, 1.35, 70, 1, 1, 85, false, 9,
        ),
    );

    // 16. MORAY STAR BOAT
    let moray_verts = vec![
        (0.0, 0.0, 64.0), (-28.0, 0.0, 40.0), (28.0, 0.0, 40.0),
        (0.0, 22.0, -4.0), (0.0, -16.0, -4.0), (-64.0, 0.0, -28.0),
        (64.0, 0.0, -28.0), (-28.0, 12.0, -44.0), (28.0, 12.0, -44.0),
        (0.0, -14.0, -44.0), (0.0, 0.0, 80.0),
    ];
    let moray_polys = vec![
        vec![0, 3, 1], vec![0, 2, 3], vec![1, 3, 5], vec![2, 6, 3], vec![3, 7, 5], vec![3, 6, 8], vec![3, 8, 7],
        vec![0, 1, 4], vec![0, 4, 2], vec![1, 5, 4], vec![2, 4, 6], vec![4, 5, 9], vec![4, 9, 6],
        vec![5, 7, 8, 6, 9],
    ];
    bp.insert(
        "MORAY",
        build_convex_hull_blueprint(
            "MORAY", "Moray Star Boat", "pirate",
            moray_verts, moray_polys, vec![(0, 10, -1)],
            26.0, 1.05, 110, 2, 1, 125, false, 10,
        ),
    );

    // 17. WORM
    let worm_verts = vec![
        (0.0, -6.0, 38.0), (-18.0, -6.0, 14.0), (18.0, -6.0, 14.0),
        (0.0, 12.0, 4.0), (-22.0, -6.0, -24.0), (22.0, -6.0, -24.0),
        (0.0, 10.0, -24.0),
    ];
    let worm_polys = vec![
        vec![0, 3, 1], vec![0, 2, 3], vec![1, 3, 6, 4], vec![2, 5, 6, 3],
        vec![0, 1, 4, 5, 2], vec![4, 6, 5],
    ];
    bp.insert(
        "WORM",
        build_convex_hull_blueprint(
            "WORM", "Worm", "pirate",
            worm_verts, worm_polys, vec![],
            22.0, 1.1, 50, 1, 0, 50, false, 0,
        ),
    );

    // 18. WOLF MK II
    let wolf_verts = vec![
        (0.0, 0.0, 76.0), (-26.0, 6.0, 20.0), (26.0, 6.0, 20.0),
        (0.0, 20.0, -8.0), (0.0, -16.0, 0.0), (-68.0, -4.0, -36.0),
        (68.0, -4.0, -36.0), (-28.0, 16.0, -40.0), (28.0, 16.0, -40.0),
        (0.0, 0.0, 94.0),
    ];
    let wolf_polys = vec![
        vec![0, 2, 1], vec![1, 2, 3], vec![1, 3, 7, 5], vec![2, 6, 8, 3], vec![3, 8, 7],
        vec![0, 1, 4], vec![0, 4, 2], vec![1, 5, 4], vec![2, 4, 6],
        vec![5, 7, 8, 6, 4],
    ];
    bp.insert(
        "WOLF_MK2",
        build_convex_hull_blueprint(
            "WOLF_MK2", "Wolf Mk II", "pirate",
            wolf_verts, wolf_polys, vec![(0, 9, -1)],
            31.0, 1.25, 140, 2, 3, 250, false, 9,
        ),
    );

    // 19. CONSTRICTOR
    let con_verts = vec![
        (0.0, 0.0, 84.0), (-22.0, 8.0, 28.0), (22.0, 8.0, 28.0),
        (0.0, 22.0, -16.0), (-64.0, -6.0, -44.0), (64.0, -6.0, -44.0),
        (-28.0, 14.0, -44.0), (28.0, 14.0, -44.0), (0.0, -18.0, -44.0),
        (0.0, 0.0, 102.0),
    ];
    let con_polys = vec![
        vec![0, 2, 1], vec![1, 2, 3], vec![1, 3, 6, 4], vec![2, 5, 7, 3], vec![3, 7, 6],
        vec![0, 1, 4, 8], vec![0, 8, 5, 2],
        vec![4, 6, 7, 5, 8],
    ];
    bp.insert(
        "CONSTRICTOR",
        build_convex_hull_blueprint(
            "CONSTRICTOR", "Constrictor", "boss",
            con_verts, con_polys, vec![(0, 9, -1)],
            35.0, 1.45, 255, 4, 4, 2500, false, 9,
        ),
    );

    // 20. COUGAR
    let cougar_verts = vec![
        (0.0, 0.0, 70.0), (-56.0, 0.0, -10.0), (56.0, 0.0, -10.0),
        (0.0, 20.0, -28.0), (0.0, -18.0, -28.0), (-40.0, 10.0, -40.0),
        (40.0, 10.0, -40.0), (-40.0, -10.0, -40.0), (40.0, -10.0, -40.0),
        (0.0, 0.0, 88.0),
    ];
    let cougar_polys = vec![
        vec![0, 3, 1], vec![0, 2, 3], vec![1, 3, 5], vec![2, 6, 3], vec![3, 6, 5],
        vec![0, 1, 4], vec![0, 4, 2], vec![1, 7, 4], vec![2, 4, 8], vec![4, 7, 8],
        vec![1, 5, 7], vec![2, 8, 6], vec![5, 6, 8, 7],
    ];
    bp.insert(
        "COUGAR",
        build_convex_hull_blueprint(
            "COUGAR", "Cougar", "boss",
            cougar_verts, cougar_polys, vec![(0, 9, -1)],
            34.0, 1.35, 240, 4, 4, 1500, false, 9,
        ),
    );

    // 21. THARGOID INVASION SHIP
    let mut tharg_verts = Vec::new();
    for i in 0..8 {
        let ang = (i as f64 + 0.5) * (PI / 4.0);
        tharg_verts.push((95.0 * ang.cos(), 14.0, 95.0 * ang.sin()));
    }
    for i in 0..8 {
        let ang = (i as f64 + 0.5) * (PI / 4.0);
        tharg_verts.push((115.0 * ang.cos(), -10.0, 115.0 * ang.sin()));
    }
    tharg_verts.push((0.0, 34.0, 0.0));
    tharg_verts.push((0.0, -24.0, 0.0));

    let mut tharg_polys = vec![
        (0..8).collect::<Vec<usize>>(),
        (8..16).rev().collect::<Vec<usize>>(),
    ];
    for i in 0..8 {
        let ni = (i + 1) % 8;
        tharg_polys.push(vec![i, i + 8, ni + 8, ni]);
        tharg_polys.push(vec![16, ni, i]);
        tharg_polys.push(vec![17, i + 8, ni + 8]);
    }
    bp.insert(
        "THARGOID",
        build_convex_hull_blueprint(
            "THARGOID", "Thargoid", "thargoid",
            tharg_verts, tharg_polys, vec![],
            33.0, 1.35, 240, 3, 0, 500, false, 2,
        ),
    );

    // 22. THARGON DRONE
    let thargon_verts = vec![
        (0.0, 0.0, 28.0), (-24.0, 0.0, -16.0), (24.0, 0.0, -16.0),
        (0.0, 12.0, -6.0), (0.0, -12.0, -6.0),
    ];
    let thargon_polys = vec![
        vec![0, 3, 1], vec![0, 2, 3], vec![0, 1, 4], vec![0, 4, 2],
        vec![1, 3, 2], vec![1, 2, 4],
    ];
    bp.insert(
        "THARGON",
        build_convex_hull_blueprint(
            "THARGON", "Thargon", "thargon",
            thargon_verts, thargon_polys, vec![],
            31.0, 1.5, 45, 1, 0, 50, true, 0,
        ),
    );

    // 23. ORBIT SHUTTLE & TRANSPORTER
    let shuttle_verts = vec![
        (0.0, 0.0, 44.0), (-18.0, 14.0, -24.0), (18.0, 14.0, -24.0),
        (18.0, -14.0, -24.0), (-18.0, -14.0, -24.0),
    ];
    let shuttle_polys = vec![
        vec![0, 2, 1], vec![0, 3, 2], vec![0, 4, 3], vec![0, 1, 4], vec![1, 2, 3, 4],
    ];
    bp.insert(
        "SHUTTLE",
        build_convex_hull_blueprint(
            "SHUTTLE", "Orbit Shuttle", "shuttle",
            shuttle_verts, shuttle_polys, vec![],
            16.0, 0.7, 60, 0, 0, 0, false, 0,
        ),
    );

    let trans_verts = vec![
        (-16.0, 8.0, 36.0), (16.0, 8.0, 36.0), (16.0, -8.0, 36.0), (-16.0, -8.0, 36.0),
        (-28.0, 12.0, -28.0), (28.0, 12.0, -28.0), (28.0, -12.0, -28.0), (-28.0, -12.0, -28.0),
    ];
    let trans_polys = vec![
        vec![0, 1, 2, 3], vec![4, 7, 6, 5],
        vec![0, 4, 5, 1], vec![1, 5, 6, 2], vec![2, 6, 7, 3], vec![3, 7, 4, 0],
    ];
    bp.insert(
        "TRANSPORTER",
        build_convex_hull_blueprint(
            "TRANSPORTER", "Transporter", "shuttle",
            trans_verts, trans_polys, vec![],
            18.0, 0.75, 65, 0, 0, 0, false, 0,
        ),
    );

    // 24. MISSILE
    let mis_verts = vec![
        (0.0, 0.0, 26.0), (-6.0, 6.0, -16.0), (6.0, 6.0, -16.0),
        (6.0, -6.0, -16.0), (-6.0, -6.0, -16.0),
    ];
    let mis_polys = vec![
        vec![0, 2, 1], vec![0, 3, 2], vec![0, 4, 3], vec![0, 1, 4], vec![1, 2, 3, 4],
    ];
    bp.insert(
        "MISSILE",
        build_convex_hull_blueprint(
            "MISSILE", "Missile", "missile",
            mis_verts, mis_polys, vec![],
            44.0, 2.2, 15, 0, 0, 0, false, 0,
        ),
    );

    // 25. ASTEROID, BOULDER & SPLINTER
    let ast_verts = vec![
        (0.0, 58.0, 18.0), (48.0, 32.0, 36.0), (56.0, -16.0, 24.0),
        (16.0, -54.0, 38.0), (-44.0, -36.0, 28.0), (-56.0, 18.0, 26.0),
        (22.0, 46.0, -38.0), (52.0, -8.0, -36.0), (8.0, -48.0, -42.0),
        (-46.0, -22.0, -38.0), (-34.0, 38.0, -36.0),
    ];
    let ast_polys = vec![
        vec![0, 1, 2, 3, 4, 5],
        vec![6, 10, 9, 8, 7],
        vec![0, 6, 1], vec![1, 6, 7, 2], vec![2, 7, 8, 3],
        vec![3, 8, 9, 4], vec![4, 9, 10, 5], vec![5, 10, 6, 0],
    ];
    let boulder_verts: Vec<(f64, f64, f64)> = ast_verts
        .iter()
        .map(|&(x, y, z)| (x * 0.55, y * 0.55, z * 0.55))
        .collect();
    bp.insert(
        "ASTEROID",
        build_convex_hull_blueprint(
            "ASTEROID", "Asteroid", "asteroid",
            ast_verts, ast_polys.clone(), vec![],
            4.0, 0.3, 90, 0, 0, 5, false, 0,
        ),
    );
    bp.insert(
        "BOULDER",
        build_convex_hull_blueprint(
            "BOULDER", "Boulder", "asteroid",
            boulder_verts, ast_polys, vec![],
            8.0, 0.5, 40, 0, 0, 5, true, 0,
        ),
    );

    let splinter_verts = vec![
        (0.0, 14.0, 0.0), (-10.0, -8.0, 8.0), (10.0, -8.0, 8.0), (0.0, -6.0, -12.0),
    ];
    let splinter_polys = vec![
        vec![0, 1, 2], vec![0, 2, 3], vec![0, 3, 1], vec![1, 3, 2],
    ];
    bp.insert(
        "SPLINTER",
        build_convex_hull_blueprint(
            "SPLINTER", "Splinter", "cargo",
            splinter_verts, splinter_polys, vec![],
            10.0, 0.6, 15, 0, 0, 0, true, 0,
        ),
    );

    // 26. CARGO CANISTER, ALLOY PLATE & ESCAPE CAPSULE
    let mut can_verts = Vec::new();
    for z in [16.0, -16.0] {
        for i in 0..6 {
            let ang = i as f64 * (PI / 3.0);
            can_verts.push((10.0 * ang.cos(), 10.0 * ang.sin(), z));
        }
    }
    let mut can_polys = vec![
        vec![0, 1, 2, 3, 4, 5],
        vec![11, 10, 9, 8, 7, 6],
    ];
    for i in 0..6 {
        let ni = (i + 1) % 6;
        can_polys.push(vec![i, i + 6, ni + 6, ni]);
    }
    bp.insert(
        "CARGO",
        build_convex_hull_blueprint(
            "CARGO", "Cargo Canister", "cargo",
            can_verts, can_polys, vec![],
            6.0, 0.4, 20, 0, 0, 0, true, 0,
        ),
    );

    let plate_verts = vec![
        (-12.0, 8.0, 2.0), (12.0, 8.0, 2.0), (14.0, -8.0, -2.0), (-10.0, -8.0, -2.0),
        (-12.0, 8.0, -2.0), (12.0, 8.0, -2.0),
    ];
    let plate_polys = vec![
        vec![0, 1, 2, 3], vec![3, 2, 5, 4], vec![0, 4, 5, 1], vec![0, 3, 4], vec![1, 5, 2],
    ];
    bp.insert(
        "PLATE",
        build_convex_hull_blueprint(
            "PLATE", "Alloy Plate", "cargo",
            plate_verts, plate_polys, vec![],
            8.0, 0.7, 15, 0, 0, 0, true, 0,
        ),
    );

    let esc_verts = vec![
        (0.0, 0.0, 18.0), (-10.0, 8.0, -10.0), (10.0, 8.0, -10.0), (0.0, -10.0, -10.0),
    ];
    let esc_polys = vec![
        vec![0, 2, 1], vec![0, 3, 2], vec![0, 1, 3], vec![1, 2, 3],
    ];
    bp.insert(
        "ESCAPE_POD",
        build_convex_hull_blueprint(
            "ESCAPE_POD", "Escape Capsule", "cargo",
            esc_verts, esc_polys, vec![],
            10.0, 0.5, 25, 0, 0, 0, true, 0,
        ),
    );

    bp
}
