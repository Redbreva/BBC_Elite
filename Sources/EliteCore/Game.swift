// The game loop and screens: title, flight, trading, charts, saves, missions and the
// Experiment Lab, as in the v1.0 Rust game.rs.

import Foundation

public final class EliteGame {
    public let savesDir: URL
    public var saveFiles: [String]
    public var showKeyStrip = true
    public var hoverStripButton: Int?

    public let renderer = Renderer()
    public let input = InputController()
    /// Sound effect requests ("beep", "explosion", ...).
    public var onSound: (String) -> Void = { _ in }
    /// Controller rumble requests: (low, high, milliseconds).
    public var onRumble: (Double, Double, Int) -> Void = { _, _, _ in }

    public var cmdr: Commander
    public var galaxy: [PlanetarySystem]
    public var docked = true
    public var bubble: SpaceBubble
    public var marketQuantities: [Int]

    public var screenMode = "TITLE"
    public var viewDir = ViewDir.front

    public var titleShipIdx = 0
    public var titleShipOrient = Orientation()
    public var titleShipZ = 420.0
    public var titleTimer = 0.0

    public var menuCursor = 0
    public var pendingLaserKey: String?
    public var chartCursorX: Double
    public var chartCursorY: Double
    public var chartSearchActive = false
    public var chartSearchText = ""
    public var saveStatusMsg = ""

    public var firingLaserFrames = 0
    public var laserCooldown = 0.0
    public var bannerMessage = ""
    public var bannerTimer = 0.0
    public var hyperspaceTimer = 0.0
    public var hyperspaceGalactic = false
    public var hyperspaceRings: [(Double, Double, Double)] = []

    public var missionTitle = ""
    public var missionLines: [String] = []
    public var missionShipCode: String?

    public var labShipIdx = 0
    public var labCursor = 0
    public var labOrient = Orientation()
    public var authenticBBCFps = false

    /// Paused in flight: the simulation stands still until Space, Return, or A / Menu on a controller.
    public private(set) var paused = false
    /// What the pause banner says.
    public var pauseMessage = EliteGame.pausedText
    public static let pausedText = "PAUSED - SPACE TO RESUME"

    /// In space, with the simulation running (the Ship Lab and mission pages already stop it).
    public var inFlight: Bool { !docked && !["TITLE", "LAB", "MISSION"].contains(screenMode) }

    /// Pauses (only in flight) or carries on.
    public func setPaused(_ on: Bool, message: String = EliteGame.pausedText) {
        if on && !inFlight { return }
        paused = on
        pauseMessage = message
        // The key that resumes must not also speed the ship up
        if !on { heldKeys.subtract([.space, .enter]) }
    }

    /// Keys held down this frame (flight controls and chart cursor).
    public var heldKeys = Set<Key>()
    let rng: Rng

    public init(savesDir: URL) {
        self.savesDir = savesDir
        saveFiles = ensureDefaultSaves(savesDir)
        cmdr = Commander()
        galaxy = buildGalaxy(cmdr.galaxyNum)
        let cs = galaxy[cmdr.currSystem]
        marketQuantities = generateMarket(cs, fluctuation: cmdr.marketFluct).quantities
        bubble = SpaceBubble(cmdr: cmdr, system: cs, witchspace: false)
        chartCursorX = Double(cs.x)
        chartCursorY = Double(cs.y)
        rng = Rng.make()
    }

    public var currentSystem: PlanetarySystem { galaxy[cmdr.currSystem] }
    public var targetSystem: PlanetarySystem { galaxy[cmdr.targetSystem] }

    func sound(_ name: String) { onSound(name) }

    public func showMessage(_ text: String, _ duration: Double = 2.6) {
        bannerMessage = text
        bannerTimer = duration
    }

    func toggleGraphics() {
        renderer.hiresMode.toggle()
        showMessage("GRAPHICS: " + (renderer.hiresMode ? "HI-RES VECTOR" : "BBC 1984 (256x248)"))
        sound("beep")
    }

    func openSaveLoad(clearStatus: Bool) {
        saveFiles = ensureDefaultSaves(savesDir)
        menuCursor = 0
        if clearStatus { saveStatusMsg = "" }
        screenMode = "SAVE_LOAD"
    }

    public func triggerFunctionKey(_ index: Int) {
        if paused && index != 11 { return }   // only BBC / Hi-Res works while paused
        if screenMode == "TITLE" {
            switch index {
            case 0: launchFromStation(); return
            case 9: sound("beep"); openSaveLoad(clearStatus: false); return
            case 10: sound("beep"); screenMode = "LAB"; return
            case 11: toggleGraphics(); return
            default: break
            }
        }
        if screenMode == "MISSION" {
            sound("beep")
            screenMode = "STATUS"
            return
        }
        switch index {
        case 0:
            if docked { launchFromStation() } else { screenMode = "FLIGHT"; viewDir = .front; sound("beep") }
        case 1, 2, 3:
            if docked {
                screenMode = ["BUY", "SELL", "EQUIP"][index - 1]
                menuCursor = 0
                if index == 3 { pendingLaserKey = nil }
            } else {
                screenMode = "FLIGHT"
                viewDir = [ViewDir.rear, .left, .right][index - 1]
            }
            sound("beep")
        case 4, 5:
            let ts = targetSystem
            screenMode = index == 4 ? "LONG_CHART" : "SHORT_CHART"
            chartCursorX = Double(ts.x)
            chartCursorY = Double(ts.y)
            sound("beep")
        case 6: screenMode = "SYSTEM_DATA"; sound("beep")
        case 7: screenMode = "MARKET_PRICES"; sound("beep")
        case 8: screenMode = "STATUS"; sound("beep")
        case 9: screenMode = "INVENTORY"; sound("beep")
        case 10:
            sound("beep")
            screenMode = screenMode == "LAB" ? (docked ? "STATUS" : "FLIGHT") : "LAB"
        case 11: toggleGraphics()
        default: break
        }
    }

    public func handleKey(_ key: Key, shift: Bool = false) {
        if key == .backtick {
            showKeyStrip.toggle()
            showMessage("FUNCTION STRIP: " + (showKeyStrip ? "ON" : "OFF"))
            sound("beep")
            return
        }
        if paused {
            if key == .f12 { triggerFunctionKey(11) }
            if key == .space || key == .enter { setPaused(false) }
            return
        }
        if screenMode == "LONG_CHART" && chartSearchActive {
            switch key {
            case .enter: executePlanetSearch(); chartSearchActive = false
            case .escape: chartSearchActive = false; chartSearchText = ""
            case .backspace: if !chartSearchText.isEmpty { chartSearchText.removeLast() }
            default: break
            }
            return
        }
        if key == .tab { triggerFunctionKey(10); return }
        if key == .f12 { triggerFunctionKey(11); return }

        if screenMode == "TITLE" {
            if [.y, .f10, .num0].contains(key) {
                sound("beep")
                openSaveLoad(clearStatus: false)
            } else if [.space, .enter, .a, .num1, .f1].contains(key) {
                launchFromStation()
            }
            return
        }
        if screenMode == "MISSION" {
            if key == .space || key == .enter {
                sound("beep")
                screenMode = "STATUS"
            }
            return
        }

        let fkeys: [(Key, Key, Int, Bool)] = [
            (.f1, .num1, 0, true), (.f2, .num2, 1, true), (.f3, .num3, 2, true), (.f4, .num4, 3, true),
            (.f5, .num5, 4, false), (.f6, .num6, 5, false), (.f7, .num7, 6, false), (.f8, .num8, 7, false),
            (.f9, .num9, 8, false),
        ]
        for (fk, nk, idx, blockedByLaser) in fkeys where key == fk || key == nk {
            if blockedByLaser && pendingLaserKey != nil { break }
            triggerFunctionKey(idx)
            return
        }
        if key == .f10 || key == .num0 {
            if shift {
                openSaveLoad(clearStatus: true)
                sound("beep")
            } else {
                triggerFunctionKey(9)
            }
            return
        }
        if key == .f11 {
            openSaveLoad(clearStatus: true)
            sound("beep")
            return
        }

        if screenMode == "BUY" || screenMode == "SELL" {
            let n = commodities.count
            switch key {
            case .up: menuCursor = (menuCursor + n - 1) % n; sound("beep")
            case .down: menuCursor = (menuCursor + 1) % n; sound("beep")
            case .enter, .right, .space:
                if screenMode == "BUY" { buyCommodity(menuCursor) } else { sellCommodity(menuCursor, all: true) }
            case .left: sellCommodity(menuCursor, all: false)
            default: break
            }
            return
        }
        if screenMode == "EQUIP" { handleEquipKey(key); return }
        if screenMode == "SAVE_LOAD" { handleSaveLoadKey(key); return }
        if screenMode == "LAB" { handleLabKey(key); return }
        if screenMode == "LONG_CHART" && key == .o {
            chartSearchActive = true
            chartSearchText = ""
            sound("beep")
            return
        }
        if docked { return }

        switch key {
        case .t:
            if cmdr.missiles > 0 {
                bubble.missileState = .seeking
                showMessage("MISSILE ARMED - SEEKING TARGET")
                sound("beep")
            } else {
                sound("boop")
            }
        case .u:
            bubble.missileState = .none
            bubble.missileTargetUid = nil
            showMessage("MISSILE UNARMED")
            sound("boop")
        case .m:
            if let target = bubble.launchPlayerMissile(cmdr: &cmdr) {
                sound("missile")
                onRumble(0.5, 0.7, 160)
                showMessage("MISSILE LAUNCHED AT \(target.blueprint.name.uppercased())")
            } else {
                sound("boop")
            }
        case .e:
            if cmdr.ecmSystem && bubble.energy > 25 {
                bubble.ecmTimer = 2.2
                sound("ecm")
                showMessage("E.C.M. SYSTEM ACTIVE")
            } else {
                sound("boop")
            }
        case .b:
            if cmdr.energyBomb {
                cmdr.energyBomb = false
                let destroyed = bubble.triggerEnergyBomb()
                sound("explosion")
                onRumble(0.9, 1.0, 350)
                for (_, bounty) in destroyed {
                    cmdr.creditsTenths += bounty
                    cmdr.scoreKills += 1
                }
                showMessage("ENERGY BOMB DETONATED!")
            } else {
                sound("boop")
            }
        case .c:
            if cmdr.dockingComputer {
                if bubble.inSafeZone {
                    if bubble.dockingComputerOn {
                        completeDocking()
                    } else {
                        bubble.dockingComputerOn = true
                        sound("dock")
                        showMessage("DOCKING COMPUTER ENGAGED (PRESS C FOR INSTANT)")
                    }
                } else {
                    sound("boop")
                    showMessage("MUST BE IN STATION SAFE ZONE (S)")
                }
            } else {
                sound("boop")
                showMessage("NO DOCKING COMPUTER FITTED")
            }
        case .p:
            bubble.dockingComputerOn = false
            sound("boop")
            showMessage("DOCKING COMPUTER OFF")
        case .j:
            screenMode = "FLIGHT"
            if let msg = bubble.performTorusJump(cmdr: cmdr) {
                showMessage(msg, 1.5)
                sound("boop")
            } else {
                sound("beep")
            }
        case .h: startHyperspace(galactic: false)
        case .g: startHyperspace(galactic: true)
        case .escape:
            if cmdr.escapeCapsule {
                cmdr.escapeCapsule = false
                cmdr.cargo = [Int](repeating: 0, count: 17)
                sound("hyperspace")
                completeDocking()
                showMessage("ESCAPE CAPSULE DEPLOYED")
            }
        default: break
        }
    }

    /// Typed characters (only used by the galactic chart's planet search).
    public func typeText(_ text: String) {
        guard !paused && screenMode == "LONG_CHART" && chartSearchActive else { return }
        for ch in text where ch.isASCII && ch.isLetter && chartSearchText.count < 12 {
            chartSearchText.append(Character(ch.uppercased()))
        }
    }

    public func handleJoyButton(_ button: Int) {
        if paused {
            if button == 0 || button == 6 { setPaused(false) }
            return
        }
        if screenMode == "TITLE" {
            if [0, 6, 15].contains(button) { launchFromStation() }
            else if [2, 3].contains(button) { screenMode = "SAVE_LOAD" }
            return
        }
        if screenMode == "MISSION" {
            if [0, 1, 6].contains(button) { screenMode = "STATUS" }
            return
        }
        if button == 6 { handleKey(.tab); return }
        if button == 4 || button == 15 {
            let seq = docked
                ? ["STATUS", "BUY", "SELL", "EQUIP", "SHORT_CHART", "LONG_CHART", "SYSTEM_DATA", "MARKET_PRICES", "INVENTORY", "SAVE_LOAD"]
                : ["FLIGHT", "SHORT_CHART", "LONG_CHART", "SYSTEM_DATA", "MARKET_PRICES", "STATUS", "INVENTORY"]
            let idx = seq.firstIndex(of: screenMode).map { ($0 + 1) % seq.count } ?? 0
            screenMode = seq[idx]
            menuCursor = 0
            sound("beep")
            return
        }
        if (11 ... 14).contains(button) {
            handleDpad(dx: button == 13 ? -1 : button == 14 ? 1 : 0, dy: button == 11 ? -1 : button == 12 ? 1 : 0)
            return
        }
        if ["BUY", "SELL", "EQUIP", "SAVE_LOAD", "LAB"].contains(screenMode) {
            switch button {
            case 0: handleKey(.enter)
            case 1:
                if screenMode == "BUY" || screenMode == "SELL" {
                    sellCommodity(menuCursor, all: false)
                } else {
                    screenMode = docked ? "STATUS" : "FLIGHT"
                    sound("beep")
                }
            case 2 where screenMode == "SAVE_LOAD": handleKey(.s)
            case 3 where docked: launchFromStation()
            default: break
            }
            return
        }
        if !docked {
            switch button {
            case 2: handleKey(.t)
            case 3:
                if bubble.missileState == .locked { handleKey(.m) } else { startHyperspace(galactic: false) }
            case 1:
                if bubble.ships.contains(where: { $0.role == "missile" && $0.hostile }) && cmdr.ecmSystem {
                    handleKey(.e)
                } else {
                    handleKey(.u)
                }
            case 7: handleKey(.c)
            case 8: handleKey(.j)
            default: break
            }
        }
    }

    func handleDpad(dx: Int, dy: Int) {
        if screenMode == "EQUIP" && pendingLaserKey != nil {
            if dy < 0 { mountPendingLaser(.front) }
            else if dy > 0 { mountPendingLaser(.rear) }
            else if dx < 0 { mountPendingLaser(.left) }
            else if dx > 0 { mountPendingLaser(.right) }
            return
        }
        if ["BUY", "SELL", "EQUIP", "SAVE_LOAD", "LAB"].contains(screenMode) {
            if dy < 0 { handleKey(.up) }
            else if dy > 0 { handleKey(.down) }
            else if dx < 0 { handleKey(.left) }
            else if dx > 0 { handleKey(.right) }
            return
        }
        if !docked && screenMode == "FLIGHT" {
            if dy < 0 { viewDir = .front }
            else if dy > 0 { viewDir = .rear }
            else if dx < 0 { viewDir = .left }
            else if dx > 0 { viewDir = .right }
            sound("beep")
        }
    }

    public func buyCommodity(_ idx: Int) {
        let prices = generateMarket(currentSystem, fluctuation: cmdr.marketFluct).prices
        let good = commodities[idx]
        if marketQuantities[idx] <= 0 || cmdr.creditsTenths < prices[idx] { sound("boop"); return }
        let grams = good.units == 0 ? 1_000_000 : good.units == 1 ? 1_000 : 1
        if cmdr.cargoGramsFree < grams { sound("boop"); return }
        cmdr.creditsTenths -= prices[idx]
        cmdr.cargo[idx] += 1
        marketQuantities[idx] -= 1
        sound("beep")
    }

    public func sellCommodity(_ idx: Int, all: Bool) {
        if cmdr.cargo[idx] <= 0 { sound("boop"); return }
        let prices = generateMarket(currentSystem, fluctuation: cmdr.marketFluct).prices
        let qty = all ? cmdr.cargo[idx] : 1
        cmdr.cargo[idx] -= qty
        marketQuantities[idx] = min(marketQuantities[idx] + qty, 63)
        cmdr.creditsTenths += prices[idx] * qty
        sound("beep")
    }

    func handleEquipKey(_ key: Key) {
        let items = Renderer.availableEquipment(techLevel: currentSystem.displayTechLevel)
        if items.isEmpty { return }
        if pendingLaserKey != nil {
            switch key {
            case .num1, .up: mountPendingLaser(.front)
            case .num2, .down: mountPendingLaser(.rear)
            case .num3, .left: mountPendingLaser(.left)
            case .num4, .right: mountPendingLaser(.right)
            case .escape: pendingLaserKey = nil
            default: break
            }
            return
        }
        switch key {
        case .up: menuCursor = (menuCursor + items.count - 1) % items.count; sound("beep")
        case .down: menuCursor = (menuCursor + 1) % items.count; sound("beep")
        case .enter, .space, .right:
            let item = items[menuCursor]
            purchaseEquipment(item.key, item.price)
        default: break
        }
    }

    func purchaseEquipment(_ key: String, _ price: Int) {
        if key == "FUEL" {
            let needed = max(cmdr.maxFuelTenths - cmdr.fuelTenths, 0)
            let cost = needed * price
            if needed <= 0 || cmdr.creditsTenths < cost { sound("boop"); return }
            cmdr.creditsTenths -= cost
            cmdr.fuelTenths = cmdr.maxFuelTenths
            bubble.frontShield = 255; bubble.aftShield = 255; bubble.energy = 255
            sound("beep")
            return
        }
        if cmdr.creditsTenths < price { sound("boop"); return }
        func buy(_ have: Bool, _ fit: () -> Void) {
            if have { sound("boop"); return }
            cmdr.creditsTenths -= price
            fit()
            sound("beep")
        }
        switch key {
        case "MISSILE": buy(cmdr.missiles >= 4) { cmdr.missiles += 1 }
        case "LARGE_CARGO": buy(cmdr.largeCargoBay) { cmdr.largeCargoBay = true; cmdr.cargoCapacity = 35 }
        case "ECM": buy(cmdr.ecmSystem) { cmdr.ecmSystem = true }
        case "FUEL_SCOOPS": buy(cmdr.fuelScoops) { cmdr.fuelScoops = true }
        case "ESCAPE_CAPSULE": buy(cmdr.escapeCapsule) { cmdr.escapeCapsule = true }
        case "ENERGY_BOMB": buy(cmdr.energyBomb) { cmdr.energyBomb = true }
        case "ENERGY_UNIT": buy(cmdr.extraEnergyUnit) { cmdr.extraEnergyUnit = true }
        case "DOCKING_COMP": buy(cmdr.dockingComputer) { cmdr.dockingComputer = true }
        case "GAL_HYPERDRIVE": buy(cmdr.galacticHyperdrive) { cmdr.galacticHyperdrive = true }
        case "PULSE_LASER", "BEAM_LASER", "MINING_LASER", "MILITARY_LASER":
            pendingLaserKey = key
            sound("beep")
        default: sound("boop")
        }
    }

    func mountPendingLaser(_ mount: ViewDir) {
        guard let pending = pendingLaserKey else { return }
        guard let item = equipmentCatalog.first(where: { $0.key == pending }) else { pendingLaserKey = nil; return }
        let old = cmdr.laser(mount)
        let refund = equipmentCatalog.first(where: { $0.key == old })?.price ?? 0
        let net = item.price - refund
        if cmdr.creditsTenths < net {
            sound("boop")
            pendingLaserKey = nil
            return
        }
        cmdr.creditsTenths -= net
        cmdr.lasers[mount.rawValue] = pending
        pendingLaserKey = nil
        sound("beep")
    }

    func resetToNewCommander() {
        cmdr = Commander()
        galaxy = buildGalaxy(1)
        docked = true
        let cs = currentSystem
        marketQuantities = generateMarket(cs, fluctuation: cmdr.marketFluct).quantities
        bubble = SpaceBubble(cmdr: cmdr, system: cs, witchspace: false)
    }

    func handleSaveLoadKey(_ key: Key) {
        switch key {
        case .up where !saveFiles.isEmpty:
            menuCursor = (menuCursor + saveFiles.count - 1) % saveFiles.count; sound("beep")
        case .down where !saveFiles.isEmpty:
            menuCursor = (menuCursor + 1) % saveFiles.count; sound("beep")
        case .enter where !saveFiles.isEmpty, .space where !saveFiles.isEmpty:
            let fname = saveFiles[menuCursor]
            if let loaded = Commander.load(savesDir.appendingPathComponent(fname)) {
                cmdr = loaded
                galaxy = buildGalaxy(cmdr.galaxyNum)
                docked = true
                let cs = currentSystem
                marketQuantities = generateMarket(cs, fluctuation: cmdr.marketFluct).quantities
                bubble = SpaceBubble(cmdr: cmdr, system: cs, witchspace: false)
                saveStatusMsg = "LOADED \(fname)"
                sound("dock")
                screenMode = "STATUS"
                return
            }
            saveStatusMsg = "ERROR LOADING FILE"
            sound("boop")
        case .s:
            let fname = "\(cmdr.name.uppercased()).cmdr"
            try? cmdr.jsonText().write(to: savesDir.appendingPathComponent(fname), atomically: true, encoding: .utf8)
            saveFiles = ensureDefaultSaves(savesDir)
            saveStatusMsg = "SAVED TO \(fname)"
            sound("dock")
        case .n:
            resetToNewCommander()
            saveStatusMsg = "NEW COMMANDER JAMESON READY"
            sound("beep")
        default: break
        }
    }

    func handleLabKey(_ key: Key) {
        let n = allShipKeys.count
        switch key {
        case .up: labCursor = (labCursor + 9) % 10; sound("beep")
        case .down: labCursor = (labCursor + 1) % 10; sound("beep")
        case .left: labShipIdx = (labShipIdx + n - 1) % n; sound("beep")
        case .right: labShipIdx = (labShipIdx + 1) % n; sound("beep")
        case .enter, .space:
            let code = allShipKeys[labShipIdx]
            switch labCursor {
            case 0: labShipIdx = (labShipIdx + 1) % n
            case 1:
                if docked { launchFromStation() }
                bubble.spawnShip(code, pos: V3(0, 0, 520), cmdr: cmdr)
                screenMode = "FLIGHT"
                showMessage("SPAWNED \(ShipBlueprint.named(code).name.uppercased())")
            case 2:
                cmdr.creditsTenths += 50000
                cmdr.largeCargoBay = true; cmdr.cargoCapacity = 35
                cmdr.ecmSystem = true; cmdr.fuelScoops = true; cmdr.escapeCapsule = true; cmdr.energyBomb = true
                cmdr.extraEnergyUnit = true; cmdr.dockingComputer = true; cmdr.galacticHyperdrive = true
                cmdr.missiles = 4
                cmdr.lasers["FRONT"] = "MILITARY_LASER"
                cmdr.lasers["REAR"] = "MILITARY_LASER"
            case 3:
                cmdr.fuelTenths = cmdr.maxFuelTenths
                bubble.frontShield = 255; bubble.aftShield = 255; bubble.energy = 255; bubble.laserTemp = 0
            case 4: renderer.backfaceCulling.toggle()
            case 5: authenticBBCFps.toggle()
            case 6:
                let modes = ["CLASSIC", "GREEN", "AMBER"]
                renderer.phosphorMode = modes[((modes.firstIndex(of: renderer.phosphorMode) ?? -1) + 1) % modes.count]
            case 7: renderer.hiresMode.toggle()
            case 8:
                docked = false
                bubble = SpaceBubble(cmdr: cmdr, system: currentSystem, witchspace: true)
                screenMode = "FLIGHT"
                showMessage("WITCHSPACE DRIVE MALFUNCTION!")
            case 9: completeDocking()
            default: break
            }
            sound("beep")
        default: break
        }
    }

    public func launchFromStation() {
        docked = false
        screenMode = "FLIGHT"
        viewDir = .front
        let cs = currentSystem
        bubble = SpaceBubble(cmdr: cmdr, system: cs, witchspace: false)
        sound("hyperspace")
        onRumble(0.3, 0.5, 180)
        showMessage("LAUNCHED FROM \(cs.name.uppercased()) STATION")
    }

    func completeDocking() {
        docked = true
        bubble.dockingComputerOn = false
        bubble.frontShield = 255; bubble.aftShield = 255; bubble.energy = 255
        bubble.laserTemp = 0; bubble.cabinTemp = 30
        bubble.missileState = .none
        cmdr.marketFluct = Int(rng.u8Full())
        if cmdr.legalStatus > 0 && cmdr.legalStatus < 50 { cmdr.legalStatus -= 1 }
        sound("dock")
        onRumble(0.25, 0.4, 150)
        screenMode = checkDiscMissions() ? "MISSION" : "STATUS"
    }

    func checkDiscMissions() -> Bool {
        if cmdr.mission1Stage == 0 && cmdr.scoreKills >= 128 && (cmdr.galaxyNum == 1 || cmdr.galaxyNum == 2) {
            cmdr.mission1Stage = 1
            missionTitle = "INCOMING NAVAL MESSAGE"
            missionShipCode = "CONSTRICTOR"
            missionLines = [
                "Greetings Commander! I am Captain Curruthers of Her Majesty's Space Navy.",
                "The prototype stealth ship CONSTRICTOR was stolen from our top secret yard.",
                "It was last tracked heading toward REESDICE. Destroy it with Military Lasers!",
            ]
            return true
        }
        if cmdr.mission1Stage == 3 {
            cmdr.mission1Stage = 4
            cmdr.creditsTenths += 50000
            cmdr.scoreKills += 256
            missionTitle = "CONSTRICTOR DESTROYED!"
            missionShipCode = "CONSTRICTOR"
            missionLines = [
                "Splendid work Commander! The Constrictor menace has been eliminated.",
                "Her Majesty's Space Navy has transferred 5000.0 Cr to your account.",
            ]
            return true
        }
        if cmdr.mission1Stage == 4 && cmdr.mission2Stage == 0 && cmdr.scoreKills >= 650 {
            cmdr.mission2Stage = 1
            missionTitle = "SECRET NAVAL BRIEFING"
            missionShipCode = "THARGOID"
            missionLines = [
                "Attention Commander: We have recovered Thargoid Battle Plans.",
                "Deliver them safely and you will be fitted with an experimental Naval Energy Unit!",
            ]
            return true
        }
        if cmdr.mission2Stage == 1 && cmdr.currSystem == 31 {
            cmdr.mission2Stage = 2
            cmdr.navalEnergyUnit = true
            missionTitle = "NAVAL ENERGY UNIT FITTED"
            missionShipCode = "VIPER"
            missionLines = [
                "The Thargoid plans have been decoded by Naval Intelligence.",
                "Your Cobra Mk III is now equipped with the Naval Energy Unit!",
            ]
            return true
        }
        return false
    }

    static func freshRings() -> [(Double, Double, Double)] {
        stride(from: 10, to: 95, by: 16).map { (128.0, 96.0, Double($0)) }
    }

    func startHyperspace(galactic: Bool) {
        if docked || hyperspaceTimer > 0 { return }
        if galactic {
            if !cmdr.galacticHyperdrive {
                sound("boop")
                showMessage("NO GALACTIC HYPERDRIVE FITTED")
                return
            }
            hyperspaceGalactic = true
            hyperspaceTimer = 2.8
            hyperspaceRings = EliteGame.freshRings()
            sound("hyperspace")
            onRumble(0.7, 0.9, 450)
            showMessage("GALACTIC HYPERDRIVE TO GALAXY \((cmdr.galaxyNum % 8) + 1)")
            return
        }
        let dist = distanceBetween(currentSystem, targetSystem)
        if dist == 0 && !bubble.witchspace {
            sound("boop")
            showMessage("SELECT A TARGET SYSTEM ON CHART")
            return
        }
        if dist > cmdr.fuelTenths {
            sound("boop")
            showMessage("INSUFFICIENT FUEL FOR JUMP")
            return
        }
        hyperspaceGalactic = false
        hyperspaceTimer = 2.5
        hyperspaceRings = EliteGame.freshRings()
        sound("hyperspace")
        onRumble(0.6, 0.8, 350)
        showMessage("HYPERSPACE TO \(targetSystem.name.uppercased())")
    }

    func completeHyperspace() {
        if hyperspaceGalactic {
            cmdr.galacticHyperdrive = false
            cmdr.galaxyNum = (cmdr.galaxyNum % 8) + 1
            galaxy = buildGalaxy(cmdr.galaxyNum)
            cmdr.currSystem = 0
            cmdr.targetSystem = 0
            let cs = currentSystem
            marketQuantities = generateMarket(cs, fluctuation: cmdr.marketFluct).quantities
            bubble = SpaceBubble(cmdr: cmdr, system: cs, witchspace: false)
            bubble.setupArrivalFromHyperspace(cmdr: cmdr)
            screenMode = "FLIGHT"
            viewDir = .front
            return
        }
        let dist = distanceBetween(currentSystem, targetSystem)
        cmdr.fuelTenths = max(cmdr.fuelTenths - dist, 0)
        cmdr.currSystem = cmdr.targetSystem
        cmdr.marketFluct = Int(rng.u8Full())
        let cs = currentSystem
        marketQuantities = generateMarket(cs, fluctuation: cmdr.marketFluct).quantities
        chartCursorX = Double(cs.x)
        chartCursorY = Double(cs.y)
        let witch = rng.f64() < 0.03
        bubble = SpaceBubble(cmdr: cmdr, system: cs, witchspace: witch)
        if !witch {
            bubble.setupArrivalFromHyperspace(cmdr: cmdr)
            showMessage("ARRIVED AT \(cs.name.uppercased())")
        } else {
            showMessage("DRIVE MALFUNCTION - WITCHSPACE!")
        }
        screenMode = "FLIGHT"
        viewDir = .front
    }

    func executePlanetSearch() {
        let q = chartSearchText.trimmingCharacters(in: .whitespaces).uppercased()
        if q.isEmpty { return }
        for sys in galaxy {
            let n = sys.name.uppercased()
            if n == q || n.hasPrefix(q) {
                cmdr.targetSystem = sys.index
                chartCursorX = Double(sys.x)
                chartCursorY = Double(sys.y)
                sound("beep")
                return
            }
        }
        sound("boop")
    }

    /// Advances the game by dt seconds (capped at 0.08 by the caller, as in the Rust version).
    public func update(dt: Double) {
        if paused { return }
        if bannerTimer > 0 {
            bannerTimer = max(bannerTimer - dt, 0)
            if bannerTimer == 0 { bannerMessage = "" }
        }
        if screenMode == "TITLE" {
            titleShipOrient.rotateLocal(pitch: 0.95 * dt, roll: 1.35 * dt, yaw: 0.35 * dt)
            titleTimer += dt
            if titleTimer < 2.2 {
                titleShipZ = max(420 - titleTimer * 110, 185)
            } else if titleTimer > 6.5 {
                titleTimer = 0
                titleShipIdx = (titleShipIdx + 1) % titleParadeShips.count
                titleShipZ = 420
            }
            return
        }
        if screenMode == "LAB" || screenMode == "MISSION" {
            labOrient.rotateLocal(pitch: 0.8 * dt, roll: 1.2 * dt, yaw: 0.25 * dt)
            return
        }
        if (screenMode == "SHORT_CHART" || screenMode == "LONG_CHART") && !chartSearchActive {
            let (dx, dy) = input.chartCursorDelta(heldKeys)
            if abs(dx) > 0.01 || abs(dy) > 0.01 {
                let speed = screenMode == "SHORT_CHART" ? 28.0 : 68.0
                chartCursorX = min(max(chartCursorX + dx * speed * dt, 0), 255)
                chartCursorY = min(max(chartCursorY + dy * speed * dt, 0), 255)
                var best = galaxy[0], bestD = Double.infinity
                for sys in galaxy {
                    let ex = Double(sys.x) - chartCursorX, ey = Double(sys.y) - chartCursorY
                    let d = ex * ex + ey * ey
                    if d < bestD { bestD = d; best = sys }
                }
                cmdr.targetSystem = best.index
            }
        }
        if docked { return }

        if hyperspaceTimer > 0 {
            hyperspaceTimer -= dt
            for i in hyperspaceRings.indices {
                var nr = hyperspaceRings[i].2 + 95 * dt
                if nr > 110 { nr -= 100 }
                hyperspaceRings[i] = (128 + sin(hyperspaceTimer * 6 + Double(i)) * 14,
                                      96 + cos(hyperspaceTimer * 5 + Double(i)) * 14, nr)
            }
            if hyperspaceTimer <= 0 {
                hyperspaceRings.removeAll()
                completeHyperspace()
            }
            return
        }

        let ctrl = input.flightControls(heldKeys)
        if laserCooldown > 0 { laserCooldown = max(laserCooldown - dt, 0) }
        if firingLaserFrames > 0 { firingLaserFrames -= 1 }

        if ctrl.fireLaser && laserCooldown <= 0 && screenMode == "FLIGHT" {
            let (fired, hit, destroyed) = bubble.firePlayerLaser(view: viewDir, cmdr: &cmdr)
            if fired {
                let ltype = cmdr.laser(viewDir)
                laserCooldown = ltype != "BEAM_LASER" ? 0.14 : 0.09
                firingLaserFrames = 3
                switch ltype {
                case "BEAM_LASER": sound("laser_beam")
                case "MILITARY_LASER": sound("laser_military")
                case "MINING_LASER": sound("laser_mining")
                default: sound("laser_pulse")
                }
                if destroyed {
                    if let ship = hit {
                        sound("explosion")
                        onRumble(0.7, 0.9, 240)
                        cmdr.scoreKills += 1
                        if ship.blueprint.bounty > 0 {
                            cmdr.creditsTenths += ship.blueprint.bounty
                            showMessage("\(ship.blueprint.name.uppercased()) DESTROYED (+\(f1(Double(ship.blueprint.bounty) / 10)) Cr)")
                        }
                        if cmdr.scoreKills % 256 == 0 { showMessage("RIGHT ON COMMANDER!") }
                    }
                } else if hit != nil {
                    sound("hit_enemy")
                    onRumble(0.2, 0.35, 65)
                }
            }
        }

        let ev = bubble.update(dt: dt, roll: ctrl.roll, pitch: ctrl.pitch, speedDelta: ctrl.speedDelta, cmdr: &cmdr)
        if ev.docked {
            completeDocking()
            return
        }
        if ev.playerDied {
            sound("explosion")
            onRumble(1.0, 1.0, 600)
            screenMode = "TITLE"
            resetToNewCommander()
            showMessage("GAME OVER - PRESS SPACE OR X")
            return
        }
        if ev.shieldHit {
            sound("shield_hit")
            onRumble(0.55, 0.75, 110)
        }
        if let sc = ev.scooped {
            sound("scoop")
            onRumble(0.25, 0.4, 90)
            showMessage(sc)
        }
        if ev.destroyedName != nil {
            sound("explosion")
            onRumble(0.65, 0.85, 220)
            if ev.bountyEarned > 0 { showMessage("BOUNTY: \(f1(Double(ev.bountyEarned) / 10)) Cr") }
        }
        if let msg = ev.message {
            sound("warning")
            showMessage(msg)
        }
    }

    /// Draws the game screen (1024x992 logical) into gameRect. In BBC mode the picture is in
    /// renderer.fb afterwards and the caller shows renderer.bbcImageRGBA().
    public func render(canvas: Canvas, gameRect: Rect) {
        renderer.begin(canvas: canvas, gameRect: gameRect)
        let cs = currentSystem, ts = targetSystem
        switch screenMode {
        case "TITLE":
            let bp = ShipBlueprint.named(titleParadeShips[titleShipIdx])
            renderer.renderTitle(bp, V3(0, 0, max(titleShipZ, bp.sizeRadius * 2.1)), titleShipOrient,
                                 controller: input.connectedName, banner: bannerMessage)
        case "FLIGHT":
            renderer.renderSpaceView(bubble, cmdr, viewDir, firingFrames: firingLaserFrames,
                                     rings: hyperspaceTimer > 0 ? hyperspaceRings : nil)
        case "STATUS":
            renderer.renderStatus(cmdr, cs, ts, condition: docked ? "DOCKED" : bubble.conditionStatus)
        case "BUY", "SELL":
            renderer.renderMarket(cs, cmdr, mode: screenMode, selected: menuCursor, quantities: marketQuantities)
        case "MARKET_PRICES":
            renderer.renderMarket(cs, cmdr, mode: "PRICES", selected: 0, quantities: marketQuantities)
        case "INVENTORY":
            renderer.renderInventory(cmdr)
        case "EQUIP":
            renderer.renderEquip(cs, cmdr, selected: menuCursor, laserPrompt: pendingLaserKey)
        case "SYSTEM_DATA":
            renderer.renderSystemData(ts)
        case "SHORT_CHART":
            renderer.renderShortChart(galaxy, cmdr, cursorX: chartCursorX, cursorY: chartCursorY)
        case "LONG_CHART":
            renderer.renderLongChart(galaxy, cmdr, cursorX: chartCursorX, cursorY: chartCursorY,
                                     search: chartSearchActive ? chartSearchText : "")
        case "SAVE_LOAD":
            renderer.renderSaveLoad(saveFiles, selected: menuCursor, status: saveStatusMsg)
        case "MISSION":
            renderer.renderMission(title: missionTitle, lines: missionLines,
                                   ship: missionShipCode.map { ShipBlueprint.named($0) }, orient: labOrient)
        case "LAB":
            renderer.renderLab(selected: labCursor, shipCode: allShipKeys[labShipIdx], orient: labOrient,
                               fpsMode: authenticBBCFps ? "BBC 2MHz (15 FPS)" : "Modern 60fps",
                               controller: input.connectedName)
        default: break
        }
        if paused {
            renderer.renderBanner(pauseMessage)
        } else if !bannerMessage.isEmpty && screenMode != "TITLE" {
            renderer.renderBanner(bannerMessage)
        }
        renderer.renderDashboard(bubble, cmdr)
    }
}
