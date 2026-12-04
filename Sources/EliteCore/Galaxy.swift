// The 1984 BBC Elite galaxy and market generator (TT20, TT25, QQ18, QQ23),
// as in the v1.0 Rust galaxy.rs.

import Foundation

public typealias Seed = (UInt16, UInt16, UInt16)

public let baseSeed: Seed = (0x5A4A, 0x0248, 0xB753)
private let pairs = Array("..LEXEGEZACEBISOUSESARMAINDIREA.ERATENBERALAVETIEDORQUANTEISRION".utf8)
private let pairs0 = Array("ABOUSEITILETSTONLONUTHNO..LEXEGEZACEBISOUSESARMAINDIREA.ERATENBERALAVETIEDORQUANTEISRION".utf8)

public let govNames = ["Anarchy", "Feudal", "Multi-government", "Dictatorship", "Communist", "Confederacy",
                       "Democracy", "Corporate State"]
public let econNames = ["Rich Industrial", "Average Industrial", "Poor Industrial", "Mainly Industrial",
                        "Mainly Agricultural", "Rich Agricultural", "Average Agricultural", "Poor Agricultural"]

public struct CommodityType {
    public let name: String
    public let basePrice: Int
    public let gradient: Int
    public let baseQuant: Int
    public let mask: Int
    /// 0 = tonnes, 1 = kilograms, 2 = grams
    public let units: Int
    public var unitStr: String { units == 0 ? "t" : units == 1 ? "kg" : "g" }
}

public let commodities: [CommodityType] = [
    CommodityType(name: "Food", basePrice: 19, gradient: -2, baseQuant: 6, mask: 0x01, units: 0),
    CommodityType(name: "Textiles", basePrice: 20, gradient: -1, baseQuant: 10, mask: 0x03, units: 0),
    CommodityType(name: "Radioactives", basePrice: 65, gradient: -3, baseQuant: 2, mask: 0x07, units: 0),
    CommodityType(name: "Slaves", basePrice: 40, gradient: -5, baseQuant: 226, mask: 0x1F, units: 0),
    CommodityType(name: "Liquor/Wines", basePrice: 83, gradient: -5, baseQuant: 251, mask: 0x0F, units: 0),
    CommodityType(name: "Luxuries", basePrice: 196, gradient: 8, baseQuant: 54, mask: 0x03, units: 0),
    CommodityType(name: "Narcotics", basePrice: 235, gradient: 29, baseQuant: 8, mask: 0x78, units: 0),
    CommodityType(name: "Computers", basePrice: 154, gradient: 14, baseQuant: 56, mask: 0x03, units: 0),
    CommodityType(name: "Machinery", basePrice: 117, gradient: 6, baseQuant: 40, mask: 0x07, units: 0),
    CommodityType(name: "Alloys", basePrice: 78, gradient: 1, baseQuant: 17, mask: 0x1F, units: 0),
    CommodityType(name: "Firearms", basePrice: 124, gradient: 13, baseQuant: 29, mask: 0x07, units: 0),
    CommodityType(name: "Furs", basePrice: 176, gradient: -9, baseQuant: 220, mask: 0x3F, units: 0),
    CommodityType(name: "Minerals", basePrice: 32, gradient: -1, baseQuant: 53, mask: 0x03, units: 0),
    CommodityType(name: "Gold", basePrice: 97, gradient: -1, baseQuant: 66, mask: 0x07, units: 1),
    CommodityType(name: "Platinum", basePrice: 171, gradient: -2, baseQuant: 55, mask: 0x1F, units: 1),
    CommodityType(name: "Gem-Stones", basePrice: 45, gradient: -1, baseQuant: 250, mask: 0x0F, units: 2),
    CommodityType(name: "Alien Items", basePrice: 53, gradient: 15, baseQuant: 192, mask: 0x07, units: 0),
]

// "Goat Soup" description tokens: \u{81}...\u{A4} pick from a row, \u{B0} planet name,
// \u{B1} planet name + "ian", \u{B2} random name.
private let descList: [[String]] = [
    ["fabled", "notable", "well known", "famous", "noted"],
    ["very", "mildly", "most", "reasonably", ""],
    ["ancient", "\u{95}", "great", "vast", "pink"],
    ["\u{9E} \u{9D} plantations", "mountains", "\u{9C}", "\u{94} forests", "oceans"],
    ["shyness", "silliness", "mating traditions", "loathing of \u{86}", "love for \u{86}"],
    ["food blenders", "tourists", "poetry", "discos", "\u{8E}"],
    ["talking tree", "crab", "bat", "lobst", "\u{B2}"],
    ["beset", "plagued", "ravaged", "cursed", "scourged"],
    ["\u{96} civil war", "\u{9B} \u{98} \u{99}s", "a \u{9B} disease", "\u{96} earthquakes", "\u{96} solar activity"],
    ["its \u{83} \u{84}", "the \u{B1} \u{98} \u{99}", "its inhabitants' \u{9A} \u{85}", "\u{A1}", "its \u{8D} \u{8E}"],
    ["juice", "brandy", "water", "brew", "gargle blasters"],
    ["\u{B2}", "\u{99} \u{9E}", "\u{99} \u{9F}", "\u{99} \u{9B}", "\u{9B} \u{9E}"],
    ["fabulous", "exotic", "hoopy", "unusual", "exciting"],
    ["cuisine", "night life", "casinos", "sit coms", " \u{A1} "],
    ["\u{B0}", "The planet \u{B0}", "The world \u{B0}", "This planet", "This world"],
    ["n unremarkable", " boring", " dull", " tedious", " revolting"],
    ["planet", "world", "place", "little planet", "dump"],
    ["wasp", "moth", "grub", "ant", "\u{B2}"],
    ["poet", "arts graduate", "yak", "snail", "slug"],
    ["tropical", "dense", "rain", "impenetrable", "exuberant"],
    ["funny", "weird", "unusual", "strange", "peculiar"],
    ["frequent", "occasional", "unpredictable", "dreadful", "deadly"],
    ["\u{82} \u{81} for \u{8A}", "\u{82} \u{81} for \u{8A} and \u{8A}", "\u{88} by \u{89}", "\u{82} \u{81} for \u{8A} but \u{88} by \u{89}", "a\u{90} \u{91}"],
    ["\u{9B}", "mountain", "edible", "tree", "spotted"],
    ["\u{9F}", "\u{A0}", "\u{87}oid", "\u{93}", "\u{92}"],
    ["ancient", "exceptional", "eccentric", "ingrained", "\u{95}"],
    ["killer", "deadly", "evil", "lethal", "vicious"],
    ["parking meters", "dust clouds", "ice bergs", "rock formations", "volcanoes"],
    ["plant", "tulip", "banana", "corn", "\u{B2}weed"],
    ["\u{B2}", "\u{B1} \u{B2}", "\u{B1} \u{9B}", "inhabitant", "\u{B1} \u{B2}"],
    ["shrew", "beast", "bison", "snake", "wolf"],
    ["leopard", "cat", "monkey", "goat", "fish"],
    ["\u{8C} \u{8B}", "\u{B1} \u{9F} \u{A2}", "its \u{8D} \u{A0} \u{A2}", "\u{A3} \u{A4}", "\u{8C} \u{8B}"],
    ["meat", "cutlet", "steak", "burgers", "soup"],
    ["ice", "mud", "Zero-G", "vacuum", "\u{B1} ultra"],
    ["hockey", "cricket", "karate", "polo", "tennis"],
]

public func tweakSeed(_ s: Seed) -> Seed { (s.1, s.2, s.0 &+ s.1 &+ s.2) }

private func twistWord(_ x: UInt16) -> UInt16 {
    let xh = (x >> 8) & 0xFF, xl = x & 0xFF
    let hi = ((xh << 1) | (xl >> 7)) & 0xFF
    let lo = ((xl << 1) | ((xh >> 7) & 1)) & 0xFF
    return (hi << 8) | lo
}

public func galaxySeed(_ galaxyNum: Int) -> Seed {
    var s = baseSeed
    for _ in 0 ..< (max(galaxyNum - 1, 0) & 7) {
        s = (twistWord(s.0), twistWord(s.1), twistWord(s.2))
    }
    return s
}

/// Capitalises the first letter and lower-cases the rest ("LAVE" -> "Lave").
public func capitalizeWord(_ s: String) -> String {
    guard let f = s.first else { return "" }
    return f.uppercased() + s.dropFirst().lowercased()
}

public struct PlanetarySystem {
    public let index: Int
    public let galaxyNum: Int
    public let seed: Seed
    public let x: Int, y: Int
    public let govtype: Int, economy: Int, techlevel: Int, population: Int
    public let productivity: Int
    public let radius: Int
    public let name: String
    public let species: String
    public let description: String

    init(index: Int, galaxyNum: Int, seed: Seed) {
        var (w0, w1, w2) = seed
        let x = w1 >> 8, y = w0 >> 8
        let gov = (w1 >> 3) & 7
        var econ = (w0 >> 8) & 7
        if gov <= 1 { econ |= 2 }
        var tech = ((w1 >> 8) & 3) + (econ ^ 7)
        tech += gov >> 1
        if gov & 1 == 1 { tech += 1 }
        let pop = 4 * tech + econ + gov + 1
        self.index = index; self.galaxyNum = galaxyNum; self.seed = seed
        self.x = Int(x); self.y = Int(y)
        govtype = Int(gov); economy = Int(econ); techlevel = Int(tech); population = Int(pop)
        productivity = (Int(econ ^ 7) + 3) * (Int(gov) + 4) * Int(pop) * 8
        radius = Int(256 * (((w2 >> 8) & 15) + 11) + x)
        let goat: [UInt8] = [UInt8(w1 & 0xFF), UInt8((w1 >> 8) & 0xFF), UInt8(w2 & 0xFF), UInt8((w2 >> 8) & 0xFF)]

        var chars = ""
        for _ in 0 ..< ((w0 & 0x40) != 0 ? 4 : 3) {
            let p = Int(2 * ((w2 >> 8) & 0x1F))
            (w0, w1, w2) = tweakSeed((w0, w1, w2))
            if pairs[p] != UInt8(ascii: ".") { chars.append(Character(UnicodeScalar(pairs[p]))) }
            if pairs[p + 1] != UInt8(ascii: ".") { chars.append(Character(UnicodeScalar(pairs[p + 1]))) }
        }
        name = chars
        species = PlanetarySystem.makeSpecies(seed)
        description = PlanetarySystem.goatSoup(chars, goat)
    }

    public var displayTechLevel: Int { techlevel + 1 }
    public var governmentName: String { govNames[govtype] }
    public var economyName: String { econNames[economy] }

    private static func makeSpecies(_ seed: Seed) -> String {
        let (_, w1, w2) = seed
        if w2 & 0x80 == 0 { return "Human Colonials" }
        let adj1 = ["Large ", "Fierce ", "Small "]
        let adj2 = ["Green ", "Red ", "Yellow ", "Blue ", "Black ", "Harmless "]
        let adj3 = ["Slimy ", "Bug-Eyed ", "Horned ", "Bony ", "Fat ", "Furry "]
        let nouns = ["Rodents", "Frogs", "Lizards", "Lobsters", "Birds", "Humanoids", "Felines", "Insects"]
        var d = ""
        let a1 = Int((w2 >> 10) & 3); if a1 < adj1.count { d += adj1[a1] }
        let a2 = Int((w2 >> 12) & 7); if a2 < adj2.count { d += adj2[a2] }
        let a3 = Int(((w1 ^ w2) >> 8) & 7); if a3 < adj3.count { d += adj3[a3] }
        d += nouns[Int(((w1 >> 8) &+ UInt16(a3)) & 7)]
        return d
    }

    private static func genRnd(_ r: inout [UInt8]) -> UInt8 {
        let a = (UInt16(r[0]) << 1) & 0xFF
        var x = UInt16(r[0]) + UInt16(r[2])
        if r[0] > 127 { x += 1 }
        r[0] = UInt8(x & 0xFF)
        r[2] = UInt8(a)
        let x2 = UInt16(r[1]) + UInt16(r[3]) + (x >> 8)
        r[1] = UInt8(x2 & 0xFF)
        r[3] = r[2]
        return r[0]
    }

    private static func goatSoup(_ planet: String, _ seed: [UInt8]) -> String {
        var rnd = seed
        func expand(_ source: String) -> String {
            var out = ""
            for sc in source.unicodeScalars {
                let code = sc.value
                if code < 0x80 {
                    out.unicodeScalars.append(sc)
                } else if (0x81 ... 0xA4).contains(code) {
                    let r = genRnd(&rnd)
                    let idx = (r >= 0x33 ? 1 : 0) + (r >= 0x66 ? 1 : 0) + (r >= 0x99 ? 1 : 0) + (r >= 0xCC ? 1 : 0)
                    out += expand(descList[Int(code - 0x81)][idx])
                } else if code == 0xB0 {
                    out += capitalizeWord(planet)
                } else if code == 0xB1 {
                    var p = capitalizeWord(planet)
                    while let last = p.last, "eiEI".contains(last) { p.removeLast() }
                    out += p + "ian"
                } else if code == 0xB2 {
                    let length = (genRnd(&rnd) & 3) + 1
                    var rname = ""
                    for _ in 0 ..< length {
                        let p = Int(2 * (genRnd(&rnd) & 0x3E))
                        if p + 1 < pairs0.count {
                            if pairs0[p] != UInt8(ascii: ".") { rname.append(Character(UnicodeScalar(pairs0[p]))) }
                            if pairs0[p + 1] != UInt8(ascii: ".") { rname.append(Character(UnicodeScalar(pairs0[p + 1]))) }
                        }
                    }
                    out += capitalizeWord(rname)
                }
            }
            return out
        }
        let raw = expand("\u{8F} is \u{97}.")
        guard let f = raw.first else { return raw }
        return f.uppercased() + raw.dropFirst()
    }
}

public func buildGalaxy(_ galaxyNum: Int) -> [PlanetarySystem] {
    var s = galaxySeed(galaxyNum)
    var systems: [PlanetarySystem] = []
    systems.reserveCapacity(256)
    for idx in 0 ..< 256 {
        systems.append(PlanetarySystem(index: idx, galaxyNum: galaxyNum, seed: s))
        for _ in 0 ..< 4 { s = tweakSeed(s) }
    }
    return systems
}

/// Distance in tenths of a light year.
public func distanceBetween(_ a: PlanetarySystem, _ b: PlanetarySystem) -> Int {
    let dx = Double(a.x) - Double(b.x)
    let dy = (Double(a.y) - Double(b.y)) / 2.0
    return asI32((dx * dx + dy * dy).squareRoot() * 4.0)
}

public func generateMarket(_ system: PlanetarySystem, fluctuation: Int) -> (prices: [Int], quantities: [Int]) {
    var prices: [Int] = [], quantities: [Int] = []
    let econ = system.economy
    for item in commodities {
        let vf = fluctuation & item.mask
        let changing = (item.basePrice + vf + econ * item.gradient) & 0xFF
        let price = (changing * 4) / 10
        var quant = (item.baseQuant + vf - econ * item.gradient) & 0xFF
        if quant > 127 { quant = 0 }
        quantities.append(quant & 0x3F)
        prices.append(max(price, 1))
    }
    quantities[quantities.count - 1] = 0  // Alien Items are never sold at stations
    return (prices, quantities)
}
