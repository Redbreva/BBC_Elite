// The same WyRand generator as the Rust crate fastrand 2.5 used by the v1.0 Rust version,
// so that a seeded Swift run can be checked number for number against the Rust one.

public final class Rng {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    /// Where new generators get their seed. Normally random; Trace swaps in a fixed sequence.
    public static var seedSource: () -> UInt64 = { UInt64.random(in: .min ... .max) }

    /// Equivalent of `fastrand::Rng::new()`.
    public static func make() -> Rng { Rng(seed: seedSource()) }

    public func genU64() -> UInt64 {
        let s = state &+ 0x2d35_8dcc_aa6c_78a5
        state = s
        let t = s.multipliedFullWidth(by: s ^ 0x8bb8_4b93_962e_acc9)
        return t.low ^ t.high
    }

    private func genModU64(_ n: UInt64) -> UInt64 {
        var r = genU64()
        var hi = r.multipliedFullWidth(by: n).high
        var lo = r &* n
        if lo < n {
            let t = (0 &- n) % n
            while lo < t {
                r = genU64()
                hi = r.multipliedFullWidth(by: n).high
                lo = r &* n
            }
        }
        return hi
    }

    /// `rng.f64()`: uniform in 0..<1.
    public func f64() -> Double {
        let mul = 1.0 / Double(UInt64(1) << 63)
        while true {
            let x = Double(genU64() >> 1) * mul
            if x < 1.0 { return x }
        }
    }

    /// `rng.usize(low..=high)`.
    public func usize(_ range: ClosedRange<Int>) -> Int {
        let len = UInt64(range.upperBound - range.lowerBound) &+ 1
        return range.lowerBound + Int(genModU64(len))
    }

    /// `rng.usize(low..high)`.
    public func usize(_ range: Range<Int>) -> Int {
        usize(range.lowerBound ... range.upperBound - 1)
    }

    /// `rng.u8(0..=255)`: the full range takes the low byte of one draw.
    public func u8Full() -> UInt8 {
        UInt8(truncatingIfNeeded: UInt32(truncatingIfNeeded: genU64()))
    }

    public func range(_ low: Double, _ high: Double) -> Double {
        low + f64() * (high - low)
    }
}
