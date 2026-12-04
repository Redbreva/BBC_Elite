// Commander profile, equipment catalogue, ratings and .cmdr save files,
// as in the v1.0 Rust commander.rs. Saves stay readable by (and from) the v1.0 versions.

import Foundation

public struct EquipmentItem {
    public let key: String
    public let name: String
    public let techLevel: Int
    /// In tenths of a credit.
    public let price: Int
}

public let equipmentCatalog: [EquipmentItem] = [
    EquipmentItem(key: "FUEL", name: "Fuel", techLevel: 1, price: 2),
    EquipmentItem(key: "MISSILE", name: "Missile", techLevel: 1, price: 300),
    EquipmentItem(key: "LARGE_CARGO", name: "Large Cargo Bay", techLevel: 1, price: 4000),
    EquipmentItem(key: "ECM", name: "E.C.M. System", techLevel: 2, price: 6000),
    EquipmentItem(key: "PULSE_LASER", name: "Pulse Laser", techLevel: 3, price: 4000),
    EquipmentItem(key: "BEAM_LASER", name: "Beam Laser", techLevel: 4, price: 10000),
    EquipmentItem(key: "FUEL_SCOOPS", name: "Fuel Scoops", techLevel: 5, price: 5250),
    EquipmentItem(key: "ESCAPE_CAPSULE", name: "Escape Capsule", techLevel: 6, price: 10000),
    EquipmentItem(key: "ENERGY_BOMB", name: "Energy Bomb", techLevel: 7, price: 9000),
    EquipmentItem(key: "ENERGY_UNIT", name: "Extra Energy Unit", techLevel: 8, price: 15000),
    EquipmentItem(key: "DOCKING_COMP", name: "Docking Computers", techLevel: 9, price: 15000),
    EquipmentItem(key: "GAL_HYPERDRIVE", name: "Galactic Hyperdrive", techLevel: 10, price: 50000),
    EquipmentItem(key: "MINING_LASER", name: "Mining Laser", techLevel: 10, price: 8000),
    EquipmentItem(key: "MILITARY_LASER", name: "Military Laser", techLevel: 10, price: 60000),
]

public func laserPower(_ type: String) -> Int {
    switch type {
    case "PULSE_LASER": return 1
    case "MINING_LASER": return 2
    case "BEAM_LASER": return 3
    case "MILITARY_LASER": return 5
    default: return 0
    }
}

public func laserDisplayName(_ type: String) -> String {
    switch type {
    case "PULSE_LASER": return "Pulse"
    case "BEAM_LASER": return "Beam"
    case "MINING_LASER": return "Mining"
    case "MILITARY_LASER": return "Military"
    default: return "None"
    }
}

public struct Commander: Codable {
    public var name = "JAMESON"
    public var galaxyNum = 1
    public var currSystem = 7      // Lave
    public var targetSystem = 7
    public var creditsTenths = 1000 // 100.0 Cr
    public var fuelTenths = 70      // 7.0 LY
    public var maxFuelTenths = 70
    public var cargoCapacity = 20
    public var cargo = [Int](repeating: 0, count: 17)
    public var lasers = ["FRONT": "PULSE_LASER", "REAR": "NONE", "LEFT": "NONE", "RIGHT": "NONE"]
    public var missiles = 3
    public var largeCargoBay = false
    public var ecmSystem = false
    public var fuelScoops = false
    public var escapeCapsule = false
    public var energyBomb = false
    public var extraEnergyUnit = false
    public var navalEnergyUnit = false
    public var dockingComputer = false
    public var galacticHyperdrive = false
    public var legalStatus = 0
    public var scoreKills = 0
    public var marketFluct = 0
    public var mission1Stage = 0
    public var mission2Stage = 0

    public init() {}

    enum CodingKeys: String, CodingKey, CaseIterable {
        case name, galaxyNum = "galaxy_num", currSystem = "curr_system", targetSystem = "target_system"
        case creditsTenths = "credits_tenths", fuelTenths = "fuel_tenths", maxFuelTenths = "max_fuel_tenths"
        case cargoCapacity = "cargo_capacity", cargo, lasers, missiles, largeCargoBay = "large_cargo_bay"
        case ecmSystem = "ecm_system", fuelScoops = "fuel_scoops", escapeCapsule = "escape_capsule"
        case energyBomb = "energy_bomb", extraEnergyUnit = "extra_energy_unit"
        case navalEnergyUnit = "naval_energy_unit", dockingComputer = "docking_computer"
        case galacticHyperdrive = "galactic_hyperdrive", legalStatus = "legal_status", scoreKills = "score_kills"
        case marketFluct = "market_fluct", mission1Stage = "mission1_stage", mission2Stage = "mission2_stage"
    }

    // Like the Rust `#[serde(default)]`: any missing field keeps its new-commander value.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ d: T) throws -> T { try c.decodeIfPresent(T.self, forKey: k) ?? d }
        let d = Commander()
        name = try get(.name, d.name)
        galaxyNum = try get(.galaxyNum, d.galaxyNum)
        currSystem = try get(.currSystem, d.currSystem)
        targetSystem = try get(.targetSystem, d.targetSystem)
        creditsTenths = try get(.creditsTenths, d.creditsTenths)
        fuelTenths = try get(.fuelTenths, d.fuelTenths)
        maxFuelTenths = try get(.maxFuelTenths, d.maxFuelTenths)
        cargoCapacity = try get(.cargoCapacity, d.cargoCapacity)
        cargo = try get(.cargo, d.cargo)
        lasers = try get(.lasers, d.lasers)
        missiles = try get(.missiles, d.missiles)
        largeCargoBay = try get(.largeCargoBay, d.largeCargoBay)
        ecmSystem = try get(.ecmSystem, d.ecmSystem)
        fuelScoops = try get(.fuelScoops, d.fuelScoops)
        escapeCapsule = try get(.escapeCapsule, d.escapeCapsule)
        energyBomb = try get(.energyBomb, d.energyBomb)
        extraEnergyUnit = try get(.extraEnergyUnit, d.extraEnergyUnit)
        navalEnergyUnit = try get(.navalEnergyUnit, d.navalEnergyUnit)
        dockingComputer = try get(.dockingComputer, d.dockingComputer)
        galacticHyperdrive = try get(.galacticHyperdrive, d.galacticHyperdrive)
        legalStatus = try get(.legalStatus, d.legalStatus)
        scoreKills = try get(.scoreKills, d.scoreKills)
        marketFluct = try get(.marketFluct, d.marketFluct)
        mission1Stage = try get(.mission1Stage, d.mission1Stage)
        mission2Stage = try get(.mission2Stage, d.mission2Stage)
        while cargo.count < 17 { cargo.append(0) }
    }

    public var creditsStr: String { String(format: "%.1f", Double(creditsTenths) / 10.0) }

    public var cargoGramsUsed: Int {
        var total = 0
        for (idx, qty) in cargo.enumerated() {
            let q = max(qty, 0)
            if idx == 13 || idx == 14 { total += q * 1_000 }
            else if idx == 15 { total += q }
            else { total += q * 1_000_000 }
        }
        return total
    }
    public var cargoGramsFree: Int { max(cargoCapacity * 1_000_000 - cargoGramsUsed, 0) }
    public var cargoTonnesUsed: Int { (cargoGramsUsed + 999_999) / 1_000_000 }
    public var cargoTonnesFree: Int { max(cargoCapacity - cargoTonnesUsed, 0) }

    public var legalString: String {
        legalStatus == 0 ? "Clean" : legalStatus < 50 ? "Offender" : "Fugitive"
    }

    public var ratingString: String {
        let k = scoreKills
        if k < 8 { return "Harmless" }
        if k < 16 { return "Mostly Harmless" }
        if k < 32 { return "Poor" }
        if k < 64 { return "Average" }
        if k < 128 { return "Above Average" }
        if k < 512 { return "Competent" }
        if k < 2560 { return "Dangerous" }
        if k < 6400 { return "Deadly" }
        return "---- E L I T E ----"
    }

    public func laser(_ view: ViewDir) -> String { lasers[view.rawValue] ?? "NONE" }

    /// The save file in the same pretty JSON layout as the Rust version (serde_json).
    public func jsonText() -> String {
        func q(_ s: String) -> String {
            var o = "\""
            for ch in s.unicodeScalars {
                switch ch {
                case "\"": o += "\\\""
                case "\\": o += "\\\\"
                case "\n": o += "\\n"
                default: o.unicodeScalars.append(ch)
                }
            }
            return o + "\""
        }
        var lines: [String] = []
        lines.append("  \"name\": \(q(name))")
        lines.append("  \"galaxy_num\": \(galaxyNum)")
        lines.append("  \"curr_system\": \(currSystem)")
        lines.append("  \"target_system\": \(targetSystem)")
        lines.append("  \"credits_tenths\": \(creditsTenths)")
        lines.append("  \"fuel_tenths\": \(fuelTenths)")
        lines.append("  \"max_fuel_tenths\": \(maxFuelTenths)")
        lines.append("  \"cargo_capacity\": \(cargoCapacity)")
        lines.append("  \"cargo\": [\n" + cargo.map { "    \($0)" }.joined(separator: ",\n") + "\n  ]")
        let laserKeys = ["FRONT", "REAR", "LEFT", "RIGHT"] + lasers.keys.filter { !["FRONT", "REAR", "LEFT", "RIGHT"].contains($0) }.sorted()
        lines.append("  \"lasers\": {\n" + laserKeys.compactMap { k in lasers[k].map { "    \(q(k)): \(q($0))" } }.joined(separator: ",\n") + "\n  }")
        lines.append("  \"missiles\": \(missiles)")
        lines.append("  \"large_cargo_bay\": \(largeCargoBay)")
        lines.append("  \"ecm_system\": \(ecmSystem)")
        lines.append("  \"fuel_scoops\": \(fuelScoops)")
        lines.append("  \"escape_capsule\": \(escapeCapsule)")
        lines.append("  \"energy_bomb\": \(energyBomb)")
        lines.append("  \"extra_energy_unit\": \(extraEnergyUnit)")
        lines.append("  \"naval_energy_unit\": \(navalEnergyUnit)")
        lines.append("  \"docking_computer\": \(dockingComputer)")
        lines.append("  \"galactic_hyperdrive\": \(galacticHyperdrive)")
        lines.append("  \"legal_status\": \(legalStatus)")
        lines.append("  \"score_kills\": \(scoreKills)")
        lines.append("  \"market_fluct\": \(marketFluct)")
        lines.append("  \"mission1_stage\": \(mission1Stage)")
        lines.append("  \"mission2_stage\": \(mission2Stage)")
        return "{\n" + lines.joined(separator: ",\n") + "\n}"
    }

    public static func load(_ url: URL) -> Commander? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Commander.self, from: data)
    }

    public static func presets() -> [(String, Commander)] {
        var maxC = Commander()
        maxC.name = "MAX_EQUIPPED"; maxC.targetSystem = 129  // Zaonce
        maxC.creditsTenths = 250000; maxC.cargoCapacity = 35; maxC.missiles = 4
        maxC.largeCargoBay = true; maxC.ecmSystem = true; maxC.fuelScoops = true; maxC.escapeCapsule = true
        maxC.energyBomb = true; maxC.extraEnergyUnit = true; maxC.navalEnergyUnit = true
        maxC.dockingComputer = true; maxC.galacticHyperdrive = true; maxC.scoreKills = 640
        maxC.lasers = ["FRONT": "MILITARY_LASER", "REAR": "MILITARY_LASER", "LEFT": "BEAM_LASER", "RIGHT": "MINING_LASER"]

        var con = Commander()
        con.name = "CONSTRICTOR_HUNT"; con.currSystem = 36; con.targetSystem = 36  // Reesdice
        con.creditsTenths = 85000; con.cargoCapacity = 35; con.missiles = 4
        con.largeCargoBay = true; con.ecmSystem = true; con.fuelScoops = true; con.escapeCapsule = true
        con.energyBomb = true; con.extraEnergyUnit = true; con.dockingComputer = true
        con.scoreKills = 300; con.mission1Stage = 2
        con.lasers["FRONT"] = "MILITARY_LASER"; con.lasers["REAR"] = "BEAM_LASER"

        return [("JAMESON.cmdr", Commander()), ("MAX_EQUIPPED.cmdr", maxC), ("CONSTRICTOR_HUNT.cmdr", con)]
    }
}

/// Writes the three preset commanders if missing and lists the .cmdr files, sorted.
@discardableResult
public func ensureDefaultSaves(_ dir: URL) -> [String] {
    let fm = FileManager.default
    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    for (file, cmdr) in Commander.presets() {
        let url = dir.appendingPathComponent(file)
        if !fm.fileExists(atPath: url.path) {
            try? cmdr.jsonText().write(to: url, atomically: true, encoding: .utf8)
        }
    }
    let names = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
    return names.filter { $0.hasSuffix(".cmdr") }.sorted()
}
