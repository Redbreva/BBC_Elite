import Foundation
import XCTest
@testable import EliteCore

final class EliteCoreTests: XCTestCase {
    private func tempDir(_ name: String) -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("elite_tests_\(name)_\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private func fnv1a(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return h
    }

    /// The scripted 1,900-frame game (combat, missiles, hyperspace, witchspace, trading,
    /// charts, docking computer, galactic hyperdrive). Its log was byte-for-byte identical to
    /// the v1.0 Rust version's; these pins catch any change in behaviour.
    func testTraceMatchesRustVersion() {
        let trace = Trace.run(savesDir: tempDir("trace"))
        XCTAssertEqual(trace.filter { $0 == "\n" }.count, 5249)
        XCTAssertEqual(fnv1a(trace), 0x0c99_f6e1_3028_99ad)
    }

    func testGalaxyMatchesRustVersion() {
        let dump = Trace.galaxyDump()
        XCTAssertEqual(dump.filter { $0 == "\n" }.count, 8192)
        XCTAssertEqual(fnv1a(dump), 0xd49b_d042_d364_8a89)
        let g1 = buildGalaxy(1)
        XCTAssertEqual(g1[7].name, "LAVE")
        XCTAssertEqual(g1[7].x, 20)
        XCTAssertEqual(g1[7].y, 173)
        XCTAssertEqual(g1[129].name, "ZAONCE")
        XCTAssertEqual(g1[147].name, "DISO")
    }

    func testAll31ShipBlueprintsProject() {
        XCTAssertEqual(allShipKeys.count, 31)
        XCTAssertEqual(ShipBlueprint.all.count, 31)
        for key in allShipKeys {
            let bp = ShipBlueprint.named(key)
            let edges = projectShipEdges(bp, V3(0, 0, 600), Orientation(), fov: 128, cx: 96, cy: 128, backfaceCulling: true)
            XCTAssertFalse(edges.isEmpty, "\(key) projected no edges")
        }
    }

    func testCommanderPresetsAndSaveFiles() throws {
        let dir = tempDir("saves")
        let files = ensureDefaultSaves(dir)
        XCTAssertTrue(files.contains { $0.contains("JAMESON") })
        XCTAssertTrue(files.contains { $0.contains("MAX_EQUIPPED") })
        XCTAssertTrue(files.contains { $0.contains("CONSTRICTOR_HUNT") })
        let jameson = try XCTUnwrap(Commander.load(dir.appendingPathComponent("JAMESON.cmdr")))
        XCTAssertEqual(jameson.name, "JAMESON")
        XCTAssertEqual(jameson.creditsTenths, 1000)
        let maxEq = try XCTUnwrap(Commander.load(dir.appendingPathComponent("MAX_EQUIPPED.cmdr")))
        XCTAssertTrue(maxEq.fuelScoops)
        XCTAssertTrue(maxEq.dockingComputer)
        XCTAssertTrue(maxEq.ecmSystem)
    }

    func testCommanderJSONRoundTrip() throws {
        let dir = tempDir("json")
        for (file, cmdr) in Commander.presets() {
            let url = dir.appendingPathComponent(file)
            try cmdr.jsonText().write(to: url, atomically: true, encoding: .utf8)
            let back = try XCTUnwrap(Commander.load(url))
            XCTAssertEqual(back.jsonText(), cmdr.jsonText(), file)
        }
        // Missing fields take their defaults, as serde(default) did.
        let url = dir.appendingPathComponent("partial.cmdr")
        try #"{"name": "PARTIAL", "credits_tenths": 55}"#.write(to: url, atomically: true, encoding: .utf8)
        let partial = try XCTUnwrap(Commander.load(url))
        XCTAssertEqual(partial.name, "PARTIAL")
        XCTAssertEqual(partial.creditsTenths, 55)
        XCTAssertEqual(partial.cargoCapacity, Commander().cargoCapacity)
    }

    func testGameStartsDockedAndLaunches() {
        let game = EliteGame(savesDir: tempDir("launch"))
        XCTAssertTrue(game.docked)
        XCTAssertEqual(game.screenMode, "TITLE")
        game.launchFromStation()
        XCTAssertFalse(game.docked)
        XCTAssertEqual(game.screenMode, "FLIGHT")
        for _ in 0 ..< 60 { game.update(dt: 1.0 / 60) }
        game.render(canvas: NullCanvas(), gameRect: Rect(0, 0, 1024, 992))
    }

    func testPauseStopsTheFlight() {
        let game = EliteGame(savesDir: tempDir("pause"))
        game.setPaused(true)
        XCTAssertFalse(game.paused, "nothing to pause on the title page")
        game.launchFromStation()
        for _ in 0 ..< 30 { game.update(dt: 1.0 / 60) }

        func distance() -> Double { let p = game.bubble.ships.first!.pos; return p.x + p.y + p.z }
        let before = distance()
        game.setPaused(true)
        game.heldKeys = [.space]
        for _ in 0 ..< 60 { game.update(dt: 1.0 / 60) }
        XCTAssertEqual(distance(), before)
        game.handleKey(.h)            // no hyperspace, and no change of screen, while paused
        game.triggerFunctionKey(8)
        XCTAssertEqual(game.hyperspaceTimer, 0)
        XCTAssertEqual(game.screenMode, "FLIGHT")

        game.handleKey(.space)
        XCTAssertFalse(game.paused)
        XCTAssertTrue(game.heldKeys.isEmpty)
        for _ in 0 ..< 60 { game.update(dt: 1.0 / 60) }
        XCTAssertNotEqual(distance(), before)

        game.setPaused(true)
        game.handleJoyButton(6)       // Menu / Options resumes, and doesn't open the Ship Lab
        XCTAssertFalse(game.paused)
        XCTAssertEqual(game.screenMode, "FLIGHT")
    }

    func testCannotBuyMoreThanStationHas() {
        let game = EliteGame(savesDir: tempDir("buy"))
        game.cmdr.creditsTenths = 100_000
        game.cmdr.cargoCapacity = 35
        XCTAssertEqual(game.marketQuantities[0], 16)   // Food at Lave
        for _ in 0 ..< 25 { game.buyCommodity(0) }
        XCTAssertEqual(game.cmdr.cargo[0], 16)
        XCTAssertEqual(game.marketQuantities[0], 0)
        game.sellCommodity(0, all: false)
        XCTAssertEqual(game.cmdr.cargo[0], 15)
        XCTAssertEqual(game.marketQuantities[0], 1)
    }

    func testCargoCapacityWithKilogramsAndTonnes() {
        let game = EliteGame(savesDir: tempDir("cargo"))
        game.cmdr.creditsTenths = 100_000
        game.cmdr.cargoCapacity = 20
        for _ in 0 ..< 7 { game.buyCommodity(0); game.buyCommodity(1) }
        for _ in 0 ..< 4 { game.buyCommodity(2) }
        game.buyCommodity(5)
        XCTAssertEqual(game.cmdr.cargoTonnesUsed, 19)
        XCTAssertEqual(game.cmdr.cargoTonnesFree, 1)
        for _ in 0 ..< 7 { game.buyCommodity(13) }   // Gold, kg
        game.buyCommodity(14)                         // Platinum, kg
        XCTAssertEqual(game.cmdr.cargo[13], 7)
        XCTAssertEqual(game.cmdr.cargo[14], 1)
        XCTAssertEqual(game.cmdr.cargoTonnesFree, 0)  // 8 kg takes part of the 20th tonne
        game.buyCommodity(8)                          // Machinery must not fit
        XCTAssertEqual(game.cmdr.cargo[8], 0)
    }

    func testRngMatchesFastrand() {
        // WyRand from fastrand 2.5.0: the same seed gives the same stream as the Rust version.
        // Reference values worked out separately from the WyRand definition.
        let a = Rng(seed: 42)
        XCTAssertEqual(a.genU64(), 0xca71_d87c_7698_3989)
        XCTAssertEqual(a.genU64(), 0x7e5b_a615_5208_5fc6)
        XCTAssertEqual(a.genU64(), 0xcdf1_01e3_bab8_8b9f)
        let r = Rng(seed: 7)
        for _ in 0 ..< 1000 {
            let f = r.f64()
            XCTAssertTrue(f >= 0 && f < 1)
        }
    }
}
