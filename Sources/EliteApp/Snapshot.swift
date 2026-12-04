import AppKit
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

/// The app icon: a Cobra Mk III in green wireframe on a dark rounded square.
enum IconRenderer {
    static func write(to path: String) {
        let n = 1024
        guard let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let size = CGFloat(n)
        let inset: CGFloat = 100
        let bg = CGRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
        ctx.addPath(CGPath(roundedRect: bg, cornerWidth: 185, cornerHeight: 185, transform: nil))
        ctx.setFillColor(CGColor(srgbRed: 6 / 255, green: 8 / 255, blue: 12 / 255, alpha: 1))
        ctx.fillPath()

        // Flip to y down, then project the ship as the game does.
        ctx.translateBy(x: 0, y: size)
        ctx.scaleBy(x: 1, y: -1)
        let bp = ShipBlueprint.named("COBRA_MK3")
        var o = Orientation()
        o.rotateLocal(pitch: -0.95, roll: 0.22, yaw: 0.3)
        let segs = projectShipEdges(bp, V3(0, 0, bp.sizeRadius * 2.35), o, fov: 620, cx: size / 2, cy: size / 2 - 10,
                                    backfaceCulling: true)
        ctx.setLineCap(.round)
        for (width, alpha) in [(26.0, 0.18), (9.0, 1.0)] {
            ctx.setStrokeColor(CGColor(srgbRed: 40 / 255, green: 240 / 255, blue: 60 / 255, alpha: alpha))
            ctx.setLineWidth(width)
            for s in segs {
                ctx.move(to: CGPoint(x: s.x0, y: s.y0))
                ctx.addLine(to: CGPoint(x: s.x1, y: s.y1))
            }
            ctx.strokePath()
        }
        if let img = ctx.makeImage() { Snapshot.write(img, URL(fileURLWithPath: path)) }
    }
}
