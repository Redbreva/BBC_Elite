// Keyboard and Xbox / PlayStation controller input, as in the v1.0 Rust controller.rs.

import Foundation

public enum Key: String, Hashable, CaseIterable {
    case a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q, r, s, t, u, v, w, x, y, z
    case num0, num1, num2, num3, num4, num5, num6, num7, num8, num9
    case f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12
    case up, down, left, right, enter, space, escape, tab, backspace, backtick, comma, period, slash
}

/// One reading of the controller. Stick y is +1 when pulled back (down), as in SDL.
public struct PadState {
    public var connected = false
    public var name = ""
    public var lx = 0.0, ly = 0.0, rx = 0.0, ry = 0.0, l2 = 0.0, r2 = 0.0
    /// Bits: 0 A/Cross, 1 B/Circle, 2 X/Square, 3 Y/Triangle, 4 View/Create, 5 Guide/PS, 6 Menu/Options,
    /// 7 L3, 8 R3, 9 LB/L1, 10 RB/R1, 11-14 D-pad up/down/left/right, 15 Share/touchpad.
    public var buttons: UInt32 = 0
    public init() {}
}

public struct ControlState {
    public var roll = 0.0, pitch = 0.0, speedDelta = 0.0
    public var fireLaser = false
}

public final class InputController {
    static let deadzone = 0.14
    public var invertPitchStick = false
    public private(set) var connectedName = ""
    var prevConnected = false
    var prevButtons: UInt32 = 0
    var last = PadState()

    public init() {}

    func applyDeadzone(_ v: Double) -> Double {
        if abs(v) < InputController.deadzone { return 0 }
        let sign = v > 0 ? 1.0 : -1.0
        return sign * pow((abs(v) - InputController.deadzone) / (1 - InputController.deadzone), 1.35)
    }

    /// Takes a new controller reading; returns a hot-plug message and the newly pressed buttons.
    public func poll(_ raw: PadState) -> (String?, [Int]) {
        connectedName = raw.connected ? raw.name : ""
        var msg: String?
        if raw.connected && !prevConnected { msg = "CONTROLLER READY: \(connectedName.uppercased())" }
        else if !raw.connected && prevConnected { msg = "CONTROLLER DISCONNECTED" }
        var pressed: [Int] = []
        if raw.connected {
            let newly = raw.buttons & ~prevButtons
            for b in 0 ..< 16 where newly & (1 << UInt32(b)) != 0 { pressed.append(b) }
        }
        prevConnected = raw.connected
        prevButtons = raw.buttons
        last = raw
        return (msg, pressed)
    }

    public func flightControls(_ held: Set<Key>) -> ControlState {
        var st = ControlState()
        if held.contains(.comma) || held.contains(.left) { st.roll -= 1 }
        if held.contains(.period) || held.contains(.right) { st.roll += 1 }
        if held.contains(.s) || held.contains(.up) { st.pitch -= 1 }
        if held.contains(.x) || held.contains(.down) { st.pitch += 1 }
        if held.contains(.space) { st.speedDelta += 1 }
        if held.contains(.slash) { st.speedDelta -= 1 }
        if held.contains(.a) { st.fireLaser = true }

        if prevConnected {
            let lx = applyDeadzone(last.lx), ly = applyDeadzone(last.ly)
            let pitchIn = invertPitchStick ? -ly : ly
            if abs(lx) > abs(st.roll) { st.roll = lx }
            if abs(pitchIn) > abs(st.pitch) { st.pitch = pitchIn }
            let rx = applyDeadzone(last.rx)
            if abs(rx) > 0.2 { st.speedDelta = rx }
            if last.r2 > 0.35 { st.fireLaser = true }
            if last.l2 > 0.35 { st.speedDelta = -last.l2 }
            let b = last.buttons
            if b & (1 << 0) != 0 { st.fireLaser = true }
            if b & (1 << 9) != 0 { st.speedDelta = -1 }
            if b & (1 << 10) != 0 { st.speedDelta = 1 }
        }
        st.roll = min(max(st.roll, -1), 1)
        st.pitch = min(max(st.pitch, -1), 1)
        st.speedDelta = min(max(st.speedDelta, -1), 1)
        return st
    }

    public func chartCursorDelta(_ held: Set<Key>) -> (Double, Double) {
        var dx = 0.0, dy = 0.0
        if held.contains(.left) || held.contains(.comma) { dx -= 1 }
        if held.contains(.right) || held.contains(.period) { dx += 1 }
        if held.contains(.up) || held.contains(.s) { dy -= 1 }
        if held.contains(.down) || held.contains(.x) { dy += 1 }
        if prevConnected {
            let lx = applyDeadzone(last.lx), ly = applyDeadzone(last.ly)
            if abs(lx) > abs(dx) { dx = lx }
            if abs(ly) > abs(dy) { dy = ly }
            let rx = applyDeadzone(last.rx), ry = applyDeadzone(last.ry)
            if abs(rx) > abs(dx) { dx = rx }
            if abs(ry) > abs(dy) { dy = ry }
            let b = last.buttons
            if b & (1 << 11) != 0 { dy = -1 }
            if b & (1 << 12) != 0 { dy = 1 }
            if b & (1 << 13) != 0 { dx = -1 }
            if b & (1 << 14) != 0 { dx = 1 }
        }
        return (dx, dy)
    }
}
