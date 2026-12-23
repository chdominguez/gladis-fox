import CoreGraphics
import Foundation

/// What the app feeds her every frame.
public struct Inputs: Sendable {
    public var now: Double
    public var dt: Double
    public var cursor: CGPoint
    public var cursorVel: CGVector
    public var userIdle: Double
    public var quiet: Bool
    /// A mouse button is held somewhere (the user is dragging a window, selecting text...).
    public var buttonDown: Bool
    public init(now: Double, dt: Double, cursor: CGPoint, cursorVel: CGVector, userIdle: Double, quiet: Bool, buttonDown: Bool = false) {
        self.now = now; self.dt = dt; self.cursor = cursor; self.cursorVel = cursorVel; self.userIdle = userIdle; self.quiet = quiet
        self.buttonDown = buttonDown
    }
}

/// Where Gladis wants her.
public enum TaskGoal: Equatable, Sendable {
    case cursor
    case place(PlatformKind, CGFloat)
    case home
}

public final class Fox {
    /// Points per rig unit on screen (canvas pixels are 2 pt, rig is 1.25 px per unit).
    public static let unit: CGFloat = 2.5
    public static let walkSpeed: CGFloat = 85, runSpeed: CGFloat = 300, hangSpeed: CGFloat = 70, climbSpeed: CGFloat = 130
    public static let gravity: CGFloat = 2200

    public enum Motion: String, Sendable { case ground, jump, fall, climb, hang, held }

    // Physical state. `pos` is her feet, or her grip on the menu bar while hanging.
    public private(set) var pos: CGPoint
    public private(set) var facing = 1
    public private(set) var motion: Motion = .fall
    public private(set) var support: PlatformKind?
    private var supportFrame: CGRect?
    private var vel = CGVector.zero
    private var moving = false
    private var running = false
    private var walkPhase: CGFloat = 0

    // Jump
    private var jFrom = CGPoint.zero, jTo = CGPoint.zero, jT = 0.0, jDur = 0.5, jH: CGFloat = 30
    private var jTarget: PlatformKind?, jToHang = false, jPounce = false
    // Climb
    private var cTarget: PlatformKind?, cTo: CGFloat = 0, cTopY: CGFloat = 0

    // Navigation
    public private(set) var goal: (PlatformKind, CGFloat)?
    public private(set) var arrived = false
    private var noPath = 0.0

    // Home
    public var homeScreen = 0
    public var homeX: CGFloat = 100
    public var atHome: Bool {
        motion == .ground && support == .floor(homeScreen) && abs(pos.x - homeX) < 12
    }

    // Behavior
    public enum Activity: Equatable, Sendable {
        case none, sit, sleep, nap, stretch, wave, petted, crouch, startled, look, read, emote, waiting, bow
        case water, dig, eat
    }
    public private(set) var activity: Activity = .none
    private var activityStart = 0.0, activityUntil = 0.0
    public var task: TaskGoal? { didSet { if task != oldValue { arrived = false; noPath = 0; if task != nil { wakeIfAsleep() } } } }
    public var forcedSleep = false
    public var mischief = false
    public var emote: Emote = .none
    private var emoteUntil = 0.0
    private var chasing = false
    private var chaseCooldown = 0.0
    private var pounceCooldown = 0.0
    private var startleCooldown = 0.0
    private var lastCursorMove = 0.0
    private var cursorRestStart = 0.0
    private var reversals: [Double] = []
    private var lastDX: CGFloat = 0
    private var nextIdleDecision = 0.0
    private var crouchTarget = CGPoint.zero
    private var heldOffset = CGVector.zero
    private var now = 0.0
    /// While true, the app should move the cursor to `cursorCarry` (mischief).
    public private(set) var cursorCarry: CGPoint?
    private var carryUntil = 0.0
    public private(set) var poofed = 0.0
    private var rng = SystemRandomNumberGenerator()

    public var coat: Coat = .orange
    public var outfit = Outfit()
    /// What she carries in her mouth.
    public private(set) var prop: Prop = .none
    private var propUntil = 0.0
    public func hold(_ p: Prop, for seconds: Double = .infinity) { prop = p; propUntil = now + seconds }

    /// How she feels, which tilts what she does on her own.
    public var mood = Needs()
    /// Things that happened to her since the app last asked.
    public enum Event: Equatable, Sendable { case petted, pounced, strolled }
    private var events: [Event] = []
    public func takeEvents() -> [Event] { defer { events.removeAll() }; return events }

    // Play with another fox (see `Duo`). While `playing`, the Duo steers her: cursor games, naps and wandering
    // pause, and she walks to `playGoal` (or stays put when it's nil). Errands (`task`) still come first.
    public var playing = false {
        didSet {
            guard playing != oldValue else { return }
            if playing { chasing = false; napAfterArrival = false; if activity == .crouch { activity = .none } }
            else { playGoal = nil; playDig = false; goal = nil; running = false; nextIdleDecision = now + Double.random(in: 2...5, using: &rng) }
        }
    }
    public var playGoal: (PlatformKind, CGFloat)?
    public var playRun = false
    /// While playing: if there's no way to `playGoal`, dig a shortcut like she does on errands.
    public var playDig = false

    public init(at p: CGPoint, coat: Coat = .orange) { pos = p; self.coat = coat }

    // MARK: Public controls

    public func setActivity(_ a: Activity, for seconds: Double) {
        activity = a; activityStart = now; activityUntil = now + seconds
    }

    public func show(_ e: Emote, for seconds: Double) { emote = e; emoteUntil = now + seconds }

    public func grab(cursor: CGPoint) {
        motion = .held; support = nil; moving = false; chasing = false
        activity = .none
        // Hold her by the scruff, a bit behind the head.
        heldOffset = CGVector(dx: CGFloat(facing) * -2 * Fox.unit, dy: -31 * Fox.unit)
        pos = CGPoint(x: cursor.x + heldOffset.dx, y: cursor.y + heldOffset.dy)
    }

    public func release(velocity: CGVector) {
        guard motion == .held else { return }
        motion = .fall
        chaseCooldown = now + 4  // a little dizzy after being carried
        vel = CGVector(dx: max(-1600, min(1600, velocity.dx)), dy: max(-1600, min(1600, velocity.dy)))
        if abs(vel.dx) > 600 || abs(vel.dy) > 600 { show(.exclaim, for: 1) }
    }

    /// A single click on her.
    public func poke() {
        guard motion == .ground else { return }
        if activity == .sleep || activity == .nap { wake(); return }
        show(.question, for: 1.4)
        hop(dx: 0, height: 22)
    }

    public func wake() {
        forcedSleep = false
        if activity == .sleep || activity == .nap { setActivity(.stretch, for: 1.4) }
    }

    private func wakeIfAsleep() { if activity == .sleep || activity == .nap { setActivity(.stretch, for: 0.8) } }

    public var isMoving: Bool { moving }
    public var isJumping: Bool { motion == .jump }
    public var isChasingCursor: Bool { chasing || activity == .crouch }

    /// Standing around with nothing to do: free to play.
    public var isIdle: Bool {
        motion == .ground && goal == nil && !moving && !chasing && task == nil && !playing && [.none, .sit, .look].contains(activity)
    }

    public func wantsSleep(_ inp: Inputs) -> Bool { forcedSleep || inp.quiet || inp.userIdle > 600 }

    public func face(toward x: CGFloat) {
        guard motion == .ground || motion == .hang, abs(x - pos.x) > 1 else { return }
        facing = x > pos.x ? 1 : -1
    }

    /// A leap along the platform she's standing on (leapfrog, a happy hop).
    public func leap(to x: CGFloat, height: CGFloat) {
        guard motion == .ground, let k = support, let seg = lastWorld?.segment(k, at: pos.x, slack: 6) else { return }
        activity = .none
        startJump(to: CGPoint(x: seg.clamp(x, inset: 10), y: seg.y), platform: k)
        jH = height
    }

    /// Drop from the menu bar.
    public func letGo() { if motion == .hang { startFall() } }

    /// Amble somewhere on her own (e.g. to make room for her friend).
    public func stroll(to k: PlatformKind, x: CGFloat) {
        guard task == nil, !playing, motion == .ground else { return }
        goal = (k, x); running = false; activity = .none
        nextIdleDecision = now + Double.random(in: 3...6, using: &rng)
    }

    public func teleport(to p: CGPoint) {
        pos = p; motion = .fall; vel = .zero; support = nil
    }

    // MARK: Tick

    public func tick(_ inp: Inputs, world: World) {
        now = inp.now
        let dt = min(inp.dt, 1.0 / 20)
        if emote != .none && now > emoteUntil { emote = .none }
        if prop != .none && now > propUntil { prop = .none }
        if cursorCarry != nil && now > carryUntil { cursorCarry = nil }
        trackCursor(inp)

        switch motion {
        case .held:
            pos = CGPoint(x: inp.cursor.x + heldOffset.dx, y: inp.cursor.y + heldOffset.dy)
            if inp.cursorVel.dx > 40 { facing = 1 } else if inp.cursorVel.dx < -40 { facing = -1 }
            return
        case .jump: stepJump(dt, world)
        case .fall: stepFall(dt, world)
        case .climb: stepClimb(dt, world)
        case .ground, .hang: followSupport(world)
        }
        if motion == .ground || motion == .hang {
            think(inp, world)
            locomote(dt, world)
        }
        if mischief, cursorCarry != nil { cursorCarry = CGPoint(x: pos.x + CGFloat(facing) * 8 * Fox.unit, y: pos.y + 24 * Fox.unit) }
    }

    // MARK: Physics

    private func land(on p: Platform, x: CGFloat) {
        support = p.kind
        pos = CGPoint(x: p.clamp(x), y: p.y)
        motion = p.isCeiling ? .hang : .ground
        vel = .zero
        if case .window(let id) = p.kind { supportFrame = lastWorld?.window(id)?.frame } else { supportFrame = nil }
    }

    private var lastWorld: World?

    private func followSupport(_ world: World) {
        lastWorld = world
        guard let k = support else { startFall(); return }
        var x = pos.x
        if case .window(let id) = k {
            guard let w = world.window(id) else { startFall(startled: true); return }
            if let old = supportFrame { x += w.frame.minX - old.minX }
            supportFrame = w.frame
        }
        guard let seg = world.segment(k, at: x, slack: 4) else { startFall(startled: true); return }
        pos = CGPoint(x: seg.clamp(x), y: seg.y)
    }

    private var startledFall = false

    private func startFall(startled: Bool = false) {
        if motion == .hang { pos.y -= Navigator.hangDrop }
        motion = .fall; support = nil; vel = .zero; moving = false
        startledFall = startled
        if startled { show(.exclaim, for: 0.8) }
    }

    private func stepFall(_ dt: Double, _ world: World) {
        lastWorld = world
        let prevY = pos.y
        vel.dy -= Fox.gravity * CGFloat(dt)
        vel.dy = max(vel.dy, -2400)
        pos.x += vel.dx * CGFloat(dt)
        pos.y += vel.dy * CGFloat(dt)
        vel.dx *= 0.995
        if vel.dx > 20 { facing = 1 } else if vel.dx < -20 { facing = -1 }
        // Walls of the screens: bounce back in.
        let si = world.nearestScreen(to: CGPoint(x: pos.x, y: max(pos.y, world.lowestFloor + 1)))
        if !world.screens.isEmpty, world.screenIndex(at: CGPoint(x: pos.x, y: max(pos.y, world.lowestFloor + 1))) == nil {
            let f = world.screens[si].frame
            if pos.x < f.minX { pos.x = f.minX + 10; vel.dx = abs(vel.dx) * 0.4 }
            if pos.x > f.maxX { pos.x = f.maxX - 10; vel.dx = -abs(vel.dx) * 0.4 }
        }
        if vel.dy <= 0 {
            let cands = world.platforms.filter { !$0.isCeiling && $0.contains(x: pos.x, slack: 2) && prevY >= $0.y - 0.5 && pos.y <= $0.y }
            if let p = cands.max(by: { $0.y < $1.y }) {
                land(on: p, x: pos.x)
                startledFall = false
                if prevY - p.y > 4 { setActivity(.none, for: 0) }
                return
            }
        }
        if pos.y < world.lowestFloor - 400 {
            // Lost: come back in from the top of the home screen.
            if homeScreen < world.screens.count {
                let s = world.screens[homeScreen]
                pos = CGPoint(x: homeX, y: s.menuBarBottom - 120); vel = .zero
            }
        }
    }

    private func startJump(to target: CGPoint, platform: PlatformKind?, hang: Bool = false, pounce: Bool = false) {
        jFrom = motion == .hang ? CGPoint(x: pos.x, y: pos.y - Navigator.hangDrop) : pos
        jTo = target
        jTarget = platform; jToHang = hang; jPounce = pounce
        let d = hypot(jTo.x - jFrom.x, jTo.y - jFrom.y)
        jDur = min(0.95, max(0.32, 0.3 + Double(d) / 900))
        let dy = jTo.y - jFrom.y
        jH = 26 + max(0, dy) * 0.35 + (pounce ? 30 : 0)
        jT = 0
        motion = .jump; support = nil; moving = false
        if jTo.x > jFrom.x + 2 { facing = 1 } else if jTo.x < jFrom.x - 2 { facing = -1 }
    }

    private func hop(dx: CGFloat, height: CGFloat) {
        guard motion == .ground, let k = support else { return }
        startJump(to: CGPoint(x: pos.x + dx, y: pos.y), platform: k)
        jH = height
    }

    private var jumpRising: Bool { jT / jDur < 0.5 }

    private func stepJump(_ dt: Double, _ world: World) {
        lastWorld = world
        jT += dt
        let u = CGFloat(min(1, jT / jDur))
        let prev = pos
        pos = CGPoint(x: jFrom.x + (jTo.x - jFrom.x) * u, y: jFrom.y + (jTo.y - jFrom.y) * u + jH * 4 * u * (1 - u))
        if u >= 1 {
            let v = CGVector(dx: (pos.x - prev.x) / CGFloat(dt), dy: 0)
            if let k = jTarget, let seg = world.segment(k, at: jTo.x, slack: 12) {
                if jToHang {
                    land(on: seg, x: jTo.x)
                } else if abs(seg.y - jTo.y) < 40 {
                    land(on: seg, x: jTo.x)
                } else { motion = .fall; vel = v }
            } else {
                motion = .fall; vel = CGVector(dx: v.dx * 0.5, dy: jPounce ? 0 : -100)
                if jPounce && mischief { cursorCarry = pos; carryUntil = now + 0.45 }
            }
        }
    }

    private func stepClimb(_ dt: Double, _ world: World) {
        lastWorld = world
        guard let k = cTarget, let seg = world.segment(k, near: cTo) else { startFall(startled: true); return }
        if case .window(let id) = k, let w = world.window(id) {
            // Follow the wall if the window moves.
            let wallX = facing > 0 ? w.frame.minX : w.frame.maxX
            pos.x = wallX - CGFloat(facing) * Navigator.climbOffset
        }
        pos.y += Fox.climbSpeed * CGFloat(dt)
        walkPhase += Fox.climbSpeed * CGFloat(dt) / 40
        if pos.y >= seg.y - 6 {
            pos.y = seg.y
            motion = .ground
            startJump(to: CGPoint(x: seg.clamp(cTo), y: seg.y), platform: k)
            jH = 18; jDur = 0.3
        }
    }

    // MARK: Brain

    private func trackCursor(_ inp: Inputs) {
        let speed = hypot(inp.cursorVel.dx, inp.cursorVel.dy)
        if speed > 30 { lastCursorMove = now; cursorRestStart = now }
        // Petting: back-and-forth over her body.
        if bodyRect.insetBy(dx: -6, dy: -6).contains(inp.cursor), abs(inp.cursorVel.dx) > 60 {
            if lastDX != 0, (inp.cursorVel.dx > 0) != (lastDX > 0) { reversals.append(now) }
            lastDX = inp.cursorVel.dx
        }
        reversals.removeAll { now - $0 > 1.6 }
    }

    public var bodyRect: CGRect {
        let u = Fox.unit
        switch motion {
        case .hang: return CGRect(x: pos.x - 8 * u, y: pos.y - 37 * u, width: 16 * u, height: 36 * u)
        case .held: return CGRect(x: pos.x - 8 * u, y: pos.y, width: 16 * u, height: 34 * u)
        default:
            if activity == .sleep || activity == .nap { return CGRect(x: pos.x - 14 * u, y: pos.y, width: 28 * u, height: 12 * u) }
            return CGRect(x: pos.x - 12 * u, y: pos.y, width: 24 * u, height: 24 * u)
        }
    }

    public var headPoint: CGPoint {
        motion == .hang ? CGPoint(x: pos.x + CGFloat(facing) * 3 * Fox.unit, y: pos.y - 8 * Fox.unit)
            : CGPoint(x: pos.x + CGFloat(facing) * 9 * Fox.unit, y: pos.y + 20 * Fox.unit)
    }

    private var sleepy: Bool { activity == .sleep || activity == .nap }

    private func think(_ inp: Inputs, _ world: World) {
        let activityOver = activity != .sleep && activity != .waiting && activity != .read && now >= activityUntil
        if activityOver && activity != .none { activity = .none }

        if let task {
            chasing = false
            switch task {
            case .cursor:
                if let (p, x) = world.target(near: inp.cursor, from: pos.x) { goal = (p.kind, x) }
            case .place(let k, let x): goal = (k, x)
            case .home: goal = (.floor(homeScreen), homeX)
            }
            // On an errand: run when it's far.
            if let (_, gx) = goal { running = abs(gx - pos.x) > 160 || (running && abs(gx - pos.x) > 40) }
            return
        }

        if playing {
            chasing = false
            goal = playGoal
            running = playRun
            return
        }

        let wantsSleep = self.wantsSleep(inp)
        if wantsSleep {
            chasing = false
            if atHome { if activity != .sleep { setActivity(.sleep, for: .infinity) }; goal = nil } else { goal = (.floor(homeScreen), homeX); running = false }
            return
        }
        if activity == .sleep { setActivity(.stretch, for: 1.4); return }
        if activity == .nap && now < activityUntil {
            // Cursor tickling her nose wakes her.
            if hypot(inp.cursor.x - headPoint.x, inp.cursor.y - headPoint.y) < 40 && now - lastCursorMove < 0.2 { wake() }
            return
        }

        let d = hypot(inp.cursor.x - headPoint.x, inp.cursor.y - headPoint.y)
        let speed = hypot(inp.cursorVel.dx, inp.cursorVel.dy)

        // Petting
        if reversals.count >= 3, motion == .ground {
            reversals.removeAll()
            setActivity(.petted, for: 2.6); goal = nil; chasing = false
            events.append(.petted)
            return
        }
        if activity == .petted { return }

        // Startle: something fast coming at her.
        if motion == .ground, d < 150, speed > 1900, now > startleCooldown {
            let toward = (inp.cursor.x - pos.x) * inp.cursorVel.dx < 0
            if toward {
                startleCooldown = now + 3
                facing = inp.cursor.x > pos.x ? 1 : -1
                if let k = support, let seg = world.segment(k, at: pos.x) {
                    let away = seg.clamp(pos.x - CGFloat(facing) * 70, inset: 10)
                    startJump(to: CGPoint(x: away, y: seg.y), platform: k); jH = 30
                }
                show(.exclaim, for: 0.9)
                chasing = false; chaseCooldown = now + 2
                return
            }
        }

        // The user is busy dragging something: don't chase, just watch (and ride, if it's her window).
        if inp.buttonDown {
            if chasing { chasing = false; goal = nil; chaseCooldown = now + 2 }
            if goal == nil && activity == .none && motion == .ground { facing = inp.cursor.x > pos.x ? 1 : -1 }
            return
        }

        // Crouch, then pounce on a resting cursor.
        if activity == .crouch {
            facing = inp.cursor.x > pos.x ? 1 : -1
            if now >= activityUntil {
                activity = .none
                pounceCooldown = now + 6
                events.append(.pounced)
                startJump(to: crouchTarget, platform: nil, pounce: true)
                chasing = false; chaseCooldown = now + 4
            }
            return
        }

        if motion == .hang {
            if now >= activityUntil && goal == nil && !chasing {
                if Double.random(in: 0...1, using: &rng) < 0.5 { startFall() } else { pickIdle(world) }
            }
        }

        if chasing {
            if now - lastCursorMove > 4 || d > 900 {
                chasing = false; chaseCooldown = now + 12
                goal = nil
                setActivity(.sit, for: Double.random(in: 2...5, using: &rng))
                return
            }
            if let (p, x) = world.target(near: inp.cursor, from: pos.x, gap: 35) { goal = (p.kind, x) }
            running = d > 260
            let dyc = inp.cursor.y - pos.y
            if motion == .ground, now - cursorRestStart > 0.7, now > pounceCooldown, abs(inp.cursor.x - pos.x) < 190, dyc > 15, dyc < 230 {
                crouchTarget = inp.cursor
                goal = nil
                setActivity(.crouch, for: 0.7)
            }
            return
        }
        if now > chaseCooldown, now - lastCursorMove < 0.8, d < (mood.fun < 35 ? 650 : mood.energy < 25 ? 250 : 420), d > 40, motion == .ground {
            chasing = true
            show(.exclaim, for: 0.6)
            return
        }

        // Watching the cursor when it's close.
        if goal == nil && activity == .none && d < 300 && motion == .ground {
            facing = inp.cursor.x > pos.x ? 1 : -1
        }

        if goal == nil && activity == .none && now >= nextIdleDecision { if !followMood(inp, world) { pickIdle(world) } }
    }

    /// Tired: off to bed for a nap. Lonely: go sit near you. Only sometimes, so she still has a life.
    private func followMood(_ inp: Inputs, _ world: World) -> Bool {
        guard Double.random(in: 0...1, using: &rng) < 0.35 else { return false }
        if mood.energy < 30 {
            goal = (.floor(homeScreen), homeX); running = false; napAfterArrival = true
        } else if mood.love < 35, inp.userIdle < 60, abs(inp.cursor.x - pos.x) > 160, let (p, x) = world.target(near: inp.cursor, from: pos.x, gap: 110), !p.isCeiling {
            goal = (p.kind, x); running = false
        } else { return false }
        nextIdleDecision = now + Double.random(in: 4...8, using: &rng)
        return true
    }

    private func pickIdle(_ world: World) {
        nextIdleDecision = now + Double.random(in: 2...6, using: &rng)
        let r = Double.random(in: 0...1, using: &rng)
        running = false
        let si = world.nearestScreen(to: pos)
        if r < 0.38 {
            // Wander somewhere: mostly window tops on this screen.
            let cands = world.platforms.filter { !$0.isCeiling && ($0.screen == si || r < 0.06) }
            if let p = cands.randomElement(using: &rng) {
                goal = (p.kind, p.clamp(CGFloat.random(in: p.x0...p.x1, using: &rng), inset: 20))
                running = mood.energy > 30 && Double.random(in: 0...1, using: &rng) < 0.2
            }
        } else if r < 0.46, let c = world.segment(.ceiling(si), near: pos.x) {
            goal = (c.kind, c.clamp(pos.x + CGFloat.random(in: -300...300, using: &rng), inset: 30))
        } else if r < 0.66 {
            setActivity(.sit, for: Double.random(in: 3...9, using: &rng))
        } else if r < 0.72 {
            setActivity(.stretch, for: 1.6)
        } else if r < 0.8 {
            setActivity(.look, for: 2.5)
            facing = -facing
        } else if r < 0.86 {
            show(.music, for: 3); setActivity(.sit, for: 3)
        } else if r < 0.93 {
            goal = (.floor(homeScreen), homeX)
            napAfterArrival = true
        } else {
            setActivity(.nap, for: Double.random(in: 15...40, using: &rng))
        }
    }

    private var napAfterArrival = false

    // MARK: Locomotion

    private func locomote(_ dt: Double, _ world: World) {
        moving = false
        guard let (gk, gx) = goal else { arrived = task == nil ? false : arrived; return }
        guard let k = support, let on = world.segment(k, at: pos.x, slack: 6) else { return }
        guard let target = world.segment(gk, near: gx) else { goal = nil; return }
        let tx = target.clamp(gx, inset: 4)
        guard let move = Navigator.plan(world, on: on, x: pos.x, goal: target, goalX: tx) else {
            noPath += dt
            if noPath > (task != nil || playDig ? 1.2 : 0.6) {
                noPath = 0
                if task != nil || playDig {
                    // Dig a shortcut: poof and appear there.
                    poofed = now
                    land(on: target, x: tx)
                    show(.dots, for: 0.6)
                } else { goal = nil }
            }
            return
        }
        noPath = 0
        switch move {
        case .arrive:
            arrived = true
            goal = nil
            if task == nil && !playing {
                if napAfterArrival { napAfterArrival = false; setActivity(.nap, for: Double.random(in: 20...45, using: &rng)) }
                else if motion == .hang { setActivity(.none, for: Double.random(in: 2...5, using: &rng)) }
                else { setActivity(.sit, for: Double.random(in: 2...6, using: &rng)); events.append(.strolled) }
            }
        case .walk(let x):
            let speed = motion == .hang ? Fox.hangSpeed : (running ? Fox.runSpeed : Fox.walkSpeed)
            let step = speed * CGFloat(dt)
            let dx = x - pos.x
            facing = dx >= 0 ? 1 : -1
            let mv = abs(dx) <= step ? dx : step * CGFloat(facing)
            pos.x += mv
            walkPhase += abs(mv) / (running ? 70 : 34)
            moving = true
            if activity != .none && activity != .waiting { activity = .none }
        case .jump(let p, _, let to):
            if p.isCeiling {
                startJump(to: CGPoint(x: to, y: p.y - Navigator.hangDrop), platform: p.kind, hang: true)
            } else {
                startJump(to: CGPoint(x: to, y: p.y), platform: p.kind)
            }
        case .climb(let p, let wallX, let side, let to):
            facing = side
            pos.x = wallX - CGFloat(side) * Navigator.climbOffset
            motion = .climb; support = nil
            cTarget = p.kind; cTo = to; cTopY = p.y
        case .drop:
            startFall()
        }
    }

    // MARK: Pose

    public var pose: Pose {
        let f10 = Int((now - activityStart) * 10)
        let t10 = Int(now * 10)
        var p = Pose(kind: .idle, frame: t10 % 600, facing: facing, emote: emote, coat: coat, outfit: outfit, prop: prop)
        switch motion {
        case .held: p.kind = .held; p.frame = t10 % 20
        case .jump:
            if jPounce { p.kind = jumpRising ? .jump : .fall; p.eyes = .wide }
            else { p.kind = jumpRising ? .jump : .fall }
        case .fall: p.kind = startledFall || vel.dy < -900 ? .startled : .fall
        case .climb: p.kind = .climb; p.frame = Int(walkPhase * 6) % 6
        case .hang: p.kind = moving ? .hangMove : .hang; p.frame = moving ? Int(walkPhase * 8) % 8 : t10 % 20
        case .ground:
            if moving {
                p.kind = running ? .run : .walk
                p.frame = Int(walkPhase * (running ? 6 : 8)) % (running ? 6 : 8)
            } else {
                switch activity {
                case .none, .look: p.kind = .idle
                case .sit, .emote: p.kind = .sit; p.frame = t10 % 600
                case .waiting: p.kind = .sit; p.frame = t10 % 600; if p.emote == .none { p.emote = .dots; p.frame = t10 % 40 }
                case .sleep, .nap: p.kind = .sleep; p.frame = t10 % 30; p.emote = .zzz
                case .stretch: p.kind = .stretch
                case .wave: p.kind = .wave; p.frame = f10 % 6
                case .petted: p.kind = .happy; p.frame = f10 % 60
                case .crouch: p.kind = .crouch; p.frame = f10 % 4
                case .startled: p.kind = .startled
                case .read: p.kind = .read; p.frame = t10 % 600
                case .bow: p.kind = .bow; p.frame = t10 % 600
                case .water: p.kind = .water; p.frame = f10 % 8
                case .dig: p.kind = .dig; p.frame = f10 % 6
                case .eat: p.kind = .eat; p.frame = f10 % 8
                }
            }
        }
        if p.emote != .none && p.emote != .zzz && p.kind != .sleep { p.frame = p.kind == .walk || p.kind == .run || p.kind == .climb || p.kind == .hangMove ? p.frame : t10 % 600 }
        return p
    }

    /// Short description for `fox status`.
    public var stateName: String {
        if motion != .ground { return motion.rawValue }
        if moving { return running ? "running" : "walking" }
        switch activity {
        case .none: return chasing || playing ? "playing" : "idle"
        default: return "\(activity)"
        }
    }
}
