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

    // The Hi-Res dashboard: full-word labels, graduated bars, labelled lamps, and the scanner as a
    // solid platform seen from above and behind (a perspective grid, range rings and a thick front edge).
    // Laid out on the 1024-wide picture: left panel 0-300, scanner 302-722, right panel 724-1024.

    static let dashLabel = RGB(255, 90, 72), dashEdge = RGB(138, 32, 24), dashTick = RGB(58, 16, 12)

    /// A point on the scanner's plane (u across, w forward, both -1...1) in picture units; dy drops it.
    static func scanPoint(_ u: Double, _ w: Double, _ dy: Double = 0) -> (Double, Double) {
        let d = 1 + 0.22 * w
        return (512 + 192 * u / d, Renderer.hiDashY + 98 - 71 * w / d + dy)
    }

    static func scanCircle(_ r: Double, _ dy: Double = 0, n: Int = 96) -> [(Double, Double)] {
        (0 ..< n).map { i in
            let a = 2 * Double.pi * Double(i) / Double(n)
            return scanPoint(r * sin(a), r * cos(a), dy)
        }
    }

    static func scanLine(_ a: (Double, Double), _ b: (Double, Double), n: Int = 16) -> [(Double, Double)] {
        (0 ... n).map { i in
            let t = Double(i) / Double(n)
            return scanPoint(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
        }
    }

    /// The scanner's fixed lines, worked out once.
    static let scanGrid: [[(Double, Double)]] = {
        var lines: [[(Double, Double)]] = []
        for k in [-0.75, -0.5, -0.25, 0.25, 0.5, 0.75] {
            let h = (1 - k * k).squareRoot()
            lines.append(Renderer.scanLine((k, -h), (k, h)))
            lines.append(Renderer.scanLine((-h, k), (h, k)))
        }
        return lines
    }()

    func polyline(_ pts: [(Double, Double)], width: Double, color: RGB, closed: Bool = false) {
        guard pts.count > 1 else { return }
        let c = tint(color)
        for i in 1 ..< pts.count { canvas.line(mp(pts[i - 1].0, pts[i - 1].1), mp(pts[i].0, pts[i].1), width: width, color: c) }
        if closed { canvas.line(mp(pts[pts.count - 1].0, pts[pts.count - 1].1), mp(pts[0].0, pts[0].1), width: width, color: c) }
    }

    func dashText(_ t: String, _ hx: Double, _ hy: Double, size: Double, _ c: RGB, center: Bool = false) {
        canvas.text(t, at: mp(hx, hy), size: size * s, color: tint(c), align: center ? .centerTop : .leftTop)
    }

    /// A labelled bar with tick marks every tenth.
    func dashBar(_ label: String, _ x: Double, _ rowY: Double, _ ratio0: Double, _ fill: RGB) {
        let hair = max(1 * s, 1)
        dashText(label, x, rowY + 3, size: 14, Renderer.dashLabel)
        let bx = x + 112, by = rowY + 4, bw = 160.0, bh = 14.0
        for k in 1 ..< 10 {
            let tx = bx + bw * Double(k) / 10
            canvas.line(mp(tx, by + 1), mp(tx, by + bh - 1), width: hair, color: tint(Renderer.dashTick))
        }
        let ratio = min(max(ratio0, 0), 1)
        if ratio * (bw - 2) > 0.5 { canvas.fillRect(mr(bx + 1, by + 1, ratio * (bw - 2), bh - 2), color: tint(fill), corner: 0) }
        canvas.strokeRect(mr(bx, by, bw, bh), width: hair, color: tint(Renderer.dashEdge), corner: 0)
    }

    /// ROLL and DIVE/CLIMB: a centred track with a yellow marker.
    func dashDial(_ label: String, _ x: Double, _ rowY: Double, _ v: Double) {
        dashText(label, x, rowY + 3, size: 14, Renderer.dashLabel)
        let bx = x + 112, mid = rowY + 11
        canvas.fillRect(mr(bx, mid - 1, 160, 2), color: tint(Renderer.dashEdge), corner: 0)
        canvas.fillRect(mr(bx + 79, rowY + 5, 2, 12), color: tint(Renderer.dashEdge), corner: 0)
        canvas.fillRect(mr(bx + 78 + min(max(v, -1), 1) * 76, rowY + 4, 4, 14), color: tint(colYellow), corner: 0)
    }

    func dashLamp(_ name: String, _ x: Double, on: Bool, _ c: RGB) {
        let r = mr(x, Renderer.hiDashY + 10, 44, 16)
        let dim = RGB(UInt8(Double(c.r) * 0.22), UInt8(Double(c.g) * 0.22), UInt8(Double(c.b) * 0.22))
        canvas.fillRect(r, color: tint(on ? dim : RGB(17, 17, 17)), corner: 3 * s)
        canvas.strokeRect(r, width: max(1 * s, 1), color: tint(on ? c : RGB(68, 68, 68)), corner: 3 * s)
        canvas.text(name, at: mp(x + 22, Renderer.hiDashY + 18), size: 10 * s, color: tint(on ? c : RGB(102, 102, 102)), align: .centerCenter)
    }

    func dashboardHi(_ b: SpaceBubble, _ cmdr: Commander) {
        let y0 = Renderer.hiDashY, w = Renderer.hiW, h = Renderer.hiDashH
        let thick = max(2 * s, 1)
        canvas.fillRect(mr(0, y0, w, h), color: colBlack, corner: 0)
        canvas.strokeRect(mr(0, y0, w, h), width: thick, color: tint(colWhite), corner: 0)
        canvas.line(mp(301, y0), mp(301, y0 + h), width: thick, color: tint(colWhite))
        canvas.line(mp(723, y0), mp(723, y0 + h), width: thick, color: tint(colWhite))

        // Left panel
        let rows = (0 ..< 7).map { y0 + 11 + Double($0) * 28 }
        let left: [(String, Double, Bool, Bool, RGB?)] = [
            ("FORE SHIELD", b.frontShield / 255, true, false, nil),
            ("AFT SHIELD", b.aftShield / 255, true, false, nil),
            ("FUEL", Double(cmdr.fuelTenths) / 70, false, false, colYellow),
            ("CABIN TEMP", b.cabinTemp / 255, false, true, nil),
            ("LASER TEMP", b.laserTemp / 255, false, true, nil),
            ("ALTITUDE", b.altitude / 255, true, false, nil),
        ]
        for (i, (label, val, warnLow, warnHigh, fixed)) in left.enumerated() {
            let ratio = min(max(val, 0), 1)
            let c = fixed ?? ((warnLow && ratio < 0.28) || (warnHigh && ratio > 0.75) ? colRed : colYellow)
            dashBar(label, 14, rows[i], ratio, c)
        }
        dashText("MISSILES", 14, rows[6] + 3, size: 14, Renderer.dashLabel)
        for m in 0 ..< 4 {
            let r = mr(126 + Double(m) * 42, rows[6] + 4, 36, 14)
            if m < cmdr.missiles { canvas.fillRect(r, color: tint(missileColour(m, cmdr, b)), corner: 6 * s) }
            canvas.strokeRect(r, width: max(1 * s, 1), color: tint(Renderer.dashEdge), corner: 6 * s)
        }

        // Right panel
        dashBar("SPEED", 738, rows[0], b.speed / SpaceBubble.maxSpeed, colYellow)
        dashDial("ROLL", 738, rows[1], b.rollRate)
        dashDial("DIVE/CLIMB", 738, rows[2], b.pitchRate)
        for i in 0 ..< 4 {
            let fill = min(max((b.energy - Double(3 - i) * 64) / 64, 0), 1)
            dashBar("ENERGY \(i + 1)", 738, rows[3 + i], fill, (i < 3 || fill > 0.35) ? colYellow : colRed)
        }

        // Scanner: the platform's thick front edge, shaded from mid red to near black
        let depth = 15.0, steps = 6
        let n = 96
        let front = (0 ... n).filter { cos(2 * Double.pi * Double($0) / Double(n)) <= 0.02 }
        func arc(_ dy: Double) -> [(Double, Double)] {
            front.map { i in
                let a = 2 * Double.pi * Double(i) / Double(n)
                return Renderer.scanPoint(sin(a), cos(a), dy)
            }
        }
        for k in 0 ..< steps {
            let t = Double(k) / Double(steps - 1)
            let c = RGB(UInt8(122 - 96 * t), UInt8(26 - 21 * t), UInt8(16 - 12 * t))
            let top = arc(depth * Double(k) / Double(steps)), bot = arc(depth * Double(k + 1) / Double(steps))
            canvas.fillPolygon((top + bot.reversed()).map { mp($0.0, $0.1) }, color: tint(c))
        }
        polyline(arc(depth), width: max(1 * s, 1), color: RGB(130, 20, 16))
        // The surface: a glow, warmest in the middle
        for k in 0 ..< 10 {
            let t = Double(k) / 9
            let c = RGB(UInt8(10 + 48 * t), UInt8(1 + 12 * t), UInt8(1 + 7 * t))
            canvas.fillPolygon(Renderer.scanCircle(1 - 0.78 * t).map { mp($0.0, $0.1) }, color: tint(c))
        }
        let hair = max(1 * s, 1)
        for l in Renderer.scanGrid { polyline(l, width: hair, color: RGB(74, 18, 12)) }
        polyline(Renderer.scanLine((0, -1), (0, 1)), width: hair, color: RGB(110, 26, 18))
        polyline(Renderer.scanLine((-1, 0), (1, 0)), width: hair, color: RGB(110, 26, 18))
        polyline(Renderer.scanCircle(1.0 / 3), width: hair, color: RGB(138, 32, 24), closed: true)
        polyline(Renderer.scanCircle(2.0 / 3), width: hair, color: RGB(138, 32, 24), closed: true)
        polyline(Renderer.scanCircle(1), width: max(1.4 * s, 1), color: RGB(192, 24, 24), closed: true)
        polyline(arc(0), width: max(2 * s, 1), color: RGB(255, 90, 64))
        let cone = 52.0 * Double.pi / 180, rw = max(1.4 * s, 1)
        polyline(Renderer.scanLine((0, 0), (-sin(cone), cos(cone))), width: rw, color: colRed)
        polyline(Renderer.scanLine((0, 0), (sin(cone), cos(cone))), width: rw, color: colRed)
        let o = Renderer.scanPoint(0, 0)
        canvas.fillPolygon([mp(o.0 - 6, o.1 + 4), mp(o.0, o.1 - 8), mp(o.0 + 6, o.1 + 4)], color: tint(RGB(230, 230, 230)))

        // Contacts: a shadow on the plate, a stalk up (or down) to the marker; further ones smaller
        let range = 2800.0
        for ship in b.ships {
            var u = min(max(ship.pos.x / range, -1), 1)
            var fw = min(max(ship.pos.z / range, -1), 1)
            let up = min(max(ship.pos.y / (range * 0.6), -1), 1)
            let mag = hypot(u, fw)
            if mag > 0.95 { u = u / mag * 0.95; fw = fw / mag * 0.95 }
            let base = Renderer.scanPoint(u, fw), k = 1 / (1 + 0.22 * fw)
            let tipY = min(max(base.1 - up * 44 * k, y0 + 8), y0 + h - 8)
            let col = scannerColour(ship)
            let shade = RGB(UInt8(Double(col.r) * 0.45), UInt8(Double(col.g) * 0.45), UInt8(Double(col.b) * 0.45))
            canvas.fillPolygon((0 ..< 12).map { i -> Pt in
                let a = 2 * Double.pi * Double(i) / 12
                return mp(base.0 + 5 * k * cos(a), base.1 + 2 * k * sin(a))
            }, color: tint(shade))
            canvas.line(mp(base.0, base.1), mp(base.0, tipY), width: max(1.5 * s, 1), color: tint(col))
            if ship.role == "station" {
                let d = 7 * k
                canvas.fillPolygon([mp(base.0, tipY - d), mp(base.0 + d, tipY), mp(base.0, tipY + d), mp(base.0 - d, tipY)], color: tint(col))
            } else if ship.role == "missile" {
                canvas.fillRect(mr(base.0 - 4 * k, tipY - 2 * k, 8 * k, 4 * k), color: tint(col), corner: 0)
            } else {
                canvas.fillRect(mr(base.0 - 5 * k, tipY - 3.5 * k, 10 * k, 7 * k), color: tint(col), corner: 0)
            }
        }

        // Lamps, top left of the scanner
        dashLamp("ECM", 312, on: b.ecmTimer > 0, colYellow)
        dashLamp("SAFE", 362, on: b.inSafeZone, colGreen)
        dashLamp("DOCK", 412, on: b.dockingComputerOn, colYellow)

        // Compass, top right of the scanner
        let ccx = 684.0, ccy = y0 + 38, cr = 24.0
        canvas.fillCircle(mp(ccx, ccy), radius: cr * s, color: tint(RGB(8, 8, 8)))
        canvas.strokeCircle(mp(ccx, ccy), radius: cr * s, width: max(1.4 * s, 1), color: tint(RGB(230, 230, 230)))
        let tick = tint(RGB(85, 85, 85))
        canvas.line(mp(ccx - 6, ccy), mp(ccx + 6, ccy), width: hair, color: tick)
        canvas.line(mp(ccx, ccy - 6), mp(ccx, ccy + 6), width: hair, color: tick)
        let t = Renderer.normalizeSafe(b.station?.pos ?? b.planetPos)
        let dot = mp(ccx + t.x * (cr - 6), ccy - t.y * (cr - 6))
        if t.z >= 0 { canvas.fillCircle(dot, radius: 3.6 * s, color: tint(colYellow)) }
        else { canvas.strokeCircle(dot, radius: 4.5 * s, width: thick, color: tint(colGreen)) }
        dashText(b.station != nil ? "STATION" : "PLANET", ccx, ccy + 28, size: 9, RGB(154, 154, 154), center: true)
    }


    // MARK: - Hi-Res text screens
    // Real columns across the full width and larger type (26 pt), with label/value pages, a turning
    // planet on Data on System and your Cobra Mk III on Status. The BBC versions are above.

    /// Frames drawn on the Hi-Res text screens, for the turning planet and ship.
    var hiAnim = 0.0

    static let illegalGoods: Set<String> = ["Slaves", "Narcotics", "Firearms"]
    static let hiLabel = RGB(252, 244, 32), hiRule = RGB(58, 58, 58), hiIllegal = RGB(224, 112, 94)

    /// Menlo's advance is 0.602 of its size, so text widths are known without measuring.
    static func textWidth(_ t: String, _ size: Double) -> Double { Double(t.count) * size * 0.602 }

    func hiText(_ t: String, _ hx: Double, _ hy: Double, _ size: Double, _ c: RGB) {
        canvas.text(t, at: mp(hx, hy), size: size * s, color: tint(c), align: .leftTop)
    }

    func hiRight(_ t: String, _ right: Double, _ hy: Double, _ size: Double, _ c: RGB) {
        hiText(t, right - Renderer.textWidth(t, size), hy, size, c)
    }

    func hiCentre(_ t: String, _ hy: Double, _ size: Double, _ c: RGB) {
        canvas.text(t, at: mp(Renderer.hiW / 2, hy), size: size * s, color: tint(c), align: .centerTop)
    }

    /// The page header: a title (centred, or left with a cash/free note on the right) and a rule.
    func hiHeader(_ title: String, right: [(String, RGB)] = []) {
        clearViewport()
        if right.isEmpty {
            hiCentre(title, 18, 30, Renderer.hiLabel)
        } else {
            hiText(title, 30, 18, 30, Renderer.hiLabel)
            var x = 994 - right.reduce(0) { $0 + Renderer.textWidth($1.0, 22) }
            for (t, c) in right {
                hiText(t, x, 24, 22, c)
                x += Renderer.textWidth(t, 22)
            }
        }
        canvas.line(mp(4, 66), mp(Renderer.hiW - 4, 66), width: max(2 * s, 1), color: tint(colWhite))
    }

    /// Label/value lines: yellow labels, values lined up at a fixed column.
    func hiFacts(_ rows: [(String, String, RGB)], top: Double, step: Double) {
        for (i, (label, value, c)) in rows.enumerated() {
            let y = top + Double(i) * step
            hiText(label, 40, y, 26, Renderer.hiLabel)
            hiText(value, 332, y, 26, c)
        }
    }

    func hiRule(_ hy: Double) {
        canvas.line(mp(40, hy), mp(Renderer.hiW - 40, hy), width: max(1 * s, 1), color: tint(Renderer.hiRule))
    }

    static func wrap(_ text: String, _ cols: Int) -> [String] {
        var lines: [String] = [], line = ""
        for word in text.split(separator: " ") {
            let cand = line.isEmpty ? String(word) : line + " " + word
            if cand.count <= cols { line = cand } else { lines.append(line); line = String(word) }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }

    /// A table row's band: the selection, or a faint stripe on alternate rows.
    func hiRowBand(_ i: Int, _ y: Double, selected: Bool) {
        if selected { canvas.fillRect(mr(6, y, Renderer.hiW - 12, 34), color: tint(RGB(38, 38, 38)), corner: 0) }
        else if i % 2 == 1 { canvas.fillRect(mr(6, y, Renderer.hiW - 12, 34), color: tint(RGB(14, 14, 14)), corner: 0) }
    }

    func marketHi(_ sys: PlanetarySystem, _ cmdr: Commander, mode: String, selected: Int, quantities: [Int]) {
        let trading = mode == "BUY" || mode == "SELL"
        if trading {
            hiHeader(mode == "BUY" ? "BUY CARGO" : "SELL CARGO",
                     right: [("CASH ", Renderer.hiLabel), ("\(cmdr.creditsStr) Cr", colWhite),
                             ("   FREE ", Renderer.hiLabel), ("\(cmdr.cargoTonnesFree)t", colWhite)])
        } else {
            hiHeader("\(sys.name) MARKET PRICES")
        }
        hiText("COMMODITY", 76, 80, 20, Renderer.hiLabel)
        hiRight("PRICE", 664, 80, 20, Renderer.hiLabel)
        hiRight("AVAILABLE", 834, 80, 20, Renderer.hiLabel)
        hiRight("IN HOLD", 984, 80, 20, Renderer.hiLabel)
        let prices = generateMarket(sys, fluctuation: cmdr.marketFluct).prices
        for (idx, item) in commodities.enumerated() {
            let y = 106 + Double(idx) * 34
            let sel = trading && idx == selected
            hiRowBand(idx, y, selected: sel)
            let ink = sel ? colGreen : colWhite
            if sel { hiText(">", 40, y + 2, 26, colGreen) }
            hiText(item.name, 76, y + 2, 26, sel ? colGreen : Renderer.illegalGoods.contains(item.name) ? Renderer.hiIllegal : colWhite)
            hiRight(String(format: "%.1f", Double(prices[idx]) / 10), 664, y + 2, 26, ink)
            hiRight(quantities[idx] > 0 ? "\(quantities[idx])\(item.unitStr)" : "-", 834, y + 2, 26, ink)
            hiRight(cmdr.cargo[idx] > 0 ? "\(cmdr.cargo[idx])\(item.unitStr)" : "-", 984, y + 2, 26, ink)
        }
        if trading {
            hiCentre(mode == "BUY" ? "X / RETURN / RIGHT: BUY 1     LEFT: SELL 1" : "X / RETURN: SELL ALL     LEFT: SELL 1",
                     726, 22, Renderer.hiLabel)
        }
    }

    func equipHi(_ sys: PlanetarySystem, _ cmdr: Commander, selected: Int, laserPrompt: String?) {
        hiHeader("EQUIP SHIP", right: [("CASH ", Renderer.hiLabel), ("\(cmdr.creditsStr) Cr", colWhite)])
        hiText("EQUIPMENT", 76, 80, 20, Renderer.hiLabel)
        hiRight("PRICE", 984, 80, 20, Renderer.hiLabel)
        for (idx, item) in Renderer.availableEquipment(techLevel: sys.displayTechLevel).enumerated() {
            let y = 106 + Double(idx) * 34
            let sel = idx == selected
            hiRowBand(idx, y, selected: sel)
            let label: String, cost: Double
            if item.key == "FUEL" {
                let needed = max(cmdr.maxFuelTenths - cmdr.fuelTenths, 0)
                label = "Fuel (+\(f1(Double(needed) / 10)) LY)"
                cost = Double(needed * item.price) / 10
            } else {
                label = item.name
                cost = Double(item.price) / 10
            }
            let ink = sel ? colGreen : colWhite
            if sel { hiText(">", 40, y + 2, 26, colGreen) }
            hiText(label, 76, y + 2, 26, ink)
            hiRight(String(format: "%.1f Cr", cost), 984, y + 2, 26, ink)
        }
        if let p = laserPrompt {
            canvas.fillRect(mr(192, 560, 640, 130), color: colBlack, corner: 0)
            canvas.strokeRect(mr(192, 560, 640, 130), width: max(2 * s, 1), color: tint(colYellow), corner: 0)
            hiCentre("MOUNT \(p):", 586, 26, colYellow)
            hiCentre("D-PAD  or  1: FRONT  2: REAR  3: LEFT  4: RIGHT", 638, 20, colWhite)
        } else {
            hiCentre("UP / DOWN: SELECT     X / RETURN: FIT", 726, 22, Renderer.hiLabel)
        }
    }

    func systemDataHi(_ sys: PlanetarySystem) {
        hiAnim += 1
        hiHeader("DATA ON \(sys.name)")
        planetHi(Pt(800, 284), 160, phase: hiAnim * 0.008)
        hiFacts([("Economy", sys.economyName, colWhite),
                 ("Government", sys.governmentName, colWhite),
                 ("Tech Level", "\(sys.displayTechLevel)", colWhite),
                 ("Population", "\(f1(Double(sys.population) / 10)) Billion", colWhite),
                 ("Species", sys.species, colWhite),
                 ("Gross Productivity", "\(sys.productivity) M CR", colWhite),
                 ("Average Radius", "\(sys.radius) km", colWhite)], top: 98, step: 50)
        hiRule(560)
        for (i, line) in Renderer.wrap(sys.description, 58).prefix(4).enumerated() {
            hiText(line, 40, 586 + Double(i) * 40, 26, colGreen)
        }
    }

    /// A planet lit from the upper right: a smooth gradient from a bright spot towards the light to
    /// a dark limb, then faint latitude and longitude lines on a tilted, turning globe. Only the
    /// parts of each line on the side facing you are drawn.
    func planetHi(_ c: Pt, _ r: Double, phase: Double) {
        let centre = mp(c.x, c.y)
        canvas.fillRadialGradient(center: centre, radius: r * s, focus: mp(c.x + 0.33 * r, c.y - 0.42 * r),
                                  stops: [(0, tint(RGB(170, 190, 208))), (0.22, tint(RGB(96, 128, 156))),
                                          (0.55, tint(RGB(34, 52, 68))), (0.85, tint(RGB(10, 15, 20))), (1, tint(RGB(4, 6, 8)))])
        let lean = 22.0 * Double.pi / 180, turn = -18.0 * Double.pi / 180
        // A point on the globe (latitude, longitude) to the picture, and whether it faces the viewer.
        func place(_ lat: Double, _ lon: Double) -> (Pt, Bool) {
            let x0 = cos(lat) * sin(lon), y0 = sin(lat), z0 = cos(lat) * cos(lon)
            let y1 = y0 * cos(lean) - z0 * sin(lean), z1 = y0 * sin(lean) + z0 * cos(lean)   // tip the pole towards you
            let x2 = x0 * cos(turn) - y1 * sin(turn), y2 = x0 * sin(turn) + y1 * cos(turn)   // lean it in the picture
            return (mp(c.x + x2 * r, c.y - y2 * r), z1 > 0)
        }
        let w = max(1.2 * s, 1)
        func trace(_ pt: (Double) -> (Pt, Bool), _ bright: RGB) {
            var prev: (Pt, Bool)?
            for i in 0 ... 96 {
                let cur = pt(2 * Double.pi * Double(i) / 96)
                if let p = prev, p.1 && cur.1 { canvas.line(p.0, cur.0, width: w, color: tint(bright)) }
                prev = cur
            }
        }
        let line = RGB(84, 104, 122)
        trace({ place(0, $0) }, line)
        for lat in [-45.0, 45.0] { trace({ place(lat * Double.pi / 180, $0) }, RGB(62, 78, 94)) }
        for k in 0 ..< 6 {
            let lon = phase + Double(k) * Double.pi / 6
            trace({ place($0, lon) }, line)
        }
        canvas.strokeCircle(centre, radius: r * s, width: max(1.4 * s, 1), color: tint(RGB(150, 150, 150)))
    }

    /// An orientation turned by yaw (about the vertical), then tilted towards the viewer, after a roll.
    static func turned(yaw: Double, tilt: Double, roll: Double) -> Orientation {
        func rot(_ v: V3) -> V3 {
            var x = v.x, y = v.y, z = v.z
            (x, y) = (x * cos(roll) - y * sin(roll), x * sin(roll) + y * cos(roll))
            (x, z) = (x * cos(yaw) + z * sin(yaw), -x * sin(yaw) + z * cos(yaw))
            (y, z) = (y * cos(tilt) - z * sin(tilt), y * sin(tilt) + z * cos(tilt))
            return V3(x, y, z)
        }
        return Orientation(sidev: rot(V3(1, 0, 0)), roofv: rot(V3(0, 1, 0)), nosev: rot(V3(0, 0, 1)))
    }

    func statusHi(_ cmdr: Commander, _ sys: PlanetarySystem, _ target: PlanetarySystem, condition: String) {
        hiAnim += 1
        hiHeader("COMMANDER \(cmdr.name)")
        let o = Renderer.turned(yaw: 35 * Double.pi / 180 + hiAnim * 0.006, tilt: -24 * Double.pi / 180, roll: 6 * Double.pi / 180)
        solidShipHi(ShipBlueprint.named("COBRA_MK3"), V3(0, 0, 300), o, fov: 440, cx: 768, cy: 246,
                    clip: Rect(548, 70, 470, 330))
        canvas.text("COBRA MK III", at: mp(778, 400), size: 20 * s, color: tint(colGreen), align: .centerTop)
        let cc = (condition == "DOCKED" || condition == "GREEN") ? colGreen : condition == "YELLOW" ? colYellow : colRed
        hiFacts([("Present System", capitalizeWord(sys.name), colWhite),
                 ("Hyperspace System", capitalizeWord(target.name), colWhite),
                 ("Condition", capitalizeWord(condition), cc),
                 ("Fuel", "\(f1(Double(cmdr.fuelTenths) / 10)) Light Years", colWhite),
                 ("Cash", "\(cmdr.creditsStr) Cr", colYellow),
                 ("Legal Status", cmdr.legalString, colWhite),
                 ("Rating", cmdr.ratingString, colGreen)], top: 98, step: 48)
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
        hiRule(470)
        hiText("EQUIPMENT", 40, 492, 26, Renderer.hiLabel)
        hiList(eq.isEmpty ? ["None"] : eq, top: 536)
    }

    /// A two-column list with small red markers, down then across.
    func hiList(_ items: [String], top: Double) {
        let perCol = max((items.count + 1) / 2, 1)
        for (i, item) in items.prefix(12).enumerated() {
            let x = i < perCol ? 40.0 : 532.0, y = top + Double(i % perCol) * 40
            canvas.fillRect(mr(x, y + 11, 9, 9), color: tint(Renderer.hiIllegal), corner: 0)
            hiText(item, x + 24, y, 24, colWhite)
        }
    }

    func inventoryHi(_ cmdr: Commander) {
        hiHeader("INVENTORY")
        hiFacts([("Fuel", "\(f1(Double(cmdr.fuelTenths) / 10)) Light Years", colWhite),
                 ("Cash", "\(cmdr.creditsStr) Cr", colYellow),
                 ("Cargo Bay", "\(cmdr.cargoTonnesUsed) of \(cmdr.cargoCapacity)t used", colGreen)], top: 98, step: 48)
        hiRule(260)
        hiText("CARGO", 40, 282, 26, Renderer.hiLabel)
        var items: [String] = []
        for (idx, qty) in cmdr.cargo.enumerated() where qty > 0 && idx < commodities.count {
            items.append(padR(commodities[idx].name, 14) + String(format: "%4d", qty) + commodities[idx].unitStr)
        }
        hiList(items.isEmpty ? ["None"] : items, top: 326)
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
        let prompt = controller.isEmpty ? "PRESS SPACE/FIRE OR Y TO LOAD"
            : controller.lowercased().contains("xbox") ? "XBOX CONTROLLER READY - PRESS A" : "PS5 CONTROLLER READY - PRESS X"
        // The keys (TAB, F10, F12) are on the function-key strip, so the title screen no longer lists them.
        if hiresMode {
            // A larger, solid ship turns behind the text, which is drawn over it with no background.
            solidShipHi(bp, pos, o, fov: 720, cx: 512, cy: 392, clip: Rect(2, 2, Renderer.hiViewW - 4, Renderer.hiViewH - 4))
            titleTextHi("--- E L I T E ---", 14, size: 44, colYellow)
            canvas.line(mp(4, 66), mp(Renderer.hiW - 4, 66), width: thin, color: tint(colWhite))
            titleTextHi(bp.name.uppercased(), 540, size: 34, colGreen)
            titleTextHi("ACORNSOFT 1984 BELL & BRABEN", 592, size: 30, colWhite)
            titleTextHi(prompt, 640, size: 30, colYellow)
            if !banner.isEmpty { titleTextHi(banner, 692, size: 30, colYellow) }
            return
        }
        textDual("--- E L I T E ---", 128, 5, colYellow, center: true)
        lineDual(1, 15, 254, 15, colWhite)
        shipWireframe(bp, pos, o, hiFov: 512, hiCx: 512, hiCy: 360, hiClip: Rect(4, 64, Renderer.hiViewW - 8, 480),
                      bbcFov: 128, bbcCx: 128, bbcCy: 90, bbcClip: (1, 16, Renderer.logicalW - 2, Renderer.viewH - 18))
        textDual(bp.name.uppercased(), 128, 138, colGreen, center: true)
        textDual("ACORNSOFT 1984 BELL & BRABEN", 128, 150, colWhite, center: true)
        textDual(prompt, 128, 162, colYellow, center: true)
        if !banner.isEmpty { textDual(banner, 128, 176, colYellow, center: true) }
    }

    /// Hi-Res title text, centred, at a given size (in 1024-wide picture units).
    func titleTextHi(_ t: String, _ hy: Double, size: Double, _ c: RGB) {
        canvas.text(t, at: mp(Renderer.hiW / 2, hy), size: size * s, color: tint(c), align: .centerTop)
    }

    /// Each face's corners, in order round the face, by ship (built once from the edge list).
    private static var loopCache: [String: [[Int]]] = [:]

    static func faceLoops(_ bp: ShipBlueprint) -> [[Int]] {
        if let l = loopCache[bp.idCode] { return l }
        var loops: [[Int]] = []
        for (i, f) in bp.faces.enumerated() {
            var ids: [Int] = []
            for e in bp.edges where e.f0 != e.f1 && (e.f0 == i || e.f1 == i) {
                if !ids.contains(e.v0) { ids.append(e.v0) }
                if !ids.contains(e.v1) { ids.append(e.v1) }
            }
            if ids.count < 3 { loops.append([]); continue }
            // Sort the corners by angle round their centre, in the plane of the face.
            var c = V3.zero
            for k in ids { c = c + bp.vertices[k] }
            c = c * (1.0 / Double(ids.count))
            let n = V3(f.nx, f.ny, f.nz)
            var u = bp.vertices[ids[0]] - c
            u = u - n * u.dot(n)
            if u.length < 1e-9 { loops.append([]); continue }
            u = u.normalized
            let w = n.cross(u)
            loops.append(ids.sorted { a, b in
                let da = bp.vertices[a] - c, db = bp.vertices[b] - c
                return atan2(da.dot(w), da.dot(u)) < atan2(db.dot(w), db.dot(u))
            })
        }
        loopCache[bp.idCode] = loops
        return loops
    }

    /// Hi-Res title only: the ship as a solid model, its faces filled in grey, shaded by a light
    /// high up and to the right, off the screen. Far faces are drawn first.
    func solidShipHi(_ bp: ShipBlueprint, _ pos: V3, _ o: Orientation, fov: Double, cx: Double, cy: Double, clip: Rect) {
        let world = bp.vertices.map { o.localToWorld($0) + pos }
        if world.contains(where: { $0.z < 16 }) { return }
        func proj(_ v: V3) -> Pt { mp(cx + v.x * fov / v.z, cy - v.y * fov / v.z) }
        let viewer = o.worldToLocal(-pos)
        let toLight = V3(0.55, 0.72, -0.42).normalized   // right, up, and a little towards the viewer
        let loops = Renderer.faceLoops(bp)
        var visible = Array(repeating: false, count: bp.faces.count)
        var polys: [(depth: Double, pts: [Pt], grey: Double)] = []
        for (i, f) in bp.faces.enumerated() {
            let n = V3(f.nx, f.ny, f.nz)
            guard n.dot(viewer - V3(f.px, f.py, f.pz)) > 0 else { continue }
            visible[i] = true
            let loop = loops[i]
            guard loop.count >= 3 else { continue }
            let lit = max(o.localToWorld(n).dot(toLight), 0)
            let depth = loop.reduce(0.0) { $0 + world[$1].z } / Double(loop.count)
            polys.append((depth, loop.map { proj(world[$0]) }, 34 + 160 * lit))
        }
        canvas.pushClip(mr(clip.x, clip.y, clip.w, clip.h))
        // The gun goes in first, so the hull hides the part of it that is behind the ship.
        let seam = tint(RGB(16, 16, 16)), gun = tint(RGB(150, 150, 150))
        for e in bp.edges where e.f0 < 0 || e.f1 < 0 {
            canvas.line(proj(world[e.v0]), proj(world[e.v1]), width: thin, color: gun)
        }
        for p in polys.sorted(by: { $0.depth > $1.depth }) {
            let g = UInt8(min(max(p.grey, 0), 255))
            canvas.fillPolygon(p.pts, color: tint(RGB(g, g, g)))
        }
        // Panel lines: the visible edges, and the details drawn on faces (vents, docking slot).
        for e in bp.edges where e.f0 >= 0 && e.f1 >= 0 {
            if (e.f0 < visible.count && visible[e.f0]) || (e.f1 < visible.count && visible[e.f1]) {
                canvas.line(proj(world[e.v0]), proj(world[e.v1]), width: max(thin * 0.75, 1.0), color: seam)
            }
        }
        canvas.popClip()
    }

    public func renderStatus(_ cmdr: Commander, _ sys: PlanetarySystem, _ target: PlanetarySystem, condition: String) {
        if hiresMode { statusHi(cmdr, sys, target, condition: condition); return }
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
        if hiresMode { systemDataHi(sys); return }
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
        if hiresMode { marketHi(sys, cmdr, mode: mode, selected: selected, quantities: quantities); return }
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
        if hiresMode { inventoryHi(cmdr); return }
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
        if hiresMode { equipHi(sys, cmdr, selected: selected, laserPrompt: laserPrompt); return }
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
