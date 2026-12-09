// The clickable BBC function-key strip under the screen, as in the v1.0 Rust key_strip.rs.

public enum FunctionKeyStrip {
    public static let height = 64.0
    public static let count = 12

    public static func specs(docked: Bool, hires: Bool) -> [(String, String, [String])] {
        let first: [(String, String, [String])] = docked
            ? [("F0", "1", ["Launch"]), ("F1", "2", ["Buy", "Cargo"]), ("F2", "3", ["Sell", "Cargo"]), ("F3", "4", ["Equip", "Ship"])]
            : [("F0", "1", ["Front", "View"]), ("F1", "2", ["Rear", "View"]), ("F2", "3", ["Left", "View"]), ("F3", "4", ["Right", "View"])]
        return first + [
            ("F4", "5", ["Long Range", "Chart"]),
            ("F5", "6", ["Short Range", "Chart"]),
            ("F6", "7", ["Data On", "System"]),
            ("F7", "8", ["Market", "Prices"]),
            ("F8", "9", ["Status", "Mode"]),
            ("F9", "0", ["Inventory"]),
            ("TAB", "", ["Ship", "Lab"]),
            ("F12", "", [hires ? "BBC Mode" : "Hi-Res"]),
        ]
    }

    public static func activeIndex(screen: String, view: ViewDir) -> Int? {
        switch screen {
        case "LAB": return 10
        case "FLIGHT":
            switch view { case .front: return 0; case .rear: return 1; case .left: return 2; case .right: return 3 }
        case "BUY": return 1
        case "SELL": return 2
        case "EQUIP": return 3
        case "LONG_CHART": return 4
        case "SHORT_CHART": return 5
        case "SYSTEM_DATA": return 6
        case "MARKET_PRICES": return 7
        case "STATUS": return 8
        case "INVENTORY": return 9
        default: return nil
        }
    }

    /// Where button `i` sits in a strip drawn in `strip`: twelve keys across, as in Manic Miner and Sentinel.
    public static func buttonRect(_ strip: Rect, _ i: Int) -> Rect {
        let s = strip.w / 1024.0
        let margin = 8 * s, gap = 4 * s
        let bw = (strip.w - 2 * margin - gap * Double(count - 1)) / Double(count)
        return Rect(strip.x + margin + Double(i) * (bw + gap), strip.y + 6 * s, bw, strip.h - 12 * s)
    }

    /// Button under a point in 1024-wide logical coordinates (the strip starts at y = 992).
    public static func button(atX lx: Double, y ly: Double) -> Int? {
        let strip = Rect(0, 992, 1024, height)
        for i in 0 ..< count {
            let r = buttonRect(strip, i)
            if lx >= r.x && lx < r.right && ly >= r.y && ly < r.bottom { return i }
        }
        return nil
    }

    /// The strip in the style of Manic Miner and Sentinel: red bevelled keys on a dark bar. The key in
    /// use (the screen showing, or Hi-Res when it is on) is blue.
    public static func render(_ canvas: Canvas, rect: Rect, scale: Double, docked: Bool, screen: String,
                              view: ViewDir, hires: Bool, hover: Int?) {
        let s = max(rect.w / 1024.0, 0.25)
        canvas.fillRect(rect, color: RGB(28, 26, 24), corner: 0)
        canvas.line(Pt(rect.x, rect.y), Pt(rect.right, rect.y), width: max(2 * s, 1), color: RGB(110, 98, 82))
        let active = activeIndex(screen: screen, view: view)
        for (i, (fk, nk, lines)) in specs(docked: docked, hires: hires).enumerated() {
            let r = buttonRect(rect, i)
            let hovered = i == hover
            let on = i == active || (i == count - 1 && hires)
            let base: RGB, top: RGB, bottom: RGB
            if on {
                base = hovered ? RGB(64, 158, 228) : RGB(44, 132, 200)
                top = RGB(110, 195, 255); bottom = RGB(20, 68, 115)
            } else {
                base = hovered ? RGB(218, 52, 34) : RGB(186, 36, 22)
                top = hovered ? RGB(248, 108, 86) : RGB(225, 76, 56); bottom = RGB(112, 16, 10)
            }
            let bevel = max(2 * s, 1)
            canvas.fillRect(Rect(r.x - s, r.y - s, r.w + 2 * s, r.h + 2 * s), color: RGB(12, 10, 10), corner: 4 * s)
            canvas.fillRect(r, color: base, corner: 4 * s)
            canvas.line(Pt(r.x + 2 * s, r.y + s), Pt(r.right - 2 * s, r.y + s), width: bevel, color: top)
            canvas.line(Pt(r.x + 2 * s, r.bottom - 2 * s), Pt(r.right - 2 * s, r.bottom - 2 * s), width: bevel, color: bottom)

            let label = nk.isEmpty ? fk : "\(fk)/\(nk)"
            canvas.text(label, at: Pt(r.centerX, r.y + 4 * s), size: 11 * s, color: RGB(255, 240, 185), align: .centerTop)
            if i == count - 1 {
                // F12: the title, and whether Hi-Res is on, as Manic Miner shows it
                canvas.text("HI-RES", at: Pt(r.centerX, r.y + 19 * s), size: 10 * s, color: RGB(255, 255, 255), align: .centerTop)
                canvas.text(hires ? "ON" : "OFF", at: Pt(r.centerX, r.y + 33 * s), size: 10 * s, color: RGB(255, 228, 110), align: .centerTop)
                continue
            }
            for (j, l) in lines.prefix(2).enumerated() {
                canvas.text(l.uppercased(), at: Pt(r.centerX, r.y + (19 + 14 * Double(j)) * s), size: 10 * s,
                            color: RGB(255, 255, 255), align: .centerTop)
            }
        }
    }
}
