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

    /// Button under a point in 1024-wide logical coordinates (the strip starts at y = 992).
    public static func button(atX lx: Double, y ly: Double) -> Int? {
        if !(0 ... 1024).contains(lx) || !(992 ... 992 + height).contains(ly) { return nil }
        let idx = Int((lx / (1024.0 / Double(count))).rounded(.down))
        return idx < count ? idx : nil
    }

    public static func render(_ canvas: Canvas, rect: Rect, scale: Double, docked: Bool, screen: String,
                              view: ViewDir, hires: Bool, hover: Int?) {
        canvas.fillRect(rect, color: RGB(16, 17, 22), corner: 0)
        canvas.line(Pt(rect.x, rect.y), Pt(rect.right, rect.y), width: 1 * scale, color: RGB(70, 75, 95))
        let active = activeIndex(screen: screen, view: view)
        let bw = rect.w / Double(count)
        for (i, (fk, nk, lines)) in specs(docked: docked, hires: hires).enumerated() {
            let bx = rect.x + Double(i) * bw
            let w = (rect.x + Double(i + 1) * bw) - bx
            let br = Rect(bx + 1 * scale, rect.y + 3 * scale, w - 2 * scale, rect.h - 6 * scale)
            let isActive = i == active, isHover = i == hover
            let (bg, border): (RGB, RGB) = isActive ? (RGB(34, 38, 52), RGB(235, 195, 65))
                : isHover ? (RGB(28, 30, 42), RGB(130, 140, 170)) : (RGB(21, 22, 29), RGB(46, 49, 62))
            let corner = (3 * scale).rounded()
            canvas.fillRect(br, color: bg, corner: corner)
            canvas.strokeRect(br, width: 1 * scale, color: border, corner: corner)

            let fCol = fk.hasPrefix("F") ? RGB(175, 80, 80) : RGB(110, 130, 170)
            let fr = canvas.text(fk, at: Pt(br.x + 5 * scale, br.y + 4 * scale), size: 12 * scale, color: fCol, align: .leftTop)
            if !nk.isEmpty {
                let sr = canvas.text("/", at: Pt(fr.right + 2 * scale, br.y + 4 * scale), size: 12 * scale, color: RGB(80, 85, 105), align: .leftTop)
                canvas.text(nk, at: Pt(sr.right + 2 * scale, br.y + 4 * scale), size: 12 * scale,
                            color: isActive ? RGB(255, 235, 100) : RGB(230, 230, 240), align: .leftTop)
            }
            let lc = isActive ? RGB(255, 235, 120) : isHover ? RGB(255, 255, 255) : RGB(220, 220, 230)
            let spacing = 13 * scale
            let startY = br.y + 20 * scale + ((br.h - 20 * scale) - Double(lines.count) * spacing) * 0.5
            for (j, l) in lines.enumerated() {
                canvas.text(l, at: Pt(br.centerX, startY + (Double(j) + 0.5) * spacing), size: 11.5 * scale, color: lc, align: .centerCenter)
            }
        }
    }
}
