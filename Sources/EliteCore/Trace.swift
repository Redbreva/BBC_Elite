// A scripted 1,900-frame session (launch, combat, missiles, ECM, energy bomb, torus jump,
// hyperspace, witchspace, trading, equipment, charts, planet search, loading a commander,
// the docking computer and the galactic hyperdrive) that logs the whole game state every
// frame and a checksum of the BBC screen every 10 frames. The same script run on the Rust
// version's own code, with the same seeds, gives the same text; that is how this port was
// checked (`EliteApp --trace`).

import Foundation

public enum Trace {
    /// frame, command, argument. Commands: key, skey (with Shift), hold, rel, joy, text, dt.
    public static let script = """
    30 key space
    32 key tab
    33 key down
    34 key right
    35 key right
    36 key right
    37 key right
    38 key right
    39 key right
    40 key right
    41 key right
    42 key right
    43 key right
    44 key enter
    45 hold a
    45 hold comma
    70 rel comma
    90 hold s
    120 rel s
    200 rel a
    205 key tab
    206 key down
    207 key enter
    208 key up
    209 key left
    210 key left
    211 key left
    212 key left
    213 key left
    214 key left
    215 key left
    216 key left
    217 key enter
    218 hold a
    260 rel a
    262 key t
    300 key m
    320 key tab
    321 key left
    322 key left
    323 key left
    324 key left
    325 key left
    326 key left
    327 key left
    328 key enter
    345 hold a
    400 rel a
    402 key num2
    403 hold a
    430 rel a
    431 key num1
    440 key e
    450 key b
    460 key j
    470 hold space
    700 rel space
    705 key num5
    706 hold right
    717 rel right
    718 hold down
    729 rel down
    791 key num1
    792 key h
    960 key j
    970 dt 15
    1000 hold a
    1050 rel a
    1060 dt 60
    1070 key tab
    1071 key down
    1072 key down
    1073 key down
    1074 key down
    1075 key down
    1076 key down
    1077 key down
    1079 key enter
    1080 hold a
    1081 hold period
    1150 rel period
    1200 rel a
    1210 key tab
    1211 key down
    1212 key enter
    1215 key space
    1220 key num2
    1221 key enter
    1222 key enter
    1223 key enter
    1224 key down
    1225 key enter
    1226 key right
    1227 key left
    1230 key num3
    1231 key enter
    1232 key down
    1233 key left
    1235 key num4
    1236 key enter
    1237 key down
    1238 key enter
    1239 key down
    1240 key down
    1241 key down
    1242 key enter
    1243 key num1
    1245 key num9
    1246 key num0
    1247 key num7
    1248 key num8
    1249 key num6
    1250 hold up
    1270 rel up
    1272 key num5
    1273 key o
    1274 text zao
    1275 key enter
    1276 key backtick
    1277 key f11
    1278 key down
    1279 key down
    1280 key enter
    1282 key num1
    1290 key c
    1500 key num1
    1510 key g
    1700 key f12
    1710 key f12
    1720 hold x
    1800 rel x
    1820 joy 4
    1830 joy 14
    1840 joy 2
    1850 joy 1
    1860 skey num0
    """

    public static let frames = 1900

    static func hex(_ v: UInt64) -> String {
        let s = String(v, radix: 16)
        return String(repeating: "0", count: max(0, 16 - s.count)) + s
    }
    static func b(_ d: Double) -> String { hex(d.bitPattern) }
    static func v(_ p: V3) -> String { "\(b(p.x)),\(b(p.y)),\(b(p.z))" }

    static func fnv(_ px: [RGB]) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for p in px {
            for byte in [p.r, p.g, p.b] { h ^= UInt64(byte); h = h &* 0x100_0000_01b3 }
        }
        return hex(h)
    }

    static func ms(_ s: MissileState) -> String { s == .none ? "NONE" : s == .seeking ? "SEEKING" : "LOCKED" }

    static func key(_ name: String) -> Key { Key(rawValue: name)! }

    public static func run(savesDir: URL) -> String {
        var seed: UInt64 = 1000
        let oldSource = Rng.seedSource
        Rng.seedSource = { seed += 1; return seed }
        defer { Rng.seedSource = oldSource }

        var events: [Int: [(String, String)]] = [:]
        for line in script.split(separator: "\n") {
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 2).map(String.init)
            events[Int(parts[0])!, default: []].append((parts[1], parts.count > 2 ? parts[2] : ""))
        }

        let g = EliteGame(savesDir: savesDir)
        var dt = 1.0 / 60.0
        var out: [String] = []
        for f in 0 ..< frames {
            for (cmd, arg) in events[f] ?? [] {
                switch cmd {
                case "key": g.handleKey(key(arg))
                case "skey": g.handleKey(key(arg), shift: true)
                case "hold": g.heldKeys.insert(key(arg))
                case "rel": g.heldKeys.remove(key(arg))
                case "joy": g.handleJoyButton(Int(arg)!)
                case "text": g.typeText(arg)
                case "dt": dt = 1.0 / Double(arg)!
                default: fatalError(cmd)
                }
            }
            g.update(dt: dt)
            let c = g.cmdr, bb = g.bubble
            out.append("F \(f) \(g.screenMode) d\(g.docked) \(g.viewDir.rawValue) hs\(b(g.hyperspaceTimer)) b[\(g.bannerMessage)] "
                + "c\(c.creditsTenths) fu\(c.fuelTenths) k\(c.scoreKills) l\(c.legalStatus) m\(c.missiles) g\(c.galaxyNum) "
                + "s\(c.currSystem) t\(c.targetSystem) mf\(c.marketFluct) m1\(c.mission1Stage) "
                + "cg\(c.cargo.map(String.init).joined(separator: ",")) mq\(g.marketQuantities.map(String.init).joined(separator: ",")) "
                + "cur\(g.menuCursor),\(g.labCursor),\(g.labShipIdx) ch\(b(g.chartCursorX)),\(b(g.chartCursorY)) srch[\(g.chartSearchText)] "
                + "| sp\(b(bb.speed)) e\(b(bb.energy)) fs\(b(bb.frontShield)) as\(b(bb.aftShield)) lt\(b(bb.laserTemp)) "
                + "ct\(b(bb.cabinTemp)) al\(b(bb.altitude)) ms\(ms(bb.missileState)) ecm\(b(bb.ecmTimer)) dc\(bb.dockingComputerOn) "
                + "pp\(v(bb.planetPos)) sn\(v(bb.sunPos)) n\(bb.ships.count) x\(bb.explosions.count) w\(bb.witchspace)")
            for s in bb.ships {
                out.append("  S \(s.uid) \(s.blueprint.idCode) \(v(s.pos)) \(v(s.orient.nosev)) \(s.energy) \(s.hostile) \(b(s.firingLaserTimer))")
            }
            if f % 10 == 0 {
                if g.renderer.hiresMode {
                    out.append("fb \(f) hires")
                } else {
                    g.render(canvas: NullCanvas(), gameRect: Rect(0, 0, 1024, 992))
                    out.append("fb \(f) \(fnv(g.renderer.fb.pixels))")
                }
            }
        }
        return out.joined(separator: "\n") + "\n"
    }

    /// Every system in all eight galaxies, with its market at three fluctuation values.
    public static func galaxyDump() -> String {
        var out: [String] = []
        for gal in 1 ... 8 {
            for s in buildGalaxy(gal) {
                out.append("\(gal) \(s.index) \(s.name) \(s.x) \(s.y) e\(s.economy) g\(s.govtype) t\(s.techlevel) p\(s.population) "
                    + "pr\(s.productivity) r\(s.radius) [\(s.species)] [\(s.description)]")
                for fl in [0, 0x37, 0xFF] {
                    let m = generateMarket(s, fluctuation: fl)
                    out.append("  m\(fl) \(m.prices.map(String.init).joined(separator: ",")) \(m.quantities.map(String.init).joined(separator: ","))")
                }
            }
        }
        return out.joined(separator: "\n") + "\n"
    }
}
