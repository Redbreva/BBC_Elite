// Ship blueprint types and the ship lists from the v1.0 Rust ships_data.rs.
// The blueprint data itself is in ShipsData.swift.

public struct Edge {
    public let v0: Int, v1: Int, f0: Int, f1: Int
    init(_ v0: Int, _ v1: Int, _ f0: Int, _ f1: Int) { self.v0 = v0; self.v1 = v1; self.f0 = f0; self.f1 = f1 }
}

public struct Face {
    public let nx: Double, ny: Double, nz: Double, px: Double, py: Double, pz: Double
    init(_ nx: Double, _ ny: Double, _ nz: Double, _ px: Double, _ py: Double, _ pz: Double) {
        self.nx = nx; self.ny = ny; self.nz = nz; self.px = px; self.py = py; self.pz = pz
    }
}

public struct ShipBlueprint {
    public let idCode: String
    public let name: String
    /// station, trader, pirate, cop, bounty_hunter, thargoid, thargon, missile, asteroid, cargo, shuttle, boss
    public let role: String
    public let vertices: [V3]
    public let edges: [Edge]
    public let faces: [Face]
    public let maxSpeed: Double
    public let turnRate: Double
    public let energy: Int
    public let laserPower: Int
    public let missiles: Int
    /// In tenths of a credit.
    public let bounty: Int
    public let scoopable: Bool
    public let sizeRadius: Double
    public let gunVertex: Int

    public static func named(_ code: String) -> ShipBlueprint { all[code]! }
}

public let titleParadeShips = [
    "COBRA_MK3", "CORIOLIS", "VIPER", "PYTHON", "BOA", "FER_DE_LANCE", "ASP_MK2", "THARGOID", "ANACONDA",
    "MAMBA", "KRAIT", "SIDEWINDER", "ADDER", "GECKO", "MORAY", "CONSTRICTOR", "COUGAR", "DODO",
]

public let allShipKeys = [
    "CORIOLIS", "DODO", "COBRA_MK3", "COBRA_MK1", "VIPER", "PYTHON", "BOA", "ANACONDA", "FER_DE_LANCE",
    "ASP_MK2", "SIDEWINDER", "MAMBA", "KRAIT", "ADDER", "GECKO", "MORAY", "WORM", "WOLF_MK2", "CONSTRICTOR",
    "COUGAR", "THARGOID", "THARGON", "SHUTTLE", "TRANSPORTER", "MISSILE", "ASTEROID", "BOULDER", "SPLINTER",
    "CARGO", "PLATE", "ESCAPE_POD",
]
