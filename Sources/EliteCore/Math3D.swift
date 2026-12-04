// 3D vectors, orientation matrices (TIDY), hidden-line removal (BACKFACE) and
// wireframe projection (LL9), as in the v1.0 Rust math3d.rs.

import Foundation

public struct V3: Equatable {
    public var x: Double, y: Double, z: Double
    public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    public static let zero = V3(0, 0, 0)

    public static func + (a: V3, b: V3) -> V3 { V3(a.x + b.x, a.y + b.y, a.z + b.z) }
    public static func - (a: V3, b: V3) -> V3 { V3(a.x - b.x, a.y - b.y, a.z - b.z) }
    public static func * (v: V3, s: Double) -> V3 { V3(v.x * s, v.y * s, v.z * s) }
    public static prefix func - (v: V3) -> V3 { V3(-v.x, -v.y, -v.z) }

    public func dot(_ b: V3) -> Double { x * b.x + y * b.y + z * b.z }
    public func cross(_ b: V3) -> V3 {
        V3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x)
    }
    public var length: Double { (x * x + y * y + z * z).squareRoot() }
    public var normalized: V3 {
        let mag = length
        if mag < 1e-9 { return V3(0, 0, 1) }
        return V3(x / mag, y / mag, z / mag)
    }
}

public struct Orientation {
    public var sidev = V3(1, 0, 0)
    public var roofv = V3(0, 1, 0)
    public var nosev = V3(0, 0, 1)
    public init() {}
    public init(sidev: V3, roofv: V3, nosev: V3) { self.sidev = sidev; self.roofv = roofv; self.nosev = nosev }

    public mutating func tidy() {
        nosev = nosev.normalized
        let d = roofv.dot(nosev)
        let rx = roofv.x - d * nosev.x
        let ry = roofv.y - d * nosev.y
        let rz = roofv.z - d * nosev.z
        roofv = V3(rx, ry, rz).normalized
        sidev = roofv.cross(nosev)
    }

    public mutating func rotateLocal(pitch: Double, roll: Double, yaw: Double) {
        if abs(pitch) > 1e-7 {
            let cp = cos(pitch), sp = sin(pitch)
            let newNose = nosev * cp + roofv * sp
            let newRoof = roofv * cp - nosev * sp
            nosev = newNose; roofv = newRoof
        }
        if abs(roll) > 1e-7 {
            let cr = cos(roll), sr = sin(roll)
            let newRoof = roofv * cr + sidev * sr
            let newSide = sidev * cr - roofv * sr
            roofv = newRoof; sidev = newSide
        }
        if abs(yaw) > 1e-7 {
            let cy = cos(yaw), sy = sin(yaw)
            let newNose = nosev * cy + sidev * sy
            let newSide = sidev * cy - nosev * sy
            nosev = newNose; sidev = newSide
        }
        tidy()
    }

    public func localToWorld(_ v: V3) -> V3 {
        V3(v.x * sidev.x + v.y * roofv.x + v.z * nosev.x,
           v.x * sidev.y + v.y * roofv.y + v.z * nosev.y,
           v.x * sidev.z + v.y * roofv.z + v.z * nosev.z)
    }

    public func worldToLocal(_ v: V3) -> V3 {
        V3(v.dot(sidev), v.dot(roofv), v.dot(nosev))
    }
}

/// Rolls then pitches a point the way the player's own rotation moves the world.
public func rotatePointByPlayer(_ pos: V3, roll: Double, pitch: Double) -> V3 {
    var x = pos.x, y = pos.y, z = pos.z
    if abs(roll) > 1e-8 {
        let cr = cos(roll), sr = sin(roll)
        let nx = x * cr - y * sr
        let ny = x * sr + y * cr
        x = nx; y = ny
    }
    if abs(pitch) > 1e-8 {
        let cp = cos(pitch), sp = sin(pitch)
        let ny = y * cp - z * sp
        let nz = y * sp + z * cp
        y = ny; z = nz
    }
    return V3(x, y, z)
}

public enum ViewDir: String, CaseIterable {
    case front = "FRONT", rear = "REAR", left = "LEFT", right = "RIGHT"
}

public func transformForView(_ pos: V3, _ orient: Orientation, _ view: ViewDir) -> (V3, Orientation) {
    if view == .front { return (pos, orient) }
    func map(_ v: V3) -> V3 {
        switch view {
        case .rear: return V3(-v.x, v.y, -v.z)
        case .left: return V3(v.z, v.y, -v.x)
        case .right: return V3(-v.z, v.y, v.x)
        case .front: return v
        }
    }
    return (map(pos), Orientation(sidev: map(orient.sidev), roofv: map(orient.roofv), nosev: map(orient.nosev)))
}

public struct Segment { public var x0, y0, x1, y1: Double }

public func projectShipEdges(_ bp: ShipBlueprint, _ pos: V3, _ orient: Orientation, fov: Double,
                             cx: Double, cy: Double, backfaceCulling: Bool) -> [Segment] {
    if pos.z + bp.sizeRadius < 15.0 { return [] }
    let viewer = orient.worldToLocal(-pos)
    let visible: [Bool] = backfaceCulling
        ? bp.faces.map { f in
            let vx = viewer.x - f.px, vy = viewer.y - f.py, vz = viewer.z - f.pz
            return (f.nx * vx + f.ny * vy + f.nz * vz) > 0.0
        }
        : Array(repeating: true, count: bp.faces.count)
    let world = bp.vertices.map { lv -> V3 in
        let wv = orient.localToWorld(lv)
        return V3(wv.x + pos.x, wv.y + pos.y, wv.z + pos.z)
    }
    let nearZ = 16.0
    var segs: [Segment] = []
    for e in bp.edges {
        if backfaceCulling && e.f0 >= 0 && e.f1 >= 0 {
            let v0 = e.f0 < visible.count ? visible[e.f0] : false
            let v1 = e.f1 < visible.count ? visible[e.f1] : false
            if !v0 && !v1 { continue }
        }
        var a = world[e.v0], b = world[e.v1]
        if a.z < nearZ && b.z < nearZ { continue }
        if a.z < nearZ {
            let t = (nearZ - a.z) / (b.z - a.z)
            a.x += t * (b.x - a.x); a.y += t * (b.y - a.y); a.z = nearZ
        } else if b.z < nearZ {
            let t = (nearZ - b.z) / (a.z - b.z)
            b.x += t * (a.x - b.x); b.y += t * (a.y - b.y); b.z = nearZ
        }
        let px0 = cx + (a.x * fov) / a.z
        let py0 = cy - (a.y * fov) / a.z
        let px1 = cx + (b.x * fov) / b.z
        let py1 = cy - (b.y * fov) / b.z
        if abs(px0) > 2000 && abs(px1) > 2000 { continue }
        if abs(py0) > 2000 && abs(py1) > 2000 { continue }
        segs.append(Segment(x0: px0, y0: py0, x1: px1, y1: py1))
    }
    return segs
}

/// Rust's `f64 as i32`: truncates toward zero, saturates, NaN becomes 0.
@inline(__always) public func asI32(_ v: Double) -> Int {
    if v.isNaN { return 0 }
    if v >= 2147483647.0 { return 2147483647 }
    if v <= -2147483648.0 { return -2147483648 }
    return Int(v)
}
