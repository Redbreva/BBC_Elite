import AppKit
import EliteCore

/// The core's Canvas drawn with Core Graphics, standing in for the egui painter the Rust
/// version used. The context must be flipped (y down), in window points.
final class CGCanvas: Canvas {
    let ctx: CGContext
    /// The picture is widened about `stretchFrom` to the BBC screen's proportions. Everything
    /// drawn is widened, circles too, as on the BBC's own screen; only text keeps its own proportions.
    private let stretch: Double, stretchFrom: Double

    init(_ ctx: CGContext, stretch: Double = 1, from x: Double = 0) {
        self.ctx = ctx
        self.stretch = stretch
        stretchFrom = x
    }

    private func wx(_ x: Double) -> Double { stretchFrom + (x - stretchFrom) * stretch }
    private func cg(_ p: Pt) -> CGPoint { CGPoint(x: wx(p.x), y: p.y) }

    static func color(_ c: RGB, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: a)
    }

    private func cg(_ r: Rect) -> CGRect { CGRect(x: wx(r.x), y: r.y, width: r.w * stretch, height: r.h) }

    func line(_ a: Pt, _ b: Pt, width: Double, color: RGB) {
        ctx.setStrokeColor(CGCanvas.color(color))
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: cg(a))
        ctx.addLine(to: cg(b))
        ctx.strokePath()
    }

    func fillRect(_ r: Rect, color: RGB, corner: Double) {
        ctx.setFillColor(CGCanvas.color(color))
        let rr = cg(r)
        if corner > 0 && rr.width > 2 * corner && rr.height > 2 * corner {
            ctx.addPath(CGPath(roundedRect: rr, cornerWidth: corner, cornerHeight: corner, transform: nil))
            ctx.fillPath()
        } else {
            ctx.fill(rr)
        }
    }

    func strokeRect(_ r: Rect, width: Double, color: RGB, corner: Double) {
        let rr = cg(r).insetBy(dx: width / 2, dy: width / 2)
        guard rr.width > 0, rr.height > 0 else { return }
        ctx.setStrokeColor(CGCanvas.color(color))
        ctx.setLineWidth(width)
        let c = max(corner - width / 2, 0)
        if c > 0 && rr.width > 2 * c && rr.height > 2 * c {
            ctx.addPath(CGPath(roundedRect: rr, cornerWidth: c, cornerHeight: c, transform: nil))
            ctx.strokePath()
        } else {
            ctx.stroke(rr)
        }
    }

    func fillCircle(_ c: Pt, radius: Double, color: RGB) {
        guard radius > 0 else { return }
        ctx.setFillColor(CGCanvas.color(color))
        ctx.fillEllipse(in: cg(Rect(c.x - radius, c.y - radius, 2 * radius, 2 * radius)))
    }

    func strokeCircle(_ c: Pt, radius: Double, width: Double, color: RGB) {
        guard radius > 0 else { return }
        ctx.setStrokeColor(CGCanvas.color(color))
        ctx.setLineWidth(width)
        ctx.strokeEllipse(in: cg(Rect(c.x - radius, c.y - radius, 2 * radius, 2 * radius)))
    }

    func fillPolygon(_ pts: [Pt], color: RGB) {
        guard pts.count >= 3 else { return }
        ctx.setFillColor(CGCanvas.color(color))
        ctx.beginPath()
        ctx.move(to: cg(pts[0]))
        for p in pts.dropFirst() { ctx.addLine(to: cg(p)) }
        ctx.closePath()
        ctx.fillPath()
    }

    func fillRadialGradient(center: Pt, radius: Double, focus: Pt, stops: [(Double, RGB)]) {
        guard radius > 0, stops.count >= 2,
              let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                 colors: stops.map { CGCanvas.color($0.1) } as CFArray,
                                 locations: stops.map { CGFloat($0.0) }) else { return }
        let disc = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
        ctx.saveGState()
        ctx.translateBy(x: stretchFrom * (1 - stretch), y: 0)
        ctx.scaleBy(x: stretch, y: 1)
        ctx.addEllipse(in: disc)
        ctx.clip()
        // From the focus out to a circle that just covers the disc, so the rim gets the last colour.
        let reach = radius + hypot(focus.x - center.x, focus.y - center.y)
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: focus.x, y: focus.y), startRadius: 0,
                               endCenter: CGPoint(x: focus.x, y: focus.y), endRadius: reach,
                               options: [.drawsAfterEndLocation])
        ctx.restoreGState()
    }

    private static var fontCache: [Int: NSFont] = [:]

    /// Menlo, the Mac's nearest relative of egui's built-in monospace font (Hack).
    static func mono(_ size: Double) -> NSFont {
        let key = Int((size * 8).rounded())
        if let f = fontCache[key] { return f }
        let f = NSFont(name: "Menlo-Regular", size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        fontCache[key] = f
        return f
    }

    @discardableResult
    func text(_ s: String, at p: Pt, size: Double, color: RGB, align: TextAlign) -> Rect {
        guard size > 0.5, !s.isEmpty else { return Rect(p.x, p.y, 0, 0) }
        let attrs: [NSAttributedString.Key: Any] = [.font: CGCanvas.mono(size),
                                                    .foregroundColor: NSColor(cgColor: CGCanvas.color(color)) ?? .white]
        let str = NSAttributedString(string: s, attributes: attrs)
        let sz = str.size()
        let ax = wx(p.x)
        let origin: CGPoint
        switch align {
        case .leftTop: origin = CGPoint(x: ax, y: p.y)
        case .centerTop: origin = CGPoint(x: ax - sz.width / 2, y: p.y)
        case .centerCenter: origin = CGPoint(x: ax - sz.width / 2, y: p.y - sz.height / 2)
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        str.draw(at: origin)
        NSGraphicsContext.restoreGraphicsState()
        return Rect(stretchFrom + (origin.x - stretchFrom) / stretch, origin.y, sz.width / stretch, sz.height)
    }

    func pushClip(_ r: Rect) {
        ctx.saveGState()
        ctx.clip(to: cg(r))
    }

    func popClip() { ctx.restoreGState() }
}

/// Draws one whole frame: the game picture (Hi-Res vectors, or the BBC screen as an image)
/// and the function-key strip, letterboxed into `size` as the Rust version laid it out.
enum Frame {
    /// The BBC's 256 x 248 screen was 32 of the usual 40 columns and 31 of the 32 rows, so with a full
    /// screen shown at 4:3 it is 1.1 times as wide as it is high: a fifteenth wider than square pixels.
    static let stretch = 16.0 / 15.0

    struct Layout {
        /// `game` is the picture before widening, as the core draws it; `picture` is where it shows.
        var game: Rect, picture: Rect, strip: Rect
    }

    /// The standard 1024 x 832 frame fitted to the window: the picture in the middle of the
    /// 1024 x 768 area with black bars beside it, over the key strip.
    static func layout(_ size: CGSize, showStrip: Bool) -> Layout {
        let stripH = showStrip ? FunctionKeyStrip.height : 0
        let lw = 1024.0, lh = 768.0
        let scale = max(min(size.width / lw, size.height / (lh + stripH)), 0.1)
        let ox = (size.width - lw * scale) / 2, oy = (size.height - (lh + stripH) * scale) / 2
        let h = lh * scale, w = h * 1024 / 992
        let px = ox + (lw * scale - w * stretch) / 2
        return Layout(game: Rect(px, oy, w, h), picture: Rect(px, oy, w * stretch, h),
                      strip: Rect(ox, oy + h, lw * scale, stripH * scale))
    }

    static func bbcImage(_ r: Renderer) -> CGImage? {
        let w = Renderer.logicalW * 4, h = Renderer.logicalH * 4
        let bytes = r.bbcImageRGBA()
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func draw(_ game: EliteGame, in ctx: CGContext, size: CGSize) {
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(origin: .zero, size: size))
        let l = layout(size, showStrip: game.showKeyStrip)
        let picture = CGRect(x: l.picture.x, y: l.picture.y, width: l.picture.w, height: l.picture.h)
        ctx.saveGState()
        ctx.clip(to: picture)
        game.render(canvas: CGCanvas(ctx, stretch: stretch, from: l.game.x), gameRect: l.game)
        ctx.restoreGState()
        if !game.renderer.hiresMode, let img = bbcImage(game.renderer) {
            // The image is the right way up in a flipped context only if drawn upside down.
            ctx.saveGState()
            ctx.interpolationQuality = .medium
            ctx.translateBy(x: l.picture.x, y: l.picture.bottom)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: l.picture.w, height: l.picture.h))
            ctx.restoreGState()
        }
        if game.showKeyStrip {
            FunctionKeyStrip.render(CGCanvas(ctx), rect: l.strip, scale: l.strip.w / 1024, docked: game.docked,
                                    screen: game.screenMode, view: game.viewDir,
                                    hires: game.renderer.hiresMode, hover: game.hoverStripButton)
        }
    }
}
