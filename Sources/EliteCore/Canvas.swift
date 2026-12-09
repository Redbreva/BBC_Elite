// Drawing interface for the Hi-Res vector mode and the function-key strip. The app draws it
// with Core Graphics; the BBC mode draws into PixelBuffer instead and never touches it.

public struct RGB: Equatable, Hashable {
    public var r: UInt8, g: UInt8, b: UInt8
    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) { self.r = r; self.g = g; self.b = b }
}

public struct Pt {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

public struct Rect {
    public var x: Double, y: Double, w: Double, h: Double
    public init(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
    public var right: Double { x + w }
    public var bottom: Double { y + h }
    public var centerX: Double { x + w / 2 }
}

public enum TextAlign { case leftTop, centerTop, centerCenter }

public protocol Canvas: AnyObject {
    func line(_ a: Pt, _ b: Pt, width: Double, color: RGB)
    func fillRect(_ r: Rect, color: RGB, corner: Double)
    /// Stroke drawn inside the rectangle (egui StrokeKind::Inside).
    func strokeRect(_ r: Rect, width: Double, color: RGB, corner: Double)
    func fillCircle(_ c: Pt, radius: Double, color: RGB)
    func strokeCircle(_ c: Pt, radius: Double, width: Double, color: RGB)
    func fillPolygon(_ pts: [Pt], color: RGB)
    /// A disc filled with a smooth radial gradient: `stops` run from the focus (0) out to the rim (1).
    func fillRadialGradient(center: Pt, radius: Double, focus: Pt, stops: [(Double, RGB)])
    /// Monospaced text; returns the drawn rectangle.
    @discardableResult func text(_ s: String, at p: Pt, size: Double, color: RGB, align: TextAlign) -> Rect
    func pushClip(_ r: Rect)
    func popClip()
}

/// A canvas that draws nothing (BBC mode in tests and traces).
public final class NullCanvas: Canvas {
    public init() {}
    public func line(_ a: Pt, _ b: Pt, width: Double, color: RGB) {}
    public func fillRect(_ r: Rect, color: RGB, corner: Double) {}
    public func strokeRect(_ r: Rect, width: Double, color: RGB, corner: Double) {}
    public func fillCircle(_ c: Pt, radius: Double, color: RGB) {}
    public func strokeCircle(_ c: Pt, radius: Double, width: Double, color: RGB) {}
    public func fillPolygon(_ pts: [Pt], color: RGB) {}
    public func fillRadialGradient(center: Pt, radius: Double, focus: Pt, stops: [(Double, RGB)]) {}
    public func text(_ s: String, at p: Pt, size: Double, color: RGB, align: TextAlign) -> Rect {
        Rect(p.x, p.y, Double(s.count) * size * 0.6, size)
    }
    public func pushClip(_ r: Rect) {}
    public func popClip() {}
}

/// The 256x248 BBC Mode 4 / Mode 5 screen, drawn pixel by pixel as in the Rust version.
public final class PixelBuffer {
    public let width: Int, height: Int
    public var pixels: [RGB]
    var clip: (Int, Int, Int, Int)?

    public init(width: Int, height: Int) {
        self.width = width; self.height = height
        pixels = Array(repeating: RGB(0, 0, 0), count: width * height)
    }

    public func clear(_ c: RGB) {
        for i in pixels.indices { pixels[i] = c }
    }

    public func setClip(_ r: (Int, Int, Int, Int)?) { clip = r }

    @inline(__always) public func set(_ x: Int, _ y: Int, _ c: RGB) {
        if x < 0 || x >= width || y < 0 || y >= height { return }
        if let (cx, cy, cw, ch) = clip, x < cx || x >= cx + cw || y < cy || y >= cy + ch { return }
        pixels[y * width + x] = c
    }

    public func line(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGB) {
        var x = x0, y = y0
        let dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1
        let dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        while true {
            set(x, y, c)
            if x == x1 && y == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; x += sx }
            if e2 <= dx { err += dx; y += sy }
        }
    }

    public func fillRect(_ rx: Int, _ ry: Int, _ rw: Int, _ rh: Int, _ c: RGB) {
        if rw <= 0 || rh <= 0 { return }
        for y in ry ..< ry + rh { for x in rx ..< rx + rw { set(x, y, c) } }
    }

    public func strokeRect(_ rx: Int, _ ry: Int, _ rw: Int, _ rh: Int, _ c: RGB) {
        if rw <= 0 || rh <= 0 { return }
        line(rx, ry, rx + rw - 1, ry, c)
        line(rx, ry + rh - 1, rx + rw - 1, ry + rh - 1, c)
        line(rx, ry, rx, ry + rh - 1, c)
        line(rx + rw - 1, ry, rx + rw - 1, ry + rh - 1, c)
    }

    public func circle(_ cx: Int, _ cy: Int, _ r: Int, _ c: RGB, filled: Bool) {
        if r <= 0 { set(cx, cy, c); return }
        if filled {
            for dy in -r ... r {
                let hw = Int(Double(r * r - dy * dy).squareRoot())
                for dx in -hw ... hw { set(cx + dx, cy + dy, c) }
            }
            return
        }
        var x = r, y = 0, err = 1 - x
        while x >= y {
            set(cx + x, cy + y, c); set(cx + y, cy + x, c)
            set(cx - y, cy + x, c); set(cx - x, cy + y, c)
            set(cx - x, cy - y, c); set(cx - y, cy - x, c)
            set(cx + y, cy - x, c); set(cx + x, cy - y, c)
            y += 1
            if err < 0 { err += 2 * y + 1 } else { x -= 1; err += 2 * (y - x) + 1 }
        }
    }

    public func ellipse(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int, _ c: RGB) {
        arc(cx, cy, rx, ry, c, steps: 72, sweep: 2 * Double.pi)
    }

    public func lowerArc(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int, _ c: RGB) {
        arc(cx, cy, rx, ry, c, steps: 36, sweep: Double.pi)
    }

    private func arc(_ cx: Int, _ cy: Int, _ rx: Int, _ ry: Int, _ c: RGB, steps: Int, sweep: Double) {
        var prev: (Int, Int)?
        for i in 0 ... steps {
            let ang = Double(i) * sweep / Double(steps)
            let px = asI32((Double(cx) + Double(rx) * cosD(ang)).rounded())
            let py = asI32((Double(cy) + Double(ry) * sinD(ang)).rounded())
            if let (ox, oy) = prev { line(ox, oy, px, py, c) }
            prev = (px, py)
        }
    }

    public func text(_ s: String, _ x0: Int, _ y: Int, _ c: RGB, center: Bool) {
        var x = x0
        if center { x -= (s.count * 8) / 2 }
        for ch in s {
            if ch != " " {
                let rows = BBCFont.glyph(ch)
                for (ry, row) in rows.enumerated() where row != 0 {
                    for rx in 0 ..< 8 where row & (0x80 >> rx) != 0 { set(x + rx, y + ry, c) }
                }
            }
            x += 8
        }
    }
}

import Foundation
@inline(__always) func cosD(_ a: Double) -> Double { Foundation.cos(a) }
@inline(__always) func sinD(_ a: Double) -> Double { Foundation.sin(a) }
