import AppKit
import BBCIconMask
import EliteCore
import ImageIO
import UniformTypeIdentifiers

/// Renders scripted moments of the game to PNG files without opening a window
/// (`Elite --snapshot <dir>`), for the README and the user guide.
enum Snapshot {
    static let size = CGSize(width: 1024, height: 992 + FunctionKeyStrip.height)

    static func render(_ game: EliteGame, scale: CGFloat = 2) -> CGImage? {
        let w = Int(size.width * scale), h = Int(size.height * scale)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: scale, y: -scale)
        Frame.draw(game, in: ctx, size: size)
        return ctx.makeImage()
    }

    static func write(_ img: CGImage, _ url: URL) {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, img, nil)
        CGImageDestinationFinalize(dest)
        print("wrote \(url.path)")
    }

    static func run(outputDirectory: String) {
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let saves = FileManager.default.temporaryDirectory.appendingPathComponent("elite_snapshot_saves")
        var seed: UInt64 = 4242
        Rng.seedSource = { seed += 1; return seed }

        func shoot(_ g: EliteGame, _ name: String, hires: Bool) {
            g.renderer.hiresMode = hires
            if let img = render(g) { write(img, dir.appendingPathComponent(name + ".png")) }
        }
        func run(_ g: EliteGame, _ frames: Int, held: Set<Key> = []) {
            g.heldKeys = held
            for _ in 0 ..< frames { g.update(dt: 1.0 / 60) }
            g.heldKeys = []
        }
        func press(_ g: EliteGame, _ keys: Key...) { for k in keys { g.handleKey(k) } }

        // Title page with the ship parade
        var g = EliteGame(savesDir: saves)
        run(g, 150)
        shoot(g, "01_bbc_title", hires: false)
        shoot(g, "02_hires_title", hires: true)

        // Docked at Lave: market, status and charts
        g = EliteGame(savesDir: saves)
        g.screenMode = "STATUS"
        shoot(g, "03_hires_status", hires: true)
        press(g, .num2)
        g.menuCursor = 3
        shoot(g, "04_bbc_market", hires: false)
        shoot(g, "05_hires_market", hires: true)
        press(g, .num4)
        shoot(g, "06_hires_equip", hires: true)
        press(g, .num6)
        shoot(g, "07_bbc_short_chart", hires: false)
        press(g, .num5)
        shoot(g, "08_hires_long_chart", hires: true)
        press(g, .num7)
        shoot(g, "09_hires_system_data", hires: true)

        // Launch: the space station behind, the planet ahead
        g = EliteGame(savesDir: saves)
        g.launchFromStation()
        run(g, 90)
        shoot(g, "10_bbc_launch", hires: false)
        shoot(g, "11_hires_launch", hires: true)
        press(g, .num2)
        run(g, 2)
        shoot(g, "12_hires_rear_station", hires: true)

        // Pirates ahead
        g = EliteGame(savesDir: saves)
        g.launchFromStation()
        run(g, 400, held: [.space])
        let b = g.bubble
        _ = b.spawnShip("KRAIT", pos: V3(-90, 30, 520), hostile: true, cmdr: g.cmdr)
        _ = b.spawnShip("SIDEWINDER", pos: V3(140, -50, 760), hostile: true, cmdr: g.cmdr)
        _ = b.spawnShip("MAMBA", pos: V3(30, 90, 1100), hostile: true, cmdr: g.cmdr)
        run(g, 8)
        g.firingLaserFrames = 3
        shoot(g, "13_hires_combat", hires: true)
        shoot(g, "14_bbc_combat", hires: false)
        g.renderer.phosphorMode = "GREEN"
        shoot(g, "15_bbc_green", hires: false)
        g.renderer.phosphorMode = "AMBER"
        shoot(g, "16_bbc_amber", hires: false)
        g.renderer.phosphorMode = "CLASSIC"

        // The ship lab
        g = EliteGame(savesDir: saves)
        press(g, .tab)
        g.labShipIdx = allShipKeys.firstIndex(of: "COBRA_MK3") ?? 0
        run(g, 60)
        shoot(g, "17_hires_lab", hires: true)

        try? FileManager.default.removeItem(at: saves)
    }
}

/// Renders the `1024×1024` macOS App Icon: deep-space nebula, ringed planet Lave,
/// octagonal Coriolis station, and a shaded metallic Cobra Mk III with glowing plasma engines.
enum IconRenderer {
    private static func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
        CGColor(srgbRed: r / 255.0, green: g / 255.0, blue: b / 255.0, alpha: a)
    }

    private static func radial(_ ctx: CGContext, _ cs: CGColorSpace, _ colors: [CGColor], _ locs: [CGFloat], _ c: CGPoint, _ r: CGFloat) {
        if let g = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs) {
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
        }
    }

    private static func poly(_ ctx: CGContext, _ pts: [CGPoint], fill: CGColor? = nil, stroke: CGColor? = nil, lineWidth: CGFloat = 0) {
        guard let first = pts.first else { return }
        ctx.beginPath()
        ctx.move(to: first)
        for p in pts.dropFirst() { ctx.addLine(to: p) }
        ctx.closePath()
        if let fill {
            ctx.setFillColor(fill)
            if let stroke, lineWidth > 0 {
                ctx.setStrokeColor(stroke)
                ctx.setLineWidth(lineWidth)
                ctx.setLineJoin(.round)
                ctx.drawPath(using: .fillStroke)
            } else {
                ctx.fillPath()
            }
        } else if let stroke, lineWidth > 0 {
            ctx.setStrokeColor(stroke)
            ctx.setLineWidth(lineWidth)
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }
    }

    static func write(to path: String) {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        BBCIconMask.render(to: URL(fileURLWithPath: path), backgroundColor: col(5, 8, 18)) { ctx, rect in
            // 1. Deep-space cosmic backdrop with layered cobalt, teal, and violet nebula clouds
            if let bg = CGGradient(
                colorsSpace: cs,
                colors: [col(12, 18, 42), col(5, 8, 18), col(3, 5, 12)] as CFArray,
                locations: [0.0, 0.55, 1.0]
            ) {
                ctx.drawLinearGradient(bg, start: CGPoint(x: rect.minX, y: rect.maxY), end: CGPoint(x: rect.maxX, y: rect.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            radial(ctx, cs, [col(38, 92, 198, 0.38), col(20, 48, 120, 0.14), col(10, 20, 50, 0.0)], [0.0, 0.5, 1.0],
                   CGPoint(x: rect.minX + 260, y: rect.minY + 620), 480)
            radial(ctx, cs, [col(112, 48, 168, 0.28), col(58, 22, 108, 0.10), col(20, 10, 40, 0.0)], [0.0, 0.55, 1.0],
                   CGPoint(x: rect.minX + 640, y: rect.minY + 660), 410)
            radial(ctx, cs, [col(22, 168, 148, 0.22), col(12, 78, 86, 0.08), col(4, 24, 34, 0.0)], [0.0, 0.55, 1.0],
                   CGPoint(x: rect.minX + 200, y: rect.minY + 230), 340)

            // 2. Crisp deterministic multi-tier starfield
            var rng: UInt64 = 0x1984_E117_E000_0001
            func nextUnit() -> CGFloat {
                rng ^= rng >> 12; rng ^= rng << 25; rng ^= rng >> 27
                let v = (rng &* 0x2545F4914F6CDD1D) >> 40
                return CGFloat(v) / CGFloat(1 << 24)
            }
            for i in 0..<150 {
                let x = rect.minX + nextUnit() * rect.width
                let y = rect.minY + nextUnit() * rect.height
                let pick = nextUnit()
                let r: CGFloat = i < 14 ? (1.8 + nextUnit() * 1.4) : (0.7 + nextUnit() * 1.2)
                let starCol = pick > 0.72 ? col(175, 220, 255, 0.92) : (pick < 0.18 ? col(255, 222, 175, 0.88) : col(245, 248, 255, 0.82))
                if i < 14 {
                    radial(ctx, cs, [starCol, col(180, 220, 255, 0.0)], [0.0, 1.0], CGPoint(x: x, y: y), r * 4.5)
                }
                ctx.setFillColor(starCol)
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }

            // 3. Ringed crescent planet Lave (lower-right background)
            let pCenter = CGPoint(x: rect.maxX - 115, y: rect.minY + 185)
            let pRad: CGFloat = 235
            // Back ring arc
            ctx.saveGState()
            ctx.translateBy(x: pCenter.x, y: pCenter.y)
            ctx.rotate(by: -0.34)
            ctx.scaleBy(x: 1.0, y: 0.24)
            ctx.setStrokeColor(col(112, 188, 242, 0.34))
            ctx.setLineWidth(38)
            ctx.addArc(center: .zero, radius: pRad * 1.48, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.strokePath()
            ctx.setStrokeColor(col(232, 206, 168, 0.24))
            ctx.setLineWidth(14)
            ctx.addArc(center: .zero, radius: pRad * 1.32, startAngle: 0, endAngle: .pi, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()

            // Atmospheric outer glow
            radial(ctx, cs, [col(62, 172, 252, 0.44), col(38, 118, 220, 0.14), col(10, 30, 80, 0.0)], [0.68, 0.85, 1.0],
                   pCenter, pRad * 1.24)

            // Planet sphere
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: pCenter.x - pRad, y: pCenter.y - pRad, width: pRad * 2, height: pRad * 2))
            ctx.clip()
            if let pg = CGGradient(
                colorsSpace: cs,
                colors: [col(118, 214, 255), col(36, 108, 188), col(8, 20, 48), col(4, 8, 18)] as CFArray,
                locations: [0.0, 0.35, 0.72, 1.0]
            ) {
                ctx.drawRadialGradient(
                    pg,
                    startCenter: CGPoint(x: pCenter.x - pRad * 0.56, y: pCenter.y + pRad * 0.50),
                    startRadius: 12,
                    endCenter: pCenter,
                    endRadius: pRad * 1.15,
                    options: [.drawsAfterEndLocation]
                )
            }
            ctx.restoreGState()

            // Front ring arc
            ctx.saveGState()
            ctx.translateBy(x: pCenter.x, y: pCenter.y)
            ctx.rotate(by: -0.34)
            ctx.scaleBy(x: 1.0, y: 0.24)
            ctx.setStrokeColor(col(152, 216, 255, 0.48))
            ctx.setLineWidth(38)
            ctx.addArc(center: .zero, radius: pRad * 1.48, startAngle: .pi, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
            ctx.setStrokeColor(col(250, 226, 182, 0.36))
            ctx.setLineWidth(14)
            ctx.addArc(center: .zero, radius: pRad * 1.32, startAngle: .pi, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()

            // 4. Classic octagonal Coriolis Space Station (upper-left background)
            let stCenter = CGPoint(x: rect.minX + 195, y: rect.maxY - 175)
            func octPt(_ r: CGFloat, _ deg: CGFloat) -> CGPoint {
                let rad = deg * .pi / 180.0
                return CGPoint(x: stCenter.x + cos(rad) * r, y: stCenter.y + sin(rad) * r)
            }
            let stOuter: [CGPoint] = (0..<8).map { octPt(94, CGFloat($0) * 45 + 18) }
            let stInner: [CGPoint] = (0..<8).map { octPt(66, CGFloat($0) * 45 + 18) }
            poly(ctx, stOuter, fill: col(58, 68, 86), stroke: col(120, 148, 182, 0.55), lineWidth: 2.5)
            for i in 0..<8 {
                let j = (i + 1) % 8
                let shade: CGFloat = (i == 2 || i == 3) ? 1.38 : (i == 1 || i == 4 ? 1.05 : 0.62)
                poly(ctx, [stOuter[i], stOuter[j], stInner[j], stInner[i]],
                     fill: col(min(255, 76 * shade), min(255, 86 * shade), min(255, 108 * shade)),
                     stroke: col(165, 195, 225, 0.35), lineWidth: 1.5)
            }
            poly(ctx, stInner, fill: col(42, 50, 66), stroke: col(165, 195, 225, 0.45), lineWidth: 2.0)
            // Docking bay slot glow
            ctx.saveGState()
            ctx.translateBy(x: stCenter.x, y: stCenter.y)
            ctx.rotate(by: -0.32)
            radial(ctx, cs, [col(255, 232, 160, 0.85), col(255, 178, 80, 0.25), col(255, 140, 40, 0.0)], [0.0, 0.5, 1.0], .zero, 38)
            ctx.setFillColor(col(12, 16, 26))
            ctx.fill(CGRect(x: -24, y: -9, width: 48, height: 18))
            ctx.setStrokeColor(col(255, 218, 128, 0.90))
            ctx.setLineWidth(2.5)
            ctx.stroke(CGRect(x: -24, y: -9, width: 48, height: 18))
            ctx.restoreGState()

            // 5. Hero 2027 Shaded 3D Cobra Mk III banking dynamically across center
            ctx.saveGState()
            ctx.translateBy(x: rect.midX - 18, y: rect.midY - 22)
            ctx.rotate(by: 0.20)

            // Twin blazing cyan-white plasma rear thruster plumes
            for ex in [-58.0 as CGFloat, 58.0] {
                radial(ctx, cs, [col(195, 250, 255, 0.95), col(42, 200, 255, 0.55), col(20, 120, 255, 0.0)], [0.0, 0.36, 1.0],
                       CGPoint(x: ex, y: -118), 86)
                poly(ctx, [CGPoint(x: ex - 22, y: -92), CGPoint(x: ex + 22, y: -92), CGPoint(x: ex, y: -238)],
                     fill: col(68, 224, 255, 0.72))
                poly(ctx, [CGPoint(x: ex - 12, y: -92), CGPoint(x: ex + 12, y: -92), CGPoint(x: ex, y: -195)],
                     fill: col(236, 252, 255, 0.95))
            }

            // Cobra Mk III iconic wide wedge vertices (classic 1984 proportions, elevated in 3D!)
            let noseL   = CGPoint(x: -88,  y:  124)
            let noseR   = CGPoint(x:  88,  y:  124)
            let spineT  = CGPoint(x:   0,  y:   42)
            let spineB  = CGPoint(x:   0,  y:  -62)
            let wingTipL = CGPoint(x: -316, y: -42)
            let wingTipR = CGPoint(x:  316, y: -42)
            let rearL   = CGPoint(x: -222, y: -108)
            let rearR   = CGPoint(x:  222, y: -108)
            let sternMidL = CGPoint(x: -96, y: -98)
            let sternMidR = CGPoint(x:  96, y: -98)

            // Soft drop shadow separation
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 32, color: col(0, 0, 0, 0.78))
            poly(ctx, [noseL, noseR, wingTipR, rearR, sternMidR, sternMidL, rearL, wingTipL], fill: col(22, 30, 44))
            ctx.restoreGState()

            // Faceted brushed titanium-slate hull planes (top-left key light!)
            // Upper-left bright lit wing
            poly(ctx, [noseL, spineT, rearL, wingTipL], fill: col(118, 134, 158))
            // Upper-left nose deck
            poly(ctx, [noseL, noseR, spineT], fill: col(152, 168, 192))
            // Upper-right shaded wing
            poly(ctx, [noseR, wingTipR, rearR, spineT], fill: col(64, 76, 98))
            // Centre aft ridge (left lit, right shadowed)
            poly(ctx, [spineT, sternMidL, rearL], fill: col(88, 104, 128))
            poly(ctx, [spineT, rearR, sternMidR], fill: col(46, 56, 74))
            // Rear stern bulkhead (dark metallic recess)
            poly(ctx, [spineT, sternMidR, sternMidL], fill: col(72, 86, 110))
            poly(ctx, [sternMidL, sternMidR, CGPoint(x: 88, y: -120), CGPoint(x: -88, y: -120)], fill: col(24, 30, 44))
            // Lower wing bevels
            poly(ctx, [wingTipL, rearL, CGPoint(x: -214, y: -120), CGPoint(x: -286, y: -62)], fill: col(32, 40, 56))
            poly(ctx, [wingTipR, rearR, CGPoint(x:  214, y: -120), CGPoint(x:  286, y: -62)], fill: col(18, 24, 36))

            // Subtle hull panel seam lines aligned with Cobra Mk III wing sweep
            let seams: [(CGPoint, CGPoint)] = [
                (CGPoint(x: -116, y: 78), CGPoint(x: -168, y: -92)),
                (CGPoint(x:  116, y: 78), CGPoint(x:  168, y: -92)),
                (CGPoint(x: -206, y: 12), CGPoint(x: -242, y: -88)),
                (CGPoint(x:  206, y: 12), CGPoint(x:  242, y: -88)),
            ]
            ctx.setStrokeColor(col(12, 18, 28, 0.40))
            ctx.setLineWidth(2.4)
            for (a, b) in seams { ctx.move(to: a); ctx.addLine(to: b) }
            ctx.strokePath()

            // Glowing emerald-cyan cockpit canopy visor
            let canopy = [CGPoint(x: -44, y: 74), CGPoint(x: 44, y: 74), CGPoint(x: 24, y: 108), CGPoint(x: -24, y: 108)]
            radial(ctx, cs, [col(90, 255, 195, 0.45), col(40, 220, 140, 0.0)], [0.0, 1.0], CGPoint(x: 0, y: 90), 66)
            poly(ctx, canopy, fill: col(68, 248, 178), stroke: col(210, 255, 236), lineWidth: 3.0)
            // Specular stripe on canopy
            poly(ctx, [CGPoint(x: -30, y: 80), CGPoint(x: 10, y: 80), CGPoint(x: 2, y: 102), CGPoint(x: -20, y: 102)],
                 fill: col(225, 255, 244, 0.72))

            // Rear exhaust nozzles (dark metallic rings + glowing cores)
            for ex in [-58.0 as CGFloat, 58.0] {
                let noz = CGRect(x: ex - 28, y: -118, width: 56, height: 34)
                ctx.setFillColor(col(16, 20, 30))
                ctx.fillEllipse(in: noz)
                ctx.setStrokeColor(col(130, 152, 182))
                ctx.setLineWidth(4)
                ctx.strokeEllipse(in: noz)
                ctx.setFillColor(col(165, 248, 255))
                ctx.fillEllipse(in: noz.insetBy(dx: 8, dy: 6))
            }

            // Classy subtle emerald rim edge highlight (nod to 1984 BBC wireframe Elite!)
            let outline = [noseL, noseR, wingTipR, rearR, sternMidR, sternMidL, rearL, wingTipL]
            poly(ctx, outline, stroke: col(72, 248, 128, 0.62), lineWidth: 4.5)
            // Internal iconic wireframe crease accent
            ctx.setStrokeColor(col(110, 255, 160, 0.34))
            ctx.setLineWidth(2.2)
            ctx.move(to: noseL); ctx.addLine(to: spineT); ctx.addLine(to: noseR)
            ctx.move(to: spineT); ctx.addLine(to: rearL)
            ctx.move(to: spineT); ctx.addLine(to: rearR)
            ctx.move(to: spineB); ctx.addLine(to: spineT)
            ctx.strokePath()

            ctx.restoreGState()
        }
    }
}
