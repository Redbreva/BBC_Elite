import AppKit
import BBCController
import EliteCore
import QuartzCore

/// Mac key events to the game's keys. Letters and punctuation follow the keyboard layout
/// (as egui's logical keys did); the rest go by key code.
enum KeyMap {
    static let codes: [UInt16: Key] = [
        122: .f1, 120: .f2, 99: .f3, 118: .f4, 96: .f5, 97: .f6, 98: .f7, 100: .f8, 101: .f9, 109: .f10, 103: .f11, 111: .f12,
        123: .left, 124: .right, 125: .down, 126: .up,
        36: .enter, 76: .enter, 49: .space, 53: .escape, 48: .tab, 51: .backspace,
        29: .num0, 18: .num1, 19: .num2, 20: .num3, 21: .num4, 23: .num5, 22: .num6, 26: .num7, 28: .num8, 25: .num9,
        82: .num0, 83: .num1, 84: .num2, 85: .num3, 86: .num4, 87: .num5, 88: .num6, 89: .num7, 91: .num8, 92: .num9,
    ]

    static func key(_ e: NSEvent) -> Key? {
        if let k = codes[e.keyCode] { return k }
        guard let ch = e.characters(byApplyingModifiers: [])?.lowercased().first else { return nil }
        switch ch {
        case ",": return .comma
        case ".": return .period
        case "/": return .slash
        case "`": return .backtick
        default:
            if ch.isASCII, ch.isLetter { return Key(rawValue: String(ch)) }
            return nil
        }
    }
}

/// The game view: draws the frame and queues keys and the mouse for the next frame.
final class GameView: NSView {
    weak var app: AppDelegate?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let app, let ctx = NSGraphicsContext.current?.cgContext else { return }
        Frame.draw(app.game, in: ctx, size: bounds.size)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited],
                                       owner: self, userInfo: nil))
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        app?.keyDown(event)
    }

    override func keyUp(with event: NSEvent) { app?.keyUp(event) }

    private func point(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }
    override func mouseMoved(with event: NSEvent) { app?.mouseMoved(point(event)) }
    override func mouseDragged(with event: NSEvent) { app?.mouseMoved(point(event)) }
    override func mouseExited(with event: NSEvent) { app?.mouseMoved(nil) }
    override func mouseDown(with event: NSEvent) { app?.mouseDown(point(event)) }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow!
    var view: GameView!
    let game: EliteGame
    let audio = Audio()
    let pad = Gamepad()
    private lazy var controllerSession = BBCControllerSession(
        monitor: pad.controllerMonitor,
        allowedModes: [.keys, .joystick],
        defaultsKey: "elite.controlMode"
    )
    private var lastPadConnected = false
    private var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var textQueue: [String] = []
    private var keyQueue: [(Key, Bool)] = []
    private var clicks: [Int] = []

    override init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        game = EliteGame(savesDir: support.appendingPathComponent("Elite/saves"))
        super.init()
        game.onSound = { [weak self] in self?.audio.play($0) }
        game.onRumble = { [weak self] lo, hi, ms in self?.pad.rumble(low: lo, high: hi, ms: ms) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        let size = NSSize(width: 1024, height: 992 + FunctionKeyStrip.height)
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Elite"
        window.collectionBehavior = [.fullScreenPrimary]
        window.contentMinSize = NSSize(width: 512, height: 528)
        window.backgroundColor = .black
        window.colorSpace = .sRGB
        window.delegate = self
        window.acceptsMouseMovedEvents = true
        window.center()

        view = GameView(frame: NSRect(origin: .zero, size: size))
        view.app = self
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)

        let link = view.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidResignActive(_ notification: Notification) { game.heldKeys.removeAll() }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Elite", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Elite", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Elite", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let gameItem = NSMenuItem()
        main.addItem(gameItem)
        let gameMenu = NSMenu(title: "Game")
        gameMenu.addItem(withTitle: "Pause / Resume", action: #selector(menuPause), keyEquivalent: "p")
        gameMenu.addItem(withTitle: "Show Saved Commanders in Finder", action: #selector(menuSaves), keyEquivalent: "")
        gameItem.submenu = gameMenu

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "BBC / Hi-Res Display (F12)", action: #selector(menuDisplay), keyEquivalent: "")
        viewMenu.addItem(withTitle: "Next Phosphor Colour", action: #selector(menuPhosphor), keyEquivalent: "")
        viewMenu.addItem(withTitle: "Authentic 15 fps / Smooth 60 fps", action: #selector(menuTiming), keyEquivalent: "")
        viewMenu.addItem(withTitle: "Function-Key Strip On / Off (`)", action: #selector(menuStrip), keyEquivalent: "")
        let fs = viewMenu.addItem(withTitle: "Toggle Full Screen", action: #selector(menuFullScreen), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        viewItem.submenu = viewMenu
        NSApp.mainMenu = main
    }

    @objc func menuPause() {
        controllerSession.clearPauseBanner()
        game.setPaused(!game.paused)
    }
    @objc func menuDisplay() { keyQueue.append((.f12, false)) }
    @objc func menuStrip() { keyQueue.append((.backtick, false)) }
    @objc func menuPhosphor() {
        let modes = ["CLASSIC", "GREEN", "AMBER"]
        let r = game.renderer
        r.phosphorMode = modes[((modes.firstIndex(of: r.phosphorMode) ?? -1) + 1) % modes.count]
        game.showMessage("PHOSPHOR: " + r.phosphorMode)
    }
    @objc func menuTiming() {
        game.authenticBBCFps.toggle()
        game.showMessage(game.authenticBBCFps ? "BBC 2MHz TIMING (15 FPS)" : "MODERN TIMING (60 FPS)")
    }
    @objc func menuSaves() { NSWorkspace.shared.activateFileViewerSelecting([game.savesDir]) }
    @objc func menuFullScreen() { window.toggleFullScreen(nil) }

    // MARK: Keys and mouse

    func keyDown(_ e: NSEvent) {
        if let t = e.characters, !t.isEmpty, e.modifierFlags.intersection([.control, .option]).isEmpty {
            textQueue.append(t)
        }
        guard let k = KeyMap.key(e) else { return }
        game.heldKeys.insert(k)
        if !e.isARepeat { keyQueue.append((k, e.modifierFlags.contains(.shift))) }
    }

    func keyUp(_ e: NSEvent) {
        if let k = KeyMap.key(e) { game.heldKeys.remove(k) }
    }

    private func logical(_ p: CGPoint) -> (Double, Double) {
        let l = Frame.layout(view.bounds.size, showStrip: game.showKeyStrip)
        return ((p.x - l.ox) / l.scale, (p.y - l.oy) / l.scale)
    }

    func mouseMoved(_ p: CGPoint?) {
        var hover: Int?
        if let p, game.showKeyStrip {
            let (lx, ly) = logical(p)
            hover = FunctionKeyStrip.button(atX: lx, y: ly)
        }
        if hover != game.hoverStripButton {
            game.hoverStripButton = hover
            (hover != nil ? NSCursor.pointingHand : NSCursor.arrow).set()
        }
    }

    func mouseDown(_ p: CGPoint) {
        guard game.showKeyStrip else { return }
        let (lx, ly) = logical(p)
        if let i = FunctionKeyStrip.button(atX: lx, y: ly) { clicks.append(i) }
    }

    // MARK: Frame loop

    @objc func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let period = 1.0 / (game.authenticBBCFps ? 15.0 : 60.0)
        if lastFrame != 0 && now - lastFrame < period * 0.9 { return }
        let dt = lastFrame == 0 ? 1.0 / 60 : min(now - lastFrame, 0.08)
        lastFrame = now
        frame(dt)
        view.needsDisplay = true
    }

    /// One frame, in the Rust version's order: controller, typed text, keys, the key strip,
    /// then the simulation. Drawing follows in the view.
    func frame(_ dt: Double) {
        pad.controllerMonitor.refreshController()
        let hasPad = pad.hasController
        // The first connection picks the controller; after a drop-out the session goes back to it itself
        if hasPad && !lastPadConnected && !controllerSession.preferredJoystick {
            controllerSession.selectMode(.joystick)
        }
        let prevLow = controllerSession.showLowBatteryBanner
        let tick = controllerSession.tick(dt: dt, isPlaying: game.inFlight && !game.paused, isPaused: game.paused,
                                          allowBatteryPopup: !game.paused)
        if tick.shouldAutoPause {
            game.setPaused(true, message: "CONTROLLER LOST - PRESS SPACE")
            audio.play("beep")
        } else if tick.didReconnect {
            if game.paused { game.pauseMessage = "CONTROLLER BACK - PRESS SPACE" } else { game.showMessage("CONTROLLER RECONNECTED", 3.0) }
            audio.play("beep")
        } else if !prevLow && controllerSession.showLowBatteryBanner {
            game.showMessage("CONTROLLER BATTERY LOW (\(controllerSession.lowBatteryToastPercent)%)", 4.5)
        }
        lastPadConnected = hasPad

        let (msg, buttons) = game.input.poll(pad.read())
        if let msg {
            game.showMessage(msg, 3.0)
            audio.play("beep")
        }
        for b in buttons { game.handleJoyButton(b) }
        for t in textQueue { game.typeText(t) }
        textQueue.removeAll()
        let keys = keyQueue
        keyQueue.removeAll()
        for (k, shift) in keys { game.handleKey(k, shift: shift) }
        for i in clicks { game.triggerFunctionKey(i) }
        clicks.removeAll()
        if !game.paused { controllerSession.clearPauseBanner() }
        game.update(dt: dt)
    }
}

// MARK: - Entry

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--trace"), i + 1 < args.count {
    let dir = URL(fileURLWithPath: args[i + 1])
    try? Trace.run(savesDir: dir.appendingPathComponent("saves")).write(to: dir.appendingPathComponent("trace_swift.txt"), atomically: true, encoding: .utf8)
    try? Trace.galaxyDump().write(to: dir.appendingPathComponent("galaxy_swift.txt"), atomically: true, encoding: .utf8)
    exit(0)
}
if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
    IconRenderer.write(to: args[i + 1])
    exit(0)
}
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    Snapshot.run(outputDirectory: args[i + 1])
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
