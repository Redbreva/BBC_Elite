// 3D space flight, ship tactics (TACTICS), stardust (STARS), sun scooping, cargo scooping
// and docking, as in the v1.0 Rust flight.rs. Kept step for step the same so that a seeded
// run matches the Rust version exactly (see Trace.swift).

import Foundation

public struct ExplosionCloud {
    public var pos: V3
    public var particles: [(offset: V3, velocity: V3)]
    public var age: Double
    public var duration: Double
}

public struct ShipInstance {
    public var uid: Int
    public var blueprint: ShipBlueprint
    public var pos: V3
    public var orient: Orientation
    public var speed: Double
    public var rollRate: Double
    public var pitchRate: Double
    public var energy: Int
    public var missiles: Int
    public var hostile: Bool
    public var firingLaserTimer: Double
    public var ecmImmune: Bool
    /// Cargo type for canisters; for a player missile, the uid of its target.
    public var cargoCommodity: Int?
    public var role: String { blueprint.role }
}

public struct FlightEvents {
    public var docked = false
    public var playerDied = false
    public var shieldHit = false
    public var scooped: String?
    public var bountyEarned = 0
    public var destroyedName: String?
    public var message: String?
    public var ecmActive = false
}

public enum MissileState { case none, seeking, locked }

public final class SpaceBubble {
    public static let maxSpeed = 40.0
    public static let safeZoneDist = 2600.0

    public let system: PlanetarySystem
    public let witchspace: Bool
    let rng: Rng
    private var nextUid = 1

    public var speed = 12.0
    public var rollRate = 0.0
    public var pitchRate = 0.0
    public var frontShield = 255.0
    public var aftShield = 255.0
    public var energy = 255.0
    public var laserTemp = 0.0
    public var cabinTemp = 30.0
    public var altitude = 255.0

    public var missileState = MissileState.none
    public var missileTargetUid: Int?
    public var ecmTimer = 0.0
    public var energyBombFlash = 0.0
    public var dockingComputerOn = false

    public var planetPos = V3(0, -900, 6200)
    public var planetRadius = 1250.0
    public var sunPos = V3(-4500, 2200, -8800)
    public var sunRadius = 1150.0

    public var ships: [ShipInstance] = []
    public var explosions: [ExplosionCloud] = []
    public var stars: [V3] = []

    private var spawnTimer = 6.5
    private var fuelScoopAccum = 0.0

    public init(cmdr: Commander, system: PlanetarySystem, witchspace: Bool) {
        self.system = system
        self.witchspace = witchspace
        rng = Rng.make()
        for _ in 0 ..< 22 {
            let x = rng.range(-240, 240)
            let y = rng.range(-180, 180)
            let z = rng.range(25, 350)
            stars.append(V3(x, y, z))
        }
        if witchspace {
            planetPos = V3(0, 0, 999999)
            sunPos = V3(0, 0, -999999)
            spawnShip("THARGOID", pos: V3(220, 60, 1600), hostile: true, cmdr: cmdr)
            spawnShip("THARGOID", pos: V3(-280, -90, 2100), hostile: true, cmdr: cmdr)
        } else {
            let bp = ShipBlueprint.named(stationCode)
            ships.append(ShipInstance(uid: allocUid(), blueprint: bp, pos: V3(0, 0, -340), orient: Orientation(),
                                      speed: 0, rollRate: 0.35, pitchRate: 0, energy: 255, missiles: 0,
                                      hostile: false, firingLaserTimer: 0, ecmImmune: false, cargoCommodity: nil))
        }
    }

    private var stationCode: String { system.displayTechLevel >= 10 ? "DODO" : "CORIOLIS" }

    private func allocUid() -> Int {
        let u = nextUid
        nextUid += 1
        return u
    }

    public func setupArrivalFromHyperspace(cmdr: Commander) {
        ships.removeAll()
        explosions.removeAll()
        planetPos = V3(0, 180, 5600)
        sunPos = V3(3600, -1400, 7400)
        speed = 16
        dockingComputerOn = false
        if (cmdr.mission1Stage == 1 || cmdr.mission1Stage == 2)
            && ((cmdr.galaxyNum == 1 && cmdr.currSystem == 36) || (cmdr.galaxyNum == 2 && cmdr.currSystem == 36)) {
            spawnShip("CONSTRICTOR", pos: V3(0, 40, 1450), hostile: true, cmdr: cmdr)
        } else if rng.f64() < 0.55 {
            let x = rng.range(-450, 450)
            let y = rng.range(-250, 250)
            spawnShip("ASTEROID", pos: V3(x, y, 1750), hostile: false, cmdr: cmdr)
        }
    }

    public var station: ShipInstance? { ships.first { $0.role == "station" } }

    public var inSafeZone: Bool {
        guard let st = station else { return false }
        return st.pos.length < SpaceBubble.safeZoneDist
    }

    public var conditionStatus: String {
        if ships.contains(where: { $0.hostile }) { return "RED" }
        return ships.isEmpty ? "GREEN" : "YELLOW"
    }

    public var massLocked: Bool {
        if witchspace || inSafeZone { return true }
        if planetPos.length < 2400 || sunPos.length < 2400 { return true }
        return ships.contains { $0.pos.length < 2800 }
    }

    @discardableResult
    public func spawnShip(_ code: String, pos: V3? = nil, hostile: Bool? = nil, cargo: Int? = nil,
                          cmdr: Commander) -> ShipInstance {
        let bp = ShipBlueprint.named(code)
        let p: V3
        if let pos = pos {
            p = pos
        } else {
            let angle = rng.range(0, 2 * Double.pi)
            let r = rng.range(120, 420)
            let z = rng.range(1100, 1950)
            p = V3(r * cos(angle), r * sin(angle), z)
        }
        var orient = Orientation()
        let pr = rng.range(-0.8, 0.8)
        let rr = rng.range(-1.5, 1.5)
        let yr = rng.range(-0.8, 0.8)
        orient.rotateLocal(pitch: pr, roll: rr, yaw: yr)

        let isHostile: Bool
        if let h = hostile {
            isHostile = h
        } else {
            var h = ["pirate", "thargoid", "thargon", "boss"].contains(bp.role)
            if bp.role == "cop" && cmdr.legalStatus >= 40 { h = true }
            if bp.role == "bounty_hunter" && cmdr.legalStatus >= 20 { h = true }
            isHostile = h
        }
        let uid = allocUid()
        let roll = bp.role == "station" ? 0.35 : rng.range(-0.25, 0.25)
        let ship = ShipInstance(uid: uid, blueprint: bp, pos: p, orient: orient,
                                speed: bp.maxSpeed * (bp.maxSpeed > 0 ? 0.65 : 0.0), rollRate: roll,
                                pitchRate: 0, energy: bp.energy, missiles: bp.missiles, hostile: isHostile,
                                firingLaserTimer: 0, ecmImmune: ["CONSTRICTOR", "COUGAR", "THARGOID"].contains(bp.idCode),
                                cargoCommodity: cargo)
        ships.append(ship)
        return ship
    }

    /// Destroys everything except stations and the Constrictor; returns (name, bounty) of the kills with a bounty.
    public func triggerEnergyBomb() -> [(String, Int)] {
        energyBombFlash = 0.45
        var destroyed: [(String, Int)] = []
        var survivors: [ShipInstance] = []
        let old = ships
        ships = []
        for s in old {
            if s.role == "station" || s.blueprint.idCode == "CONSTRICTOR" {
                survivors.append(s)
            } else {
                createExplosion(s)
                if s.blueprint.bounty > 0 { destroyed.append((s.blueprint.name, s.blueprint.bounty)) }
            }
        }
        ships = survivors
        return destroyed
    }

    private func createExplosion(_ ship: ShipInstance) {
        var particles: [(offset: V3, velocity: V3)] = []
        for lv in ship.blueprint.vertices {
            let wv = ship.orient.localToWorld(lv)
            for _ in 0 ..< 2 {
                let vx = wv.x * rng.range(1.2, 2.8) + rng.range(-45, 45)
                let vy = wv.y * rng.range(1.2, 2.8) + rng.range(-45, 45)
                let vz = wv.z * rng.range(1.2, 2.8) + rng.range(-45, 45)
                particles.append((wv, V3(vx, vy, vz)))
            }
        }
        explosions.append(ExplosionCloud(pos: ship.pos, particles: particles, age: 0, duration: 1.35))
    }

    /// Returns (fired, ship hit, ship destroyed).
    public func firePlayerLaser(view: ViewDir, cmdr: inout Commander) -> (Bool, ShipInstance?, Bool) {
        let laserType = cmdr.laser(view)
        let power = laserPower(laserType)
        if power <= 0 || laserTemp >= 242 { return (false, nil, false) }
        laserTemp = min(laserTemp + (laserType != "MILITARY_LASER" ? 9.5 : 7.0), 255)

        var bestIdx: Int?
        var bestZ = 999999.0
        for (idx, s) in ships.enumerated() {
            var vx = s.pos.x
            let vy = s.pos.y
            var vz = s.pos.z
            switch view {
            case .rear: vx = -vx; vz = -vz
            case .left: let o = vx; vx = vz; vz = -o
            case .right: let o = vx; vx = -vz; vz = o
            case .front: break
            }
            if vz <= 25 || vz > 3200 { continue }
            let perp = hypot(vx, vy)
            if perp <= s.blueprint.sizeRadius * 1.12 + 12 && vz < bestZ {
                bestZ = vz
                bestIdx = idx
            }
        }
        guard let idx = bestIdx else { return (true, nil, false) }

        var dmg = power * 5
        if laserType == "MINING_LASER" && ships[idx].role == "asteroid" { dmg = 45 }
        if ships[idx].blueprint.idCode == "CONSTRICTOR" && laserType == "PULSE_LASER" { dmg = 0 }

        if ships[idx].role == "station" {
            cmdr.legalStatus = min(cmdr.legalStatus + 15, 255)
            for i in ships.indices where ships[i].role == "cop" { ships[i].hostile = true }
            let copCount = ships.filter { $0.role == "cop" }.count
            let hit = ships[idx]
            if copCount < 3 { spawnShip("VIPER", pos: V3(0, 0, -360), hostile: true, cmdr: cmdr) }
            return (true, hit, false)
        }

        ships[idx].hostile = true
        if ["trader", "shuttle", "cop"].contains(ships[idx].role) {
            cmdr.legalStatus = min(cmdr.legalStatus + 4, 255)
        }
        ships[idx].energy -= dmg
        let hit = ships[idx]
        if ships[idx].energy <= 0 {
            destroyShip(uid: ships[idx].uid, cmdr: &cmdr)
            return (true, hit, true)
        }
        return (true, hit, false)
    }

    private func destroyShip(uid: Int, cmdr: inout Commander) {
        guard let i = ships.firstIndex(where: { $0.uid == uid }) else { return }
        let ship = ships.remove(at: i)
        createExplosion(ship)
        if missileTargetUid == ship.uid {
            missileTargetUid = nil
            if missileState == .locked { missileState = .none }
        }
        if ship.blueprint.idCode == "ASTEROID" {
            let count = rng.usize(2 ... 4)
            for _ in 0 ..< count {
                let ox = rng.range(-40, 40), oy = rng.range(-40, 40), oz = rng.range(-40, 40)
                spawnShip("SPLINTER", pos: ship.pos + V3(ox, oy, oz), cmdr: cmdr)
            }
            if rng.f64() < 0.45 { spawnShip("BOULDER", pos: ship.pos, cmdr: cmdr) }
        } else if ship.blueprint.idCode == "BOULDER" {
            spawnShip("SPLINTER", pos: ship.pos, cmdr: cmdr)
        } else if ["trader", "pirate", "bounty_hunter", "boss"].contains(ship.role) {
            if rng.f64() < 0.60 {
                let ox = rng.range(-25, 25), oy = rng.range(-25, 25), oz = rng.range(-25, 25)
                spawnShip("CARGO", pos: ship.pos + V3(ox, oy, oz), cmdr: cmdr)
            }
            if rng.f64() < 0.45 {
                let ox = rng.range(-30, 30), oy = rng.range(-30, 30), oz = rng.range(-30, 30)
                spawnShip("PLATE", pos: ship.pos + V3(ox, oy, oz), cmdr: cmdr)
            }
            if rng.f64() < 0.20 { spawnShip("ESCAPE_POD", pos: ship.pos, cmdr: cmdr) }
        }
        if ship.blueprint.idCode == "CONSTRICTOR" { cmdr.mission1Stage = 3 }
    }

    /// Fires the locked missile; returns its target.
    public func launchPlayerMissile(cmdr: inout Commander) -> ShipInstance? {
        if cmdr.missiles <= 0 || missileState != .locked || missileTargetUid == nil { return nil }
        guard let tuid = missileTargetUid, let target = ships.first(where: { $0.uid == tuid }) else { return nil }
        cmdr.missiles -= 1
        missileState = .none
        missileTargetUid = nil
        ships.append(ShipInstance(uid: allocUid(), blueprint: ShipBlueprint.named("MISSILE"), pos: V3(0, -14, 45),
                                  orient: Orientation(), speed: 46, rollRate: 0, pitchRate: 0, energy: 20,
                                  missiles: 0, hostile: false, firingLaserTimer: 0, ecmImmune: false,
                                  cargoCommodity: target.uid))
        return target
    }

    public func update(dt: Double, roll rollInput: Double, pitch pitchInput: Double, speedDelta: Double,
                       cmdr: inout Commander) -> FlightEvents {
        var ev = FlightEvents()
        ev.ecmActive = ecmTimer > 0

        rollRate = rollInput
        pitchRate = pitchInput
        if abs(speedDelta) > 0.01 {
            speed = min(max(speed + speedDelta * 26 * dt, 1), SpaceBubble.maxSpeed)
        }
        if dockingComputerOn && updateDockingComputer() {
            ev.docked = true
            return ev
        }

        let rollAng = rollRate * 1.95 * dt
        let pitchAng = pitchRate * 1.55 * dt
        let forward = speed * 18 * dt

        laserTemp = max(laserTemp - 28 * dt, 0)
        if ecmTimer > 0 {
            ecmTimer = max(ecmTimer - dt, 0)
            energy = max(energy - 12 * dt, 0)
        }
        if energyBombFlash > 0 { energyBombFlash = max(energyBombFlash - dt, 0) }

        let recharge = cmdr.navalEnergyUnit ? 22.0 : cmdr.extraEnergyUnit ? 14.0 : 7.0
        energy = min(energy + recharge * dt, 255)
        if frontShield < 255 && energy > 32 {
            let d = min(255 - frontShield, 12 * dt)
            frontShield += d
            energy -= d * 0.35
        }
        if aftShield < 255 && energy > 32 {
            let d = min(255 - aftShield, 12 * dt)
            aftShield += d
            energy -= d * 0.35
        }

        if !witchspace {
            var p = planetPos; p.z -= forward
            planetPos = rotatePointByPlayer(p, roll: rollAng, pitch: pitchAng)
            var s = sunPos; s.z -= forward
            sunPos = rotatePointByPlayer(s, roll: rollAng, pitch: pitchAng)

            let pDist = max(planetPos.length - planetRadius, 0)
            let sDist = max(sunPos.length - sunRadius, 0)
            altitude = min(max((min(pDist, sDist) / 2200) * 255, 0), 255)

            if sDist < 1400 {
                cabinTemp = min(30 + (1 - sDist / 1400) * 245, 255)
                if cmdr.fuelScoops && cabinTemp > 155 && cmdr.fuelTenths < cmdr.maxFuelTenths {
                    fuelScoopAccum += dt * 4.5
                    if fuelScoopAccum >= 1 {
                        fuelScoopAccum -= 1
                        cmdr.fuelTenths = min(cmdr.fuelTenths + 1, cmdr.maxFuelTenths)
                        ev.scooped = "FUEL SCOOPED"
                    }
                }
            } else {
                cabinTemp = max(cabinTemp - 35 * dt, 30)
            }

            if altitude <= 1 || cabinTemp >= 254 {
                ev.playerDied = true
                return ev
            }

            if station == nil && pDist < 2400 {
                var o = Orientation()
                o.nosev = planetPos.normalized
                o.tidy()
                ships.append(ShipInstance(uid: allocUid(), blueprint: ShipBlueprint.named(stationCode),
                                          pos: V3(planetPos.x * 0.35, planetPos.y * 0.35 + 220, 1950),
                                          orient: o, speed: 0, rollRate: 0.35, pitchRate: 0, energy: 255,
                                          missiles: 0, hostile: false, firingLaserTimer: 0, ecmImmune: false,
                                          cargoCommodity: nil))
            }
        }

        // Stardust
        for i in stars.indices {
            var st = stars[i]
            st.z -= forward * 0.45
            var r = rotatePointByPlayer(st, roll: rollAng, pitch: pitchAng)
            if r.z < 20 {
                r.z += 320
                r.x = rng.range(-220, 220)
                r.y = rng.range(-160, 160)
            } else if r.z > 350 {
                r.z -= 320
            }
            if abs(r.x) > 250 { r.x = -r.x * 0.9 }
            if abs(r.y) > 190 { r.y = -r.y * 0.9 }
            stars[i] = r
        }

        // Missile lock
        if missileState == .seeking {
            for s in ships where s.role != "station" {
                if s.pos.z > 40 && hypot(s.pos.x, s.pos.y) < s.blueprint.sizeRadius * 1.6 + 28 {
                    missileState = .locked
                    missileTargetUid = s.uid
                    ev.message = "TARGET LOCKED: \(s.blueprint.name.uppercased())"
                    break
                }
            }
        }

        let uids = ships.map { $0.uid }
        var toRemove: [Int] = []
        for uid in uids {
            guard let idx = ships.firstIndex(where: { $0.uid == uid }) else { continue }
            if ships[idx].firingLaserTimer > 0 {
                ships[idx].firingLaserTimer = max(ships[idx].firingLaserTimer - dt, 0)
            }
            var sp = ships[idx].pos; sp.z -= forward
            ships[idx].pos = rotatePointByPlayer(sp, roll: rollAng, pitch: pitchAng)
            ships[idx].orient.sidev = rotatePointByPlayer(ships[idx].orient.sidev, roll: rollAng, pitch: pitchAng)
            ships[idx].orient.roofv = rotatePointByPlayer(ships[idx].orient.roofv, roll: rollAng, pitch: pitchAng)
            ships[idx].orient.nosev = rotatePointByPlayer(ships[idx].orient.nosev, roll: rollAng, pitch: pitchAng)
            if ships[idx].speed > 0 {
                let step = ships[idx].speed * 18 * dt
                ships[idx].pos = ships[idx].pos + ships[idx].orient.nosev * step
            }
            let pr = ships[idx].pitchRate * dt
            let rr = ships[idx].rollRate * dt
            ships[idx].orient.rotateLocal(pitch: pr, roll: rr, yaw: 0)

            if ships[idx].role == "station" {
                let pos = ships[idx].pos
                let dist = pos.length
                let sizeR = ships[idx].blueprint.sizeRadius
                if dist < sizeR * 0.92 {
                    let local = ships[idx].orient.worldToLocal(-pos)
                    let inSlot = local.z > 60 && abs(local.x) < 48 && abs(local.y) < 22
                    let approachCos = ships[idx].orient.nosev.z
                    let rollAlign = abs(ships[idx].orient.sidev.x)
                    if inSlot && approachCos < -0.72 && rollAlign > 0.65 {
                        ev.docked = true
                        return ev
                    } else {
                        ev.shieldHit = true
                        applyPlayerDamage(45, front: true)
                        ships[idx].pos = pos.normalized * (sizeR * 1.15)
                        if energy <= 0 {
                            ev.playerDied = true
                            return ev
                        }
                    }
                }
                continue
            }

            let sPos = ships[idx].pos
            let sRole = ships[idx].role
            let sHostile = ships[idx].hostile
            let sSizeR = ships[idx].blueprint.sizeRadius
            let sScoopable = ships[idx].blueprint.scoopable
            let dist = sPos.length

            if dist < max(sSizeR * 0.85, 28) {
                if sRole == "missile" && sHostile {
                    ev.shieldHit = true
                    applyPlayerDamage(85, front: sPos.z >= 0)
                    createExplosion(ships[idx])
                    toRemove.append(uid)
                    if energy <= 0 {
                        ev.playerDied = true
                        return ev
                    }
                    continue
                }
                if cmdr.fuelScoops && sScoopable && sPos.y < 16 {
                    ev.scooped = scoopObject(ships[idx], cmdr: &cmdr)
                    toRemove.append(uid)
                    continue
                } else if sRole != "missile" {
                    ev.shieldHit = true
                    applyPlayerDamage(35, front: sPos.z >= 0)
                    ships[idx].energy -= 60
                    if ships[idx].energy <= 0 {
                        let bounty = ships[idx].blueprint.bounty
                        let name = ships[idx].blueprint.name
                        destroyShip(uid: uid, cmdr: &cmdr)
                        if bounty > 0 {
                            cmdr.creditsTenths += bounty
                            cmdr.scoreKills += 1
                            ev.bountyEarned += bounty
                            ev.destroyedName = name
                        }
                    }
                    if energy <= 0 {
                        ev.playerDied = true
                        return ev
                    }
                    continue
                }
            }

            if dist > 6500 && ships[idx].blueprint.idCode != "CONSTRICTOR" {
                toRemove.append(uid)
                continue
            }

            runAITactics(uid: uid, dt: dt, ev: &ev, cmdr: &cmdr)
            if energy <= 0 {
                ev.playerDied = true
                return ev
            }
        }

        for r in toRemove {
            if let i = ships.firstIndex(where: { $0.uid == r }) { ships.remove(at: i) }
        }

        var active: [ExplosionCloud] = []
        for var e in explosions {
            e.age += dt
            if e.age < e.duration {
                var p = e.pos; p.z -= forward
                e.pos = rotatePointByPlayer(p, roll: rollAng, pitch: pitchAng)
                active.append(e)
            }
        }
        explosions = active

        if !inSafeZone {
            spawnTimer -= dt
            if spawnTimer <= 0 {
                spawnTimer = rng.range(9, 16)
                spawnAmbientEncounter(cmdr: cmdr)
            }
        }
        return ev
    }

    private func runAITactics(uid: Int, dt: Double, ev: inout FlightEvents, cmdr: inout Commander) {
        guard let idx = ships.firstIndex(where: { $0.uid == uid }) else { return }

        if ecmTimer > 0 && ships[idx].role == "missile" && !ships[idx].ecmImmune {
            createExplosion(ships.remove(at: idx))
            return
        }

        // Player missile homing on its target
        if ships[idx].role == "missile" && !ships[idx].hostile, let tuid = ships[idx].cargoCommodity {
            guard let t = ships.firstIndex(where: { $0.uid == tuid }) else {
                createExplosion(ships.remove(at: idx))
                return
            }
            let targetPos = ships[t].pos
            let targetR = ships[t].blueprint.sizeRadius
            let targetImmune = ships[t].ecmImmune
            let toTarget = targetPos - ships[idx].pos
            let dist = toTarget.length
            if dist < targetR + 26 {
                if targetImmune && rng.f64() < 0.5 {
                    ecmTimer = 1.2
                    createExplosion(ships.remove(at: idx))
                    ev.message = "E.C.M. JAMMING DETECTED"
                    return
                }
                ships[t].energy -= 180
                let dead = ships[t].energy <= 0
                let bounty = ships[t].blueprint.bounty
                let name = ships[t].blueprint.name
                createExplosion(ships.remove(at: idx))
                if dead {
                    destroyShip(uid: tuid, cmdr: &cmdr)
                    cmdr.scoreKills += 1
                    if bounty > 0 {
                        cmdr.creditsTenths += bounty
                        ev.bountyEarned += bounty
                    }
                    ev.destroyedName = name
                }
                return
            }
            SpaceBubble.steer(&ships[idx], toward: toTarget, mult: 2.5)
            return
        }

        if ships[idx].role == "missile" && ships[idx].hostile {
            SpaceBubble.steer(&ships[idx], toward: -ships[idx].pos, mult: 2.2)
            return
        }
        if ships[idx].role == "asteroid" || ships[idx].role == "cargo" { return }

        if ships[idx].hostile {
            let pos = ships[idx].pos
            let toPlayer = -pos
            let dist = toPlayer.length
            let dir = toPlayer.normalized
            let target = dist < 240 ? V3(dir.x, -dir.y, -dir.z) : dir
            SpaceBubble.steer(&ships[idx], toward: target, mult: 1.0)

            let aimCos = ships[idx].orient.nosev.dot(dir)
            let lp = ships[idx].blueprint.laserPower
            if aimCos > 0.88 && dist < 1750 && lp > 0 {
                if rng.f64() < 1.8 * dt {
                    ships[idx].firingLaserTimer = 0.22
                    ev.shieldHit = true
                    applyPlayerDamage(Double(lp) * 4.5, front: pos.z >= 0)
                }
            }
            if ships[idx].role == "thargoid" && rng.f64() < 0.08 * dt {
                if ships.filter({ $0.role == "thargon" }).count < 4 {
                    spawnShip("THARGON", pos: pos, hostile: true, cmdr: cmdr)
                }
            }
            guard let i2 = ships.firstIndex(where: { $0.uid == uid }) else { return }
            if !inSafeZone && ships[i2].missiles > 0 && dist > 450 && dist < 2000 && rng.f64() < 0.04 * dt {
                ships[i2].missiles -= 1
                ships.append(ShipInstance(uid: allocUid(), blueprint: ShipBlueprint.named("MISSILE"), pos: pos,
                                          orient: ships[i2].orient, speed: 42, rollRate: 0, pitchRate: 0,
                                          energy: 15, missiles: 0, hostile: true, firingLaserTimer: 0,
                                          ecmImmune: false, cargoCommodity: nil))
                ev.message = "INCOMING MISSILE!"
            }
        }
    }

    private static func steer(_ ship: inout ShipInstance, toward target: V3, mult: Double) {
        let lt = ship.orient.worldToLocal(target.normalized)
        if abs(lt.x) > 0.08 {
            ship.rollRate = (lt.x > 0 ? 1.0 : -1.0) * ship.blueprint.turnRate * 1.2 * mult
        } else {
            ship.rollRate = 0
        }
        var pitchDir = lt.y > 0 ? 1.0 : -1.0
        if lt.z < 0 && abs(lt.y) < 0.2 { pitchDir = 1.0 }
        ship.pitchRate = pitchDir * ship.blueprint.turnRate * 0.95 * mult
    }

    private func applyPlayerDamage(_ dmg: Double, front: Bool) {
        if front {
            if frontShield >= dmg {
                frontShield -= dmg
            } else {
                let rem = dmg - frontShield
                frontShield = 0
                energy = max(energy - rem, 0)
            }
        } else if aftShield >= dmg {
            aftShield -= dmg
        } else {
            let rem = dmg - aftShield
            aftShield = 0
            energy = max(energy - rem, 0)
        }
    }

    private func scoopObject(_ ship: ShipInstance, cmdr: inout Commander) -> String {
        let code = ship.blueprint.idCode
        func one(_ idx: Int, _ label: String) -> String {
            if cmdr.cargoTonnesFree > 0 {
                cmdr.cargo[idx] += 1
                return label
            }
            return "CARGO BAY FULL"
        }
        if code == "THARGON" { return one(16, "SCOOPED: ALIEN ITEMS (1t)") }
        if code == "SPLINTER" || code == "BOULDER" { return one(12, "SCOOPED: MINERALS (1t)") }
        if code == "PLATE" { return one(9, "SCOOPED: ALLOYS (1t)") }
        if code == "ESCAPE_POD" { return one(3, "SCOOPED: ESCAPE CAPSULE (SLAVES)") }

        let goodIdx = min(ship.cargoCommodity ?? rng.usize(0 ... 15), 15)
        let good = commodities[goodIdx]
        if good.units == 0 && cmdr.cargoTonnesFree <= 0 { return "CARGO BAY FULL" }
        cmdr.cargo[goodIdx] += 1
        return "SCOOPED: \(good.name.uppercased()) (1\(good.unitStr))"
    }

    private func spawnAmbientEncounter(cmdr: Commander) {
        if ships.count >= 7 { return }
        if witchspace {
            spawnShip("THARGOID", hostile: true, cmdr: cmdr)
            return
        }
        let danger = 7 - system.govtype
        let roll = rng.f64()
        if roll < 0.14 * (Double(danger) / 4.0) {
            let pirates = ["SIDEWINDER", "MAMBA", "KRAIT", "ADDER", "GECKO", "COBRA_MK1", "ASP_MK2", "WOLF_MK2", "MORAY"]
            let maxC = min(max(danger / 2, 1), 3)
            let count = rng.usize(1 ... maxC)
            for _ in 0 ..< count {
                spawnShip(pirates[rng.usize(0 ..< pirates.count)], hostile: true, cmdr: cmdr)
            }
        } else if roll < 0.25 {
            let traders = ["COBRA_MK3", "PYTHON", "BOA", "ANACONDA", "FER_DE_LANCE"]
            spawnShip(traders[rng.usize(0 ..< traders.count)], hostile: false, cmdr: cmdr)
        } else if roll < 0.32 && cmdr.legalStatus >= 30 {
            spawnShip("VIPER", hostile: true, cmdr: cmdr)
        } else if roll < 0.36 {
            if rng.f64() < 0.18 {
                spawnShip("THARGOID", hostile: true, cmdr: cmdr)
            } else {
                spawnShip("ASTEROID", hostile: false, cmdr: cmdr)
            }
        }
    }

    private func updateDockingComputer() -> Bool {
        guard let st = station else {
            dockingComputerOn = false
            return false
        }
        let distToSt = st.pos.length
        let local = st.orient.worldToLocal(-st.pos)
        let waypoint = (local.z > 100 && abs(local.x) < 85 && abs(local.y) < 85)
            ? st.pos + st.orient.nosev * 90
            : st.pos + st.orient.nosev * 360
        let wp = waypoint.normalized
        if abs(wp.x) > 0.04 {
            rollRate = wp.x > 0 ? -1.0 : 1.0
        } else {
            rollRate = -st.orient.sidev.y * 1.4
        }
        if abs(wp.y) > 0.03 || wp.z < 0 {
            pitchRate = wp.y > 0 ? 1.0 : -1.0
        } else {
            pitchRate = 0
        }
        speed = distToSt > 420 ? 14 : 9
        if distToSt < st.blueprint.sizeRadius * 0.98 && local.z > 40 {
            dockingComputerOn = false
            return true
        }
        return false
    }

    /// In-system jump; returns a message if it could not jump or was interrupted.
    public func performTorusJump(cmdr: Commander) -> String? {
        if massLocked { return "MASS LOCKED" }
        planetPos.z -= 1150
        sunPos.z -= 1150
        if rng.f64() < 0.14 {
            spawnAmbientEncounter(cmdr: cmdr)
            return "JUMP INTERRUPTED"
        }
        return nil
    }
}
