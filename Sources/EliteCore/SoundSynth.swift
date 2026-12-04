// BBC Micro SN76489-style sound effects: square-wave sweeps and 15-bit LFSR noise,
// generated as 16-bit 22050 Hz mono WAV data, as in the v1.0 Rust sound.rs.

import Foundation

public enum SoundSynth {
    public static let sampleRate = 22050

    /// Every effect the game asks for, by name.
    public static func allSounds() -> [String: Data] {
        [
            "beep": sweep(1150, 1150, 0.055, 0.30, 0, 0),
            "boop": sweep(340, 250, 0.14, 0.35, 0, 0),
            "laser_pulse": sweep(1550, 290, 0.12, 0.38, 0.15, 0),
            "laser_beam": sweep(1900, 520, 0.14, 0.38, 0.25, 45),
            "laser_military": sweep(2300, 180, 0.16, 0.42, 0.30, 60),
            "laser_mining": sweep(680, 140, 0.24, 0.42, 0.35, 22),
            "explosion": noise(0.65, 0.50, 900, 95),
            "shield_hit": noise(0.18, 0.42, 1300, 260),
            "hit_enemy": sweep(620, 190, 0.09, 0.35, 0.45, 0),
            "missile": noise(0.45, 0.38, 1800, 420),
            "ecm": sweep(900, 2200, 0.40, 0.32, 0.1, 28),
            "warning": sweep(980, 740, 0.16, 0.35, 0, 18),
            "scoop": sweep(440, 1320, 0.22, 0.35, 0, 0),
            "hyperspace": sweep(180, 1650, 1.1, 0.36, 0.25, 16),
            "dock": sweep(523.25, 1046.5, 0.28, 0.32, 0, 12),
        ]
    }

    static func wav(_ samples: [Int16]) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let size = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + size)
        d.append(contentsOf: Array("WAVEfmt ".utf8)); u32(16)
        u16(1); u16(1); u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(size)
        for s in samples { u16(UInt16(bitPattern: s)) }
        return d
    }

    static func sample(_ v: Double) -> Int16 { Int16(min(max(v, -32767), 32767)) }

    public static func sweep(_ f0: Double, _ f1: Double, _ dur: Double, _ vol: Double, _ noiseMix: Double, _ modHz: Double) -> Data {
        let n = Int(Double(sampleRate) * dur)
        var out: [Int16] = []
        out.reserveCapacity(n)
        var phase = 0.0
        var lfsr: UInt16 = 0x4000
        for i in 0 ..< n {
            let t = Double(i) / Double(max(n, 1))
            var freq = f0 + (f1 - f0) * t
            if modHz > 0 { freq *= 1 + 0.18 * sin(2 * Double.pi * modHz * (Double(i) / Double(sampleRate))) }
            phase += freq / Double(sampleRate)
            let sq = phase.truncatingRemainder(dividingBy: 1) < 0.5 ? 1.0 : -1.0
            var v = sq
            if noiseMix > 0 {
                if i % 12 == 0 {
                    let bit = (lfsr ^ (lfsr >> 1)) & 1
                    lfsr = (lfsr >> 1) | (bit << 14)
                }
                v = (1 - noiseMix) * sq + noiseMix * (lfsr & 1 != 0 ? 1 : -1)
            }
            out.append(sample(v * vol * (1 - 0.65 * t) * 32767))
        }
        return wav(out)
    }

    public static func noise(_ dur: Double, _ vol: Double, _ startRate: Double, _ endRate: Double) -> Data {
        let n = Int(Double(sampleRate) * dur)
        var out: [Int16] = []
        out.reserveCapacity(n)
        var lfsr: UInt16 = 0x7FFF
        var acc = 0.0
        for i in 0 ..< n {
            let t = Double(i) / Double(max(n, 1))
            acc += (startRate + (endRate - startRate) * t) / Double(sampleRate)
            if acc >= 1 {
                acc -= 1
                let bit = (lfsr ^ (lfsr >> 1)) & 1
                lfsr = (lfsr >> 1) | (bit << 14)
            }
            out.append(sample((lfsr & 1 != 0 ? 1.0 : -1.0) * vol * pow(1 - t, 1.3) * 32767))
        }
        return wav(out)
    }
}
