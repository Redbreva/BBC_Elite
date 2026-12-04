// The 1984 BBC Model B split screen (Mode 4 view, Mode 5 dashboard) and the 1024x992
// Hi-Res vector mode, as in the v1.0 Rust renderer.rs. BBC mode draws into a 256x248
// PixelBuffer; Hi-Res mode draws vectors on a Canvas.

import Foundation

public let colBlack = RGB(0, 0, 0)
public let colWhite = RGB(255, 255, 255)
public let colRed = RGB(245, 28, 28)
public let colDarkRed = RGB(180, 30, 30)
public let colYellow = RGB(252, 244, 32)
public let colGreen = RGB(32, 240, 40)
public let colCyan = RGB(40, 235, 235)
let colSelect = RGB(35, 35, 35)

func f1(_ v: Double) -> String { String(format: "%.1f", v) }
func padR(_ s: String, _ n: Int) -> String { s.count >= n ? s : s + String(repeating: " ", count: n - s.count) }
func padL(_ s: String, _ n: Int) -> String { s.count >= n ? s : String(repeating: " ", count: n - s.count) + s }

public final class Renderer {
    public static let logicalW = 256, logicalH = 248, viewW = 256, viewH = 192, dashY = 192, dashH = 56
    public static let hiW = 1024.0, hiH = 992.0, hiViewW = 1024.0, hiViewH = 768.0, hiDashY = 768.0, hiDashH = 224.0

    public let fb = PixelBuffer(width: Renderer.logicalW, height: Renderer.logicalH)
    public var scanlinesEnabled = true
    public var backfaceCulling = true
    public var phosphorMode = "CLASSIC"   // CLASSIC, GREEN, AMBER
    public var hiresMode = false

    var canvas: Canvas = NullCanvas()
    var game = Rect(0, 0, 1024, 992)
    var s: Double { game.w / Renderer.hiW }

    public init() {}

    /// Sets where the 1024x992 game picture sits on screen for this frame.
    public func begin(canvas: Canvas, gameRect: Rect) {
        self.canvas = canvas
        game = gameRect
    }

    public func tint(_ c: RGB) -> RGB {
        switch phosphorMode {
        case "GREEN": return RGB(UInt8(UInt16(c.r) * 60 / 255), c.g, UInt8(UInt16(c.b) * 90 / 255))
        case "AMBER": return RGB(c.r, UInt8(UInt16(c.g) * 185 / 255), UInt8(UInt16(c.b) * 45 / 255))
        default: return c
        }
    }

    func mp(_ hx: Double, _ hy: Double) -> Pt { Pt(game.x + hx * s, game.y + hy * s) }
    func mr(_ hx: Double, _ hy: Double, _ hw: Double, _ hh: Double) -> Rect {
        Rect(game.x + hx * s, game.y + hy * s, hw * s, hh * s)
    }
    var thin: Double { max(1.5 * s, 1.0) }

    func textDual(_ t: String, _ x: Int, _ y: Int, _ c: RGB, center: Bool = false) {
        if hiresMode {
            canvas.text(t, at: mp(Double(x) * 4, Double(y) * 4), size: 22 * s, color: tint(c), align: center ? .centerTop : .leftTop)
        } else {
            fb.text(t, x, y, c, center: center)
        }
    }

    func textHi(_ t: String, _ hx: Double, _ hy: Double, _ c: RGB, center: Bool = false) {
        canvas.text(t, at: mp(hx, hy), size: 22 * s, color: tint(c), align: center ? .centerTop : .leftTop)
    }

    @discardableResult
    func wrappedDual(_ text: String, _ x: Int, _ y: Int, maxCols: Int, _ c: RGB, lineHeight: Int) -> Int {
        var line = "", cy = y
        for word in text.split(separator: " ", omittingEmptySubsequences: false) {
            let cand = line.isEmpty ? String(word) : line + " " + word
            if cand.count <= maxCols {
                line = cand
            } else {
                textDual(line, x, cy, c)
                cy += lineHeight
                line = String(word)
            }
        }
        if !line.isEmpty {
            textDual(line, x, cy, c)
            cy += lineHeight
        }
        return cy
    }

    func lineDual(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ c: RGB) {
        if hiresMode {
            canvas.line(mp(Double(x0) * 4, Double(y0) * 4), mp(Double(x1) * 4, Double(y1) * 4), width: thin, color: tint(c))
        } else {
            fb.line(asI32(Double(x0)), asI32(Double(y0)), asI32(Double(x1)), asI32(Double(y1)), c)
        }
    }

    func rectDual(_ rx: Int, _ ry: Int, _ rw: Int, _ rh: Int, _ c: RGB, filled: Bool) {
        if hiresMode {
            let r = mr(Double(rx) * 4, Double(ry) * 4, Double(rw) * 4, Double(rh) * 4)
            if filled { canvas.fillRect(r, color: tint(c), corner: 0) }
            else { canvas.strokeRect(r, width: thin, color: tint(c), corner: 0) }
        } else if filled {
            fb.fillRect(rx, ry, rw, rh, c)
        } else {
            fb.strokeRect(rx, ry, rw, rh, c)
        }
    }

    func circleDual(_ cx: Float, _ cy: Float, _ r: Float, _ c: RGB, filled: Bool) {
        if hiresMode {
            let center = mp(Double(cx) * 4, Double(cy) * 4)
            let rad = Double(r) * 4 * s
            if filled { canvas.fillCircle(center, radius: rad, color: tint(c)) }
            else { canvas.strokeCircle(center, radius: rad, width: thin, color: tint(c)) }
        } else {
            fb.circle(asI32(Double(cx)), asI32(Double(cy)), asI32(Double(r)), c, filled: filled)
        }
    }

    public func clearViewport() {
        if hiresMode {
            let vr = mr(0, 0, Renderer.hiViewW, Renderer.hiViewH)
            canvas.fillRect(vr, color: colBlack, corner: 0)
            canvas.strokeRect(vr, width: thin, color: tint(colWhite), corner: 0)
        } else {
            fb.clear(colBlack)
            fb.strokeRect(0, 0, Renderer.logicalW, Renderer.viewH, colWhite)
        }
    }

    func menuHeader(_ title: String) {
        clearViewport()
        textDual(title, 128, 4, colYellow, center: true)
        lineDual(1, 14, 254, 14, colWhite)
    }

    static func sortedBackToFront(_ ships: [ShipInstance]) -> [ShipInstance] {
        ships.sorted { a, b in
            let da = a.pos.x * a.pos.x + a.pos.y * a.pos.y + a.pos.z * a.pos.z
            let db = b.pos.x * b.pos.x + b.pos.y * b.pos.y + b.pos.z * b.pos.z
            return db < da
        }
    }

    // MARK: - Upper viewport: 3D space flight

    public func renderSpaceView(_ bubble: SpaceBubble, _ cmdr: Commander, _ view: ViewDir, firingFrames: Int,
                                rings: [(Double, Double, Double)]?) {
        clearViewport()
        let flash = bubble.energyBombFlash > 0 && asI32(bubble.energyBombFlash * 30) % 2 == 0
        if hiresMode {
            let clip = mr(2, 2, Renderer.hiViewW - 4, Renderer.hiViewH - 4)
            canvas.pushClip(clip)
            let white = tint(colWhite)
            if flash { canvas.fillRect(clip, color: white, corner: 0) }
            let cx = 512.0, cy = 384.0, fov = 512.0
            for star in bubble.stars {
                let (sp, _) = transformForView(star, Orientation(), view)
                if sp.z > 12 {
                    let sx = cx + (sp.x * fov) / sp.z, sy = cy - (sp.y * fov) / sp.z
                    if sx > 2 && sx < Renderer.hiViewW - 2 && sy > 2 && sy < Renderer.hiViewH - 2 {
                        let sz = sp.z < 110 ? 2.5 : 1.5
                        canvas.fillRect(mr(sx, sy, sz, sz), color: white, corner: 0)
                    }
                }
            }
            if !bubble.witchspace {
                celestialHi(bubble.sunPos, bubble.sunRadius, view, sun: true)
                celestialHi(bubble.planetPos, bubble.planetRadius, view, sun: false)
            }
            for ship in Renderer.sortedBackToFront(bubble.ships) {
                let (vp, vo) = transformForView(ship.pos, ship.orient, view)
                for g in projectShipEdges(ship.blueprint, vp, vo, fov: fov, cx: cx, cy: cy, backfaceCulling: backfaceCulling) {
                    canvas.line(mp(g.x0, g.y0), mp(g.x1, g.y1), width: max(1.4 * s, 1), color: white)
                }
                if ship.firingLaserTimer > 0 && vp.z > 20 {
                    let gw = vo.localToWorld(ship.blueprint.vertices[ship.blueprint.gunVertex])
                    let gx = vp.x + gw.x, gy = vp.y + gw.y, gz = max(vp.z + gw.z, 20)
                    let sx = cx + (gx * fov) / gz, sy = cy - (gy * fov) / gz
                    let tx = sx < cx ? 80.0 : 1024 - 80, ty = sy > cy ? 740.0 : 40
                    canvas.line(mp(sx, sy), mp(tx, ty), width: thin, color: white)
                }
            }
            for e in bubble.explosions {
                let (ep, _) = transformForView(e.pos, Orientation(), view)
                if ep.z <= 20 { continue }
                for (o, v) in e.particles {
                    let px = ep.x + o.x + v.x * e.age, py = ep.y + o.y + v.y * e.age, pz = ep.z + o.z + v.z * e.age
                    if pz > 20 {
                        let sx = cx + (px * fov) / pz, sy = cy - (py * fov) / pz
                        if sx > 2 && sx < Renderer.hiViewW - 2 && sy > 2 && sy < Renderer.hiViewH - 2 {
                            canvas.fillRect(mr(sx, sy, 2, 2), color: white, corner: 0)
                        }
                    }
                }
            }
            if let rings = rings {
                for (rx, ry, rr) in rings where rr > 2 {
                    canvas.strokeCircle(mp(rx * 4, ry * 4), radius: rr * 4 * s, width: thin, color: white)
                }
            }
            crosshairsHi(view)
            if firingFrames > 0 { laserBeamsHi(cmdr.laser(view)) }
            canvas.popClip()
        } else {
            fb.setClip((1, 1, Renderer.viewW - 2, Renderer.viewH - 2))
            if flash { fb.fillRect(1, 1, Renderer.viewW - 2, Renderer.viewH - 2, colWhite) }
            let cx = 128.0, cy = 96.0, fov = 128.0
            for star in bubble.stars {
                let (sp, _) = transformForView(star, Orientation(), view)
                if sp.z > 12 {
                    let sx = asI32(cx + (sp.x * fov) / sp.z), sy = asI32(cy - (sp.y * fov) / sp.z)
                    fb.set(sx, sy, colWhite)
                    if sp.z < 110 { fb.set(sx + 1, sy, colWhite) }
                }
            }
            if !bubble.witchspace {
                celestialBBC(bubble.sunPos, bubble.sunRadius, view, sun: true)
                celestialBBC(bubble.planetPos, bubble.planetRadius, view, sun: false)
            }
            for ship in Renderer.sortedBackToFront(bubble.ships) {
                let (vp, vo) = transformForView(ship.pos, ship.orient, view)
                for g in projectShipEdges(ship.blueprint, vp, vo, fov: fov, cx: cx, cy: cy, backfaceCulling: backfaceCulling) {
                    fb.line(asI32(g.x0), asI32(g.y0), asI32(g.x1), asI32(g.y1), colWhite)
                }
                if ship.firingLaserTimer > 0 && vp.z > 20 {
                    let gw = vo.localToWorld(ship.blueprint.vertices[ship.blueprint.gunVertex])
                    let gx = vp.x + gw.x, gy = vp.y + gw.y, gz = max(vp.z + gw.z, 20)
                    let sx = asI32(cx + (gx * fov) / gz), sy = asI32(cy - (gy * fov) / gz)
                    fb.line(sx, sy, sx < 128 ? 20 : 236, sy > 96 ? 185 : 10, colWhite)
                }
            }
            for e in bubble.explosions {
                let (ep, _) = transformForView(e.pos, Orientation(), view)
                if ep.z <= 20 { continue }
                for (o, v) in e.particles {
                    let px = ep.x + o.x + v.x * e.age, py = ep.y + o.y + v.y * e.age, pz = ep.z + o.z + v.z * e.age
                    if pz > 20 { fb.set(asI32(cx + (px * fov) / pz), asI32(cy - (py * fov) / pz), colWhite) }
                }
            }
            if let rings = rings {
                for (rx, ry, rr) in rings where rr > 2 {
                    fb.circle(asI32(rx), asI32(ry), asI32(rr), colWhite, filled: false)
                }
            }
            crosshairsBBC(view)
            if firingFrames > 0 { laserBeamsBBC(cmdr.laser(view)) }
            fb.setClip(nil)
        }
        if view != .front {
            let label = view == .rear ? "REAR VIEW" : view == .left ? "LEFT VIEW" : "RIGHT VIEW"
            textDual(label, 128, 6, colWhite, center: true)
        }
    }

    func celestialBBC(_ pos: V3, _ radius: Double, _ view: ViewDir, sun: Bool) {
        let (vp, _) = transformForView(pos, Orientation(), view)
        if vp.z <= 120 { return }
        let isx = asI32(128 + (vp.x * 128) / vp.z)
        let isy = asI32(96 - (vp.y * 128) / vp.z)
        let isr = asI32((radius * 128) / vp.z)
        if !(2 ... 600).contains(isr) { return }
        if isx + isr < 0 || isx - isr > 256 || isy + isr < 0 || isy - isr > 192 { return }
        if sun {
            for dy in -isr ... isr {
                let py = isy + dy
                if py < 1 || py >= 191 { continue }
                let hw = Int(Double(max(isr * isr - dy * dy, 0)).squareRoot())
                let fringe = (py * 37) & 3
                fb.line(max(isx - hw - fringe, 1), py, min(isx + hw + fringe, 254), py, colWhite)
            }
        } else {
            fb.circle(isx, isy, isr, colWhite, filled: false)
            if isr >= 12 { fb.lowerArc(isx, isy, isr, isr / 3, colWhite) }
        }
    }

    func celestialHi(_ pos: V3, _ radius: Double, _ view: ViewDir, sun: Bool) {
        let (vp, _) = transformForView(pos, Orientation(), view)
        if vp.z <= 120 { return }
        let sx = 512 + (vp.x * 512) / vp.z
        let sy = 384 - (vp.y * 512) / vp.z
        let sr = (radius * 512) / vp.z
        if !(8 ... 2400).contains(sr) { return }
        if sx + sr < 0 || sx - sr > 1024 || sy + sr < 0 || sy - sr > 768 { return }
        let white = tint(colWhite)
        if sun {
            let isy = asI32(sy), isr = asI32(sr)
            for dy in -isr ... isr {
                let py = isy + dy
                if py < 2 || py >= 766 { continue }
                let hw = Double(max(isr * isr - dy * dy, 0)).squareRoot()
                let fringe = Double(((py / 4) * 37) & 3) * 4
                canvas.line(mp(max(sx - hw - fringe, 2), Double(py)), mp(min(sx + hw + fringe, 1022), Double(py)),
                            width: max(1.2 * s, 1), color: white)
            }
        } else {
            canvas.strokeCircle(mp(sx, sy), radius: sr * s, width: thin, color: white)
            if sr >= 48 {
                var prev: Pt?
                for i in 0 ... 48 {
                    let ang = Double(i) * Double.pi / 48
                    let pt = mp(sx + sr * cos(ang), sy + (sr / 3) * sin(ang))
                    if let p0 = prev { canvas.line(p0, pt, width: max(1.3 * s, 1), color: white) }
                    prev = pt
                }
            }
        }
    }

    func crosshairsBBC(_ view: ViewDir) {
        let cx = 128, cy = 96
        switch view {
        case .front:
            fb.line(cx - 12, cy, cx - 4, cy, colWhite); fb.line(cx + 4, cy, cx + 12, cy, colWhite)
            fb.line(cx, cy - 12, cx, cy - 4, colWhite); fb.line(cx, cy + 4, cx, cy + 12, colWhite)
        case .rear:
            fb.line(cx - 10, cy - 6, cx - 4, cy, colWhite); fb.line(cx - 10, cy + 6, cx - 4, cy, colWhite)
            fb.line(cx + 10, cy - 6, cx + 4, cy, colWhite); fb.line(cx + 10, cy + 6, cx + 4, cy, colWhite)
        default:
            fb.strokeRect(cx - 7, cy - 7, 15, 15, colWhite)
            fb.line(cx - 13, cy, cx - 7, cy, colWhite); fb.line(cx + 7, cy, cx + 13, cy, colWhite)
        }
    }

    func crosshairsHi(_ view: ViewDir) {
        let c = tint(colWhite), w = thin, cx = 512.0, cy = 384.0
        func l(_ a: Double, _ b: Double, _ x: Double, _ y: Double) { canvas.line(mp(a, b), mp(x, y), width: w, color: c) }
        switch view {
        case .front:
            l(cx - 48, cy, cx - 16, cy); l(cx + 16, cy, cx + 48, cy)
            l(cx, cy - 48, cx, cy - 16); l(cx, cy + 16, cx, cy + 48)
        case .rear:
            l(cx - 40, cy - 24, cx - 16, cy); l(cx - 40, cy + 24, cx - 16, cy)
            l(cx + 40, cy - 24, cx + 16, cy); l(cx + 40, cy + 24, cx + 16, cy)
        default:
            canvas.strokeRect(mr(cx - 28, cy - 28, 60, 60), width: w, color: c, corner: 0)
            l(cx - 52, cy, cx - 28, cy); l(cx + 28, cy, cx + 52, cy)
        }
    }

    func laserBeamsBBC(_ type: String) {
        fb.line(6, 189, 126, 97, colWhite)
        fb.line(250, 189, 130, 97, colWhite)
        if ["BEAM_LASER", "MILITARY_LASER", "MINING_LASER"].contains(type) {
            fb.line(18, 189, 127, 98, colWhite)
            fb.line(238, 189, 129, 98, colWhite)
        }
    }

    func laserBeamsHi(_ type: String) {
        let c = tint(colWhite), w = max(1.6 * s, 1), cx = 512.0, cy = 384.0, yb = 756.0
        canvas.line(mp(24, yb), mp(cx - 8, cy + 4), width: w, color: c)
        canvas.line(mp(1000, yb), mp(cx + 8, cy + 4), width: w, color: c)
        if ["BEAM_LASER", "MILITARY_LASER", "MINING_LASER"].contains(type) {
            canvas.line(mp(72, yb), mp(cx - 4, cy + 8), width: w, color: c)
            canvas.line(mp(952, yb), mp(cx + 4, cy + 8), width: w, color: c)
        }
    }

    // MARK: - Lower dashboard

    public func renderDashboard(_ bubble: SpaceBubble, _ cmdr: Commander) {
        if hiresMode { dashboardHi(bubble, cmdr) } else { dashboardBBC(bubble, cmdr) }
    }

    static func normalizeSafe(_ v: V3) -> V3 {
        let m = (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot()
        return m < 1e-6 ? V3(0, 0, 1) : V3(v.x / m, v.y / m, v.z / m)
    }

    func missileColour(_ i: Int, _ cmdr: Commander, _ b: SpaceBubble) -> RGB {
        if i == cmdr.missiles - 1 && b.missileState == .locked { return colRed }
        if i == cmdr.missiles - 1 && b.missileState == .seeking { return colYellow }
        return colGreen
    }

    func scannerColour(_ ship: ShipInstance) -> RGB {
        ship.role == "station" ? colGreen : ship.role == "missile" ? colRed : ship.hostile ? colYellow : colWhite
    }

    func dashboardBBC(_ b: SpaceBubble, _ cmdr: Commander) {
        let y0 = Renderer.dashY, dh = Renderer.dashH
        fb.fillRect(0, y0, Renderer.logicalW, dh, colBlack)
        fb.strokeRect(0, y0, Renderer.logicalW, dh, colWhite)
        fb.line(64, y0, 64, y0 + dh - 1, colWhite)
        fb.line(191, y0, 191, y0 + dh - 1, colWhite)

        barBBC("FS", y0 + 4, b.frontShield / 255, left: true, warnLow: true, warnHigh: false, fixed: nil)
        barBBC("AS", y0 + 11, b.aftShield / 255, left: true, warnLow: true, warnHigh: false, fixed: nil)
        barBBC("FU", y0 + 18, Double(cmdr.fuelTenths) / 70, left: true, warnLow: false, warnHigh: false, fixed: colYellow)
        barBBC("CT", y0 + 25, b.cabinTemp / 255, left: true, warnLow: false, warnHigh: true, fixed: nil)
        barBBC("LT", y0 + 32, b.laserTemp / 255, left: true, warnLow: false, warnHigh: true, fixed: nil)
        barBBC("AL", y0 + 39, b.altitude / 255, left: true, warnLow: true, warnHigh: false, fixed: nil)

        fb.text("M", 4, y0 + 46, colYellow, center: false)
        for m in 0 ..< 4 {
            let mx = 18 + m * 11, my = y0 + 47
            if m < cmdr.missiles { fb.fillRect(mx, my, 8, 6, missileColour(m, cmdr, b)) }
            else { fb.strokeRect(mx, my, 8, 6, colRed) }
        }
        if b.ecmTimer > 0 { fb.text("E", 68, y0 + 4, colYellow, center: false) }
        if b.inSafeZone { fb.text("S", 68, y0 + 44, colGreen, center: false) }
        else if b.dockingComputerOn { fb.text("C", 68, y0 + 44, colYellow, center: false) }

        let ccx = 179, ccy = y0 + 11, cr = 8
        fb.circle(ccx, ccy, cr, colWhite, filled: false)
        let t = Renderer.normalizeSafe(b.station?.pos ?? b.planetPos)
        let dx = asI32(Double(ccx) + t.x * Double(cr - 2)), dy = asI32(Double(ccy) - t.y * Double(cr - 2))
        if t.z >= 0 { fb.fillRect(dx - 1, dy - 1, 3, 3, colYellow) } else { fb.strokeRect(dx - 2, dy - 2, 4, 4, colGreen) }

        let scx = 128, scy = y0 + 31, srx = 54, sry = 19
        fb.ellipse(scx, scy, srx, sry, colRed)
        let fovX = asI32(Double(srx) * 0.6), fovY = asI32(Double(sry) * 0.8)
        fb.line(scx, scy, scx - fovX, scy - fovY, colRed)
        fb.line(scx, scy, scx + fovX, scy - fovY, colRed)
        fb.line(scx - srx, scy, scx + srx, scy, colRed)
        let range = 2800.0
        for ship in b.ships {
            var sx = min(max(ship.pos.x / range, -1), 1)
            var sz = min(max(ship.pos.z / range, -1), 1)
            let sy = min(max(ship.pos.y / (range * 0.6), -1), 1)
            let mag = hypot(sx, sz)
            if mag > 0.95 { sx = sx / mag * 0.95; sz = sz / mag * 0.95 }
            let bx = asI32(Double(scx) + sx * Double(srx - 4))
            let by = asI32(Double(scy) - sz * Double(sry - 3))
            let stalk = asI32(sy * 14)
            let hy = min(max(by - stalk, y0 + 3), y0 + dh - 4)
            let c = scannerColour(ship)
            fb.line(bx, by, bx, hy, c)
            fb.fillRect(bx - 1, hy - 1, 3, 2, c)
        }

        barBBC("SP", y0 + 4, b.speed / SpaceBubble.maxSpeed, left: false, warnLow: false, warnHigh: false, fixed: nil)
        tickBBC("RL", y0 + 11, b.rollRate)
        tickBBC("DC", y0 + 18, b.pitchRate)
        for i in 0 ..< 4 {
            let by = y0 + 26 + i * 7
            let fill = min(max((b.energy - Double(3 - i) * 64) / 64, 0), 1)
            fb.text(String(i + 1), 194, by - 1, colRed, center: false)
            fb.strokeRect(204, by, 48, 5, colRed)
            let bw = asI32(fill * 46)
            if bw > 0 { fb.fillRect(205, by + 1, bw, 3, (i < 3 || fill > 0.35) ? colYellow : colRed) }
        }
    }

    func barBBC(_ label: String, _ y: Int, _ ratio0: Double, left: Bool, warnLow: Bool, warnHigh: Bool, fixed: RGB?) {
        let ratio = min(max(ratio0, 0), 1)
        let lx = left ? 3 : 194, bx = left ? 21 : 212, bw = 40
        fb.text(label, lx, y - 1, colRed, center: false)
        fb.fillRect(bx, y, bw, 5, colBlack)
        let fw = asI32(ratio * Double(bw))
        if fw > 0 {
            let c = fixed ?? ((warnLow && ratio < 0.28) || (warnHigh && ratio > 0.75) ? colRed : colYellow)
            fb.fillRect(bx, y, fw, 5, c)
        }
    }

    func tickBBC(_ label: String, _ y: Int, _ v0: Double) {
        let v = min(max(v0, -1), 1)
        fb.text(label, 194, y - 1, colRed, center: false)
        let bx = 212, bw = 40, c = bx + bw / 2
        fb.line(bx, y + 2, bx + bw, y + 2, colRed)
        fb.line(c, y, c, y + 4, colRed)
        let tx = c + asI32(v * Double(bw / 2 - 2))
        fb.line(tx, y, tx, y + 4, colYellow)
        fb.line(tx + 1, y, tx + 1, y + 4, colYellow)
    }

    func dashboardHi(_ b: SpaceBubble, _ cmdr: Commander) {
        let y0 = Renderer.hiDashY, w = Renderer.hiW, h = Renderer.hiDashH
        let thick = max(2 * s, 1), hair = max(1 * s, 1)
        let dash = mr(0, y0, w, h)
        canvas.fillRect(dash, color: colBlack, corner: 0)
        canvas.strokeRect(dash, width: thick, color: tint(colWhite), corner: 0)
        canvas.line(mp(256, y0), mp(256, y0 + h), width: thick, color: tint(colWhite))
        canvas.line(mp(768, y0), mp(768, y0 + h), width: thick, color: tint(colWhite))

        let specs: [(String, Double, Double, Bool, Bool, RGB?)] = [
            ("FS", y0 + 14, b.frontShield / 255, true, false, nil),
            ("AS", y0 + 42, b.aftShield / 255, true, false, nil),
            ("FU", y0 + 70, Double(cmdr.fuelTenths) / 70, false, false, colYellow),
            ("CT", y0 + 98, b.cabinTemp / 255, false, true, nil),
            ("LT", y0 + 126, b.laserTemp / 255, false, true, nil),
            ("AL", y0 + 154, b.altitude / 255, true, false, nil),
        ]
        for (label, gy, val, warnLow, warnHigh, fixed) in specs {
            textHi(label, 16, gy - 2, colRed)
            let ratio = min(max(val, 0), 1)
            canvas.strokeRect(mr(64, gy, 176, 18), width: hair, color: tint(colDarkRed), corner: 0)
            let fw = ratio * 172
            if fw > 0.5 {
                let c = fixed ?? ((warnLow && ratio < 0.28) || (warnHigh && ratio > 0.75) ? colRed : colYellow)
                canvas.fillRect(mr(66, gy + 2, fw, 14), color: tint(c), corner: 0)
            }
        }
        textHi("M", 18, y0 + 182, colYellow)
        for m in 0 ..< 4 {
            let mx = 64 + Double(m) * 44, my = y0 + 184
            canvas.strokeRect(mr(mx, my, 36, 22), width: hair, color: tint(colDarkRed), corner: 0)
            if m < cmdr.missiles {
                canvas.fillRect(mr(mx + 2, my + 2, 32, 18), color: tint(missileColour(m, cmdr, b)), corner: 0)
            }
        }
        if b.ecmTimer > 0 { textHi("E", 272, y0 + 14, colYellow) }
        if b.inSafeZone { textHi("S", 272, y0 + 180, colGreen) }
        else if b.dockingComputerOn { textHi("C", 272, y0 + 180, colYellow) }

        let ccx = 716.0, ccy = y0 + 44, cr = 28.0
        canvas.strokeCircle(mp(ccx, ccy), radius: cr * s, width: max(1.4 * s, 1), color: tint(colWhite))
        let tick = tint(RGB(100, 100, 100))
        canvas.line(mp(ccx - 4, ccy), mp(ccx + 4, ccy), width: hair, color: tick)
        canvas.line(mp(ccx, ccy - 4), mp(ccx, ccy + 4), width: hair, color: tick)
        let t = Renderer.normalizeSafe(b.station?.pos ?? b.planetPos)
        let dot = mp(ccx + t.x * (cr - 6), ccy - t.y * (cr - 6))
        if t.z >= 0 { canvas.fillCircle(dot, radius: 4 * s, color: tint(colYellow)) }
        else { canvas.strokeCircle(dot, radius: 5 * s, width: thick, color: tint(colGreen)) }

        let scx = 512.0, scy = y0 + 124, srx = 216.0, sry = 76.0
        let red = tint(colRed), rw = max(1.4 * s, 1)
        for i in 0 ..< 96 {
            let a0 = Double(i) * 2 * Double.pi / 96, a1 = Double(i + 1) * 2 * Double.pi / 96
            canvas.line(mp(scx + srx * cos(a0), scy + sry * sin(a0)), mp(scx + srx * cos(a1), scy + sry * sin(a1)), width: rw, color: red)
        }
        canvas.line(mp(scx, scy), mp(scx - srx * 0.6, scy - sry * 0.8), width: rw, color: red)
        canvas.line(mp(scx, scy), mp(scx + srx * 0.6, scy - sry * 0.8), width: rw, color: red)
        canvas.line(mp(scx - srx, scy), mp(scx + srx, scy), width: rw, color: red)
        let range = 2800.0
        for ship in b.ships {
            var sx = min(max(ship.pos.x / range, -1), 1)
            var sz = min(max(ship.pos.z / range, -1), 1)
            let sy = min(max(ship.pos.y / (range * 0.6), -1), 1)
            let mag = hypot(sx, sz)
            if mag > 0.95 { sx = sx / mag * 0.95; sz = sz / mag * 0.95 }
            let bx = scx + sx * (srx - 16), by = scy - sz * (sry - 12)
            let hy = min(max(by - sy * 54, y0 + 12), y0 + h - 12)
            let c = tint(scannerColour(ship))
            canvas.line(mp(bx, by), mp(bx, hy), width: thin, color: c)
            canvas.fillRect(mr(bx - 1.5, by - 1.5, 3, 3), color: c, corner: 0)
            if ship.role == "station" {
                canvas.fillPolygon([mp(bx, hy - 6), mp(bx + 6, hy), mp(bx, hy + 6), mp(bx - 6, hy)], color: c)
            } else {
                canvas.fillRect(mr(bx - 3.5, hy - 2.5, 7, 5), color: c, corner: 0)
            }
        }

        textHi("SP", 780, y0 + 14, colRed)
        canvas.strokeRect(mr(830, y0 + 16, 170, 18), width: hair, color: tint(colDarkRed), corner: 0)
        let sp = min(max(b.speed / SpaceBubble.maxSpeed, 0), 1)
        if sp * 166 > 0.5 { canvas.fillRect(mr(832, y0 + 18, sp * 166, 14), color: tint(colYellow), corner: 0) }
        for (label, off, val) in [("RL", 42.0, b.rollRate), ("DC", 70.0, b.pitchRate)] {
            textHi(label, 780, y0 + off, colRed)
            canvas.line(mp(830, y0 + off + 11), mp(1000, y0 + off + 11), width: thick, color: tint(colDarkRed))
            canvas.line(mp(915, y0 + off + 4), mp(915, y0 + off + 18), width: thick, color: tint(colDarkRed))
            let x = 915 + min(max(val, -1), 1) * 78
            canvas.line(mp(x, y0 + off + 3), mp(x, y0 + off + 19), width: max(3 * s, 1.5), color: tint(colYellow))
        }
        for i in 0 ..< 4 {
            let by = y0 + 104 + Double(i) * 28
            let fill = min(max((b.energy - Double(3 - i) * 64) / 64, 0), 1)
            textHi(String(i + 1), 784, by + 1, colRed)
            canvas.strokeRect(mr(830, by, 170, 20), width: hair, color: tint(colDarkRed), corner: 0)
            if fill * 166 > 0.5 {
                canvas.fillRect(mr(832, by + 2, fill * 166, 16), color: tint((i < 3 || fill > 0.35) ? colYellow : colRed), corner: 0)
            }
        }
    }

    // MARK: - Menu screens

    func shipWireframe(_ bp: ShipBlueprint, _ pos: V3, _ o: Orientation, hiFov: Double, hiCx: Double, hiCy: Double,
                       hiClip: Rect?, bbcFov: Double, bbcCx: Double, bbcCy: Double, bbcClip: (Int, Int, Int, Int)?) {
        if hiresMode {
            if let c = hiClip { canvas.pushClip(mr(c.x, c.y, c.w, c.h)) }
            let white = tint(colWhite)
            for g in projectShipEdges(bp, pos, o, fov: hiFov, cx: hiCx, cy: hiCy, backfaceCulling: backfaceCulling) {
                canvas.line(mp(g.x0, g.y0), mp(g.x1, g.y1), width: thin, color: white)
            }
            if hiClip != nil { canvas.popClip() }
        } else {
            if let c = bbcClip { fb.setClip(c) }
            for g in projectShipEdges(bp, pos, o, fov: bbcFov, cx: bbcCx, cy: bbcCy, backfaceCulling: backfaceCulling) {
                fb.line(asI32(g.x0), asI32(g.y0), asI32(g.x1), asI32(g.y1), colWhite)
            }
            if bbcClip != nil { fb.setClip(nil) }
        }
    }

    public func renderTitle(_ bp: ShipBlueprint, _ pos: V3, _ o: Orientation, controller: String, banner: String) {
        clearViewport()
        textDual("--- E L I T E ---", 128, 5, colYellow, center: true)
        lineDual(1, 15, 254, 15, colWhite)
        shipWireframe(bp, pos, o, hiFov: 512, hiCx: 512, hiCy: 360, hiClip: Rect(4, 64, Renderer.hiViewW - 8, 480),
                      bbcFov: 128, bbcCx: 128, bbcCy: 90, bbcClip: (1, 16, Renderer.logicalW - 2, Renderer.viewH - 18))
        textDual(bp.name.uppercased(), 128, 138, colGreen, center: true)
        textDual("ACORNSOFT 1984 BELL & BRABEN", 128, 150, colWhite, center: true)
        if !controller.isEmpty {
            textDual(controller.lowercased().contains("xbox") ? "XBOX CONTROLLER READY - PRESS A" : "PS5 CONTROLLER READY - PRESS X",
                     128, 162, colYellow, center: true)
        } else {
            textDual("PRESS SPACE/FIRE OR Y TO LOAD", 128, 162, colYellow, center: true)
        }
        if !banner.isEmpty {
            textDual(banner, 128, 176, colYellow, center: true)
        } else {
            textDual("TAB: LAB  F10: LOAD  " + (hiresMode ? "F12: BBC" : "F12: HI-RES"), 128, 176, colCyan, center: true)
        }
    }

    public func renderStatus(_ cmdr: Commander, _ sys: PlanetarySystem, _ target: PlanetarySystem, condition: String) {
        menuHeader("COMMANDER \(cmdr.name)")
        var y = 20
        textDual("Present System  : \(capitalizeWord(sys.name))", 6, y, colWhite); y += 10
        textDual("Hyperspace Syst : \(capitalizeWord(target.name))", 6, y, colWhite); y += 10
        let cc = (condition == "DOCKED" || condition == "GREEN") ? colGreen : condition == "YELLOW" ? colYellow : colRed
        textDual("Condition       : \(capitalizeWord(condition))", 6, y, cc); y += 10
        textDual("Fuel            : \(f1(Double(cmdr.fuelTenths) / 10)) Light Years", 6, y, colWhite); y += 10
        textDual("Cash            : \(cmdr.creditsStr) Cr", 6, y, colYellow); y += 10
        textDual("Legal Status    : \(cmdr.legalString)", 6, y, colWhite); y += 10
        textDual("Rating          : \(cmdr.ratingString)", 6, y, colGreen); y += 13
        textDual("EQUIPMENT:", 6, y, colYellow); y += 10
        var eq: [String] = []
        for v in ViewDir.allCases {
            let l = cmdr.laser(v)
            if l != "NONE" { eq.append("\(capitalizeWord(v.rawValue)) \(laserDisplayName(l)) Laser") }
        }
        if cmdr.largeCargoBay { eq.append("Large Cargo Bay") }
        if cmdr.ecmSystem { eq.append("E.C.M. System") }
        if cmdr.fuelScoops { eq.append("Fuel Scoops") }
        if cmdr.escapeCapsule { eq.append("Escape Capsule") }
        if cmdr.energyBomb { eq.append("Energy Bomb") }
        if cmdr.navalEnergyUnit { eq.append("Naval Energy Unit") } else if cmdr.extraEnergyUnit { eq.append("Extra Energy Unit") }
        if cmdr.dockingComputer { eq.append("Docking Computers") }
        if cmdr.galacticHyperdrive { eq.append("Galactic Hyperdrive") }
        for line in eq.prefix(7) {
            textDual(" - \(line)", 8, y, colWhite)
            y += 9
        }
    }

    public func renderSystemData(_ sys: PlanetarySystem) {
        menuHeader("DATA ON \(sys.name)")
        var y = 22
        textDual("Economy   : \(sys.economyName)", 6, y, colWhite); y += 12
        textDual("Government: \(sys.governmentName)", 6, y, colWhite); y += 12
        textDual("Tech.Level: \(sys.displayTechLevel)", 6, y, colWhite); y += 12
        textDual("Population: \(f1(Double(sys.population) / 10)) Billion", 6, y, colWhite); y += 12
        textDual("          (\(sys.species))", 6, y, colYellow); y += 12
        textDual("Gross Prod: \(sys.productivity) M CR", 6, y, colWhite); y += 12
        textDual("Av.Radius : \(sys.radius) km", 6, y, colWhite); y += 16
        wrappedDual(sys.description, 6, y, maxCols: 30, colGreen, lineHeight: 10)
    }

    public func renderMarket(_ sys: PlanetarySystem, _ cmdr: Commander, mode: String, selected: Int, quantities: [Int]) {
        let title: String
        if hiresMode {
            switch mode {
            case "BUY": title = "BUY CARGO (CASH: \(cmdr.creditsStr) Cr  FREE: \(cmdr.cargoTonnesFree)t)"
            case "SELL": title = "SELL CARGO (CASH: \(cmdr.creditsStr) Cr  FREE: \(cmdr.cargoTonnesFree)t)"
            default: title = "\(sys.name) MARKET PRICES"
            }
        } else {
            switch mode {
            case "BUY": title = "BUY CARGO (\(cmdr.creditsStr) Cr)"
            case "SELL": title = "SELL CARGO (FREE: \(cmdr.cargoTonnesFree)t)"
            default: title = "\(sys.name) MARKET PRICES"
            }
        }
        menuHeader(title)
        textDual("COMMODITY     PRICE  AVAIL HOLD", 4, 17, colYellow)
        let prices = generateMarket(sys, fluctuation: cmdr.marketFluct).prices
        var y = 27
        for (idx, item) in commodities.enumerated() {
            let sel = (mode == "BUY" || mode == "SELL") && idx == selected
            if sel { rectDual(2, y - 1, 252, 9, colSelect, filled: true) }
            let p = String(format: "%5.1f", Double(prices[idx]) / 10)
            let q = quantities[idx] > 0 ? String(format: "%2d", quantities[idx]) + padR(item.unitStr, 2) : "  - "
            let h = cmdr.cargo[idx] > 0 ? String(format: "%2d", cmdr.cargo[idx]) + item.unitStr : " -"
            let line = (sel ? ">" : " ") + padR(item.name, 12) + p + "  " + q + "  " + h
            textDual(String(line.prefix(31)), 3, y, sel ? colGreen : colWhite)
            y += 9
        }
        if mode == "BUY" || mode == "SELL" {
            textDual(mode == "BUY" ? "X/RET/RIGHT: BUY 1  LEFT: SELL" : "X/RET: SELL ALL  LEFT: SELL 1", 128, 182, colYellow, center: true)
        }
    }

    public func renderInventory(_ cmdr: Commander) {
        menuHeader("INVENTORY")
        var y = 22
        textDual("Fuel : \(f1(Double(cmdr.fuelTenths) / 10)) Light Years", 8, y, colWhite); y += 11
        textDual("Cash : \(cmdr.creditsStr) Cr", 8, y, colYellow); y += 14
        textDual("Cargo Bay (\(cmdr.cargoTonnesUsed)/\(cmdr.cargoCapacity)t used):", 8, y, colGreen); y += 12
        var any = false
        for (idx, qty) in cmdr.cargo.enumerated() where qty > 0 && idx < commodities.count {
            any = true
            let g = commodities[idx]
            textDual(" " + padR(g.name, 15) + " " + String(format: "%3d", qty) + " " + g.unitStr, 10, y, colWhite)
            y += 10
        }
        if !any { textDual(" None", 10, y, colWhite) }
    }

    public static func availableEquipment(techLevel: Int) -> [EquipmentItem] {
        equipmentCatalog.filter { $0.techLevel <= techLevel || $0.key == "FUEL" || $0.key == "MISSILE" }
    }

    public func renderEquip(_ sys: PlanetarySystem, _ cmdr: Commander, selected: Int, laserPrompt: String?) {
        menuHeader("EQUIP SHIP (CASH: \(cmdr.creditsStr) Cr)")
        var y = 20
        for (idx, item) in Renderer.availableEquipment(techLevel: sys.displayTechLevel).enumerated() {
            let sel = idx == selected
            if sel { rectDual(2, y - 1, 252, 10, colSelect, filled: true) }
            let label: String, cost: String
            if item.key == "FUEL" {
                let needed = max(cmdr.maxFuelTenths - cmdr.fuelTenths, 0)
                label = "Fuel (+\(f1(Double(needed) / 10)) LY)"
                cost = String(format: "%6.1f", Double(needed * item.price) / 10)
            } else {
                label = item.name
                cost = String(format: "%6.1f", Double(item.price) / 10)
            }
            textDual((sel ? ">" : " ") + padR(label, 21) + cost + " Cr", 4, y, sel ? colGreen : colWhite)
            y += 11
        }
        if let p = laserPrompt {
            rectDual(14, 148, 228, 36, colBlack, filled: true)
            rectDual(14, 148, 228, 36, colYellow, filled: false)
            textDual("MOUNT \(p):", 128, 154, colYellow, center: true)
            textDual("D-PAD / 1:FR 2:RR 3:LF 4:RT", 128, 168, colWhite, center: true)
        } else {
            textDual("UP/DN: SELECT  X/RETURN: FIT", 128, 181, colYellow, center: true)
        }
    }

    public func renderShortChart(_ galaxy: [PlanetarySystem], _ cmdr: Commander, cursorX: Double, cursorY: Double) {
        menuHeader("SHORT RANGE CHART")
        let curr = galaxy[cmdr.currSystem], target = galaxy[cmdr.targetSystem]
        let ccx: Float = 128, ccy: Float = 94, scx: Float = 3.2, scy: Float = 1.6
        if !hiresMode { fb.setClip((2, 16, 252, 156)) }
        let fuelPx = (Float(cmdr.fuelTenths) / 4) * scx
        if fuelPx > 2 { circleDual(ccx, ccy, fuelPx, colGreen, filled: false) }
        for sys in galaxy {
            let dx = sys.x - curr.x, dy = sys.y - curr.y
            if abs(dx) <= 38 && abs(dy) <= 46 {
                let sx = ccx + Float(dx) * scx, sy = ccy + Float(dy) * scy
                circleDual(sx, sy, sys.economy <= 2 ? 2 : 1, colYellow, filled: true)
                textDual(capitalizeWord(sys.name), asI32(Double(sx)) + 4, asI32(Double(sy)) - 4, colWhite)
            }
        }
        lineDual(ccx - 5, ccy, ccx + 5, ccy, colRed)
        lineDual(ccx, ccy - 5, ccx, ccy + 5, colRed)
        let tx = ccx + Float(cursorX - Double(curr.x)) * scx
        let ty = ccy + Float(cursorY - Double(curr.y)) * scy
        lineDual(tx - 7, ty, tx + 7, ty, colWhite)
        lineDual(tx, ty - 7, tx, ty + 7, colWhite)
        if !hiresMode { fb.setClip(nil) }
        let dist = distanceBetween(curr, target)
        lineDual(1, 173, 254, 173, colWhite)
        textDual("\(capitalizeWord(target.name))  Distance: \(f1(Double(dist) / 10)) LY", 8, 178, colYellow)
    }

    public func renderLongChart(_ galaxy: [PlanetarySystem], _ cmdr: Commander, cursorX: Double, cursorY: Double, search: String) {
        menuHeader("GALACTIC CHART \(cmdr.galaxyNum)")
        let curr = galaxy[cmdr.currSystem], target = galaxy[cmdr.targetSystem]
        let y0 = 18
        for sys in galaxy {
            let sx = sys.x, sy = y0 + sys.y / 2
            if hiresMode { canvas.fillRect(mr(Double(sx) * 4, Double(sy) * 4, 2.5, 2.5), color: tint(colWhite), corner: 0) }
            else { fb.set(sx, sy, colWhite) }
        }
        let csx = Float(curr.x), csy = Float(y0 + curr.y / 2)
        let fuelR = Float(cmdr.fuelTenths) / 4
        if fuelR > 1 { circleDual(csx, csy, fuelR, colGreen, filled: false) }
        let tx = Float(min(max(cursorX, 2), 253))
        let ty = Float(y0) + Float(min(max(cursorY / 2, 0), 127))
        lineDual(tx - 5, ty, tx + 5, ty, colYellow)
        lineDual(tx, ty - 5, tx, ty + 5, colYellow)
        lineDual(1, 150, 254, 150, colWhite)
        let dist = distanceBetween(curr, target)
        textDual("\(capitalizeWord(target.name)) (\(f1(Double(dist) / 10)) LY) TL:\(target.displayTechLevel)", 6, 155, colYellow)
        if !search.isEmpty { textDual("FIND PLANET: \(search)_", 6, 170, colGreen) }
        else { textDual("STICK/ARROWS: MOVE  O: FIND", 6, 170, colWhite) }
    }

    public func renderSaveLoad(_ saves: [String], selected: Int, status: String) {
        menuHeader("COMMANDER DISC CATALOGUE")
        var y = 22
        textDual("SELECT COMMANDER TO LOAD/SAVE:", 8, y, colYellow); y += 14
        for (idx, f) in saves.enumerated() {
            let sel = idx == selected
            if sel { rectDual(4, y - 1, 248, 11, colSelect, filled: true) }
            textDual((sel ? "> " : "  ") + f, 8, y, sel ? colGreen : colWhite)
            y += 12
        }
        textDual("X/RETURN: LOAD   S: SAVE CURRENT", 128, 160, colYellow, center: true)
        textDual("N: RESET NEW JAMESON AT LAVE", 128, 172, colWhite, center: true)
        if !status.isEmpty { textDual(status, 128, 182, colGreen, center: true) }
    }

    public func renderLab(selected: Int, shipCode: String, orient: Orientation, fpsMode: String, controller: String) {
        menuHeader("BBC ELITE EXPERIMENT LAB")
        let bp = ShipBlueprint.named(shipCode)
        let pos = V3(48, 12, max(bp.sizeRadius * 2.2, 190))
        shipWireframe(bp, pos, orient, hiFov: 512, hiCx: 185 * 4, hiCy: 78 * 4, hiClip: Rect(480, 70, 520, 500),
                      bbcFov: 128, bbcCx: 185, bbcCy: 78, bbcClip: nil)
        let options = [
            "1. Ship: \(bp.name)",
            "2. Spawn Ship Ahead",
            "3. +5000 Cr & Full Kit",
            "4. Refill Fuel/Shields",
            "5. Hidden-Line: \(backfaceCulling ? "ON" : "OFF")",
            "6. Timing: \(fpsMode)",
            "7. Monitor: \(phosphorMode)",
            "8. Graphics: \(hiresMode ? "HI-RES VECTOR (F12)" : "BBC 1984 (F12)")",
            "9. Jump to Witchspace",
            "0. Dock Immediately",
        ]
        var y = 20
        for (idx, t) in options.enumerated() {
            let sel = idx == selected
            textDual((sel ? ">" : " ") + String(t.prefix(24)), 4, y, sel ? colGreen : idx == 0 ? colYellow : colWhite)
            y += 12
        }
        lineDual(1, 146, 254, 146, colWhite)
        textDual("V:\(bp.vertices.count) E:\(bp.edges.count) F:\(bp.faces.count) SPD:\(asI32(bp.maxSpeed))", 6, 151, colGreen)
        textDual(controller.isEmpty ? "PAD: CONNECT PS5/XBOX PAD" : "PAD: \(String(controller.prefix(22)))", 6, 164, colYellow)
        textDual("L/R: CHANGE SHIP  X/RET: APPLY", 6, 177, colWhite)
    }

    public func renderMission(title: String, lines: [String], ship: ShipBlueprint?, orient: Orientation) {
        menuHeader(title)
        if let bp = ship {
            shipWireframe(bp, V3(0, 26, 210), orient, hiFov: 512, hiCx: 512, hiCy: 248, hiClip: nil,
                          bbcFov: 128, bbcCx: 128, bbcCy: 62, bbcClip: nil)
        }
        var y = ship != nil ? 96 : 26
        for l in lines { y = wrappedDual(l, 6, y, maxCols: 30, colYellow, lineHeight: 10) + 2 }
        textDual("PRESS SPACE OR X TO CONTINUE", 128, 180, colGreen, center: true)
    }

    public func renderBanner(_ message: String) {
        if message.isEmpty { return }
        textDual(message, 128, 174, colYellow, center: true)
    }

    /// The BBC screen blown up 4x (1024x992 RGBA) with CRT scanlines and the phosphor tint.
    public func bbcImageRGBA() -> [UInt8] {
        let w = Renderer.logicalW * 4, h = Renderer.logicalH * 4
        var out = [UInt8](repeating: 255, count: w * h * 4)
        out.withUnsafeMutableBufferPointer { o in
            for ly in 0 ..< Renderer.logicalH {
                for lx in 0 ..< Renderer.logicalW {
                    let c = tint(fb.pixels[ly * Renderer.logicalW + lx])
                    for dy in 0 ..< 4 {
                        let row = (scanlinesEnabled && dy == 0) ? RGB(12, 12, 12) : c
                        var off = ((ly * 4 + dy) * w + lx * 4) * 4
                        for _ in 0 ..< 4 {
                            o[off] = row.r; o[off + 1] = row.g; o[off + 2] = row.b; o[off + 3] = 255
                            off += 4
                        }
                    }
                }
            }
        }
        return out
    }
}
