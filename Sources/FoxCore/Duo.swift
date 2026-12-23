import CoreGraphics
import Foundation

/// Two foxes living together. Every so often, when both are free, they play: they greet with a nose boop,
/// play tag across your windows, leapfrog, sit and "chat" in emotes, go for a walk, or nap side by side in the
/// den. When the first fox (`a`, Kit) runs an errand for Gladis, the second (`b`) tags along and sits beside her.
///
/// Call `update` every frame, before ticking the foxes.
public final class Duo {
    public enum Game: String, CaseIterable, Sendable { case greet, chase, leapfrog, chat, walk, nap }

    public let a: Fox, b: Fox
    public private(set) var game: Game?
    /// Start games on their own when both are idle.
    public var spontaneous = true
    /// Bored foxes don't wait as long between games.
    public var eager = false
    /// Called when a game is played to the end (not when it's cut short).
    public var onFinish: ((Game) -> Void)?
    /// Gap between them when they meet (nose to nose while sitting).
    public static let meetGap: CGFloat = 62

    public private(set) var tagAlong = false
    private var step = 0
    private var stepT = 0.0, gameT = 0.0
    private var now = 0.0
    private var nextGameAt: Double?
    private var lastGreet = -1e9
    private var count = 0, rounds = 0
    /// Who leads (moves, runs, leaps, speaks) in the current step.
    private var lead: Fox
    private var dest: (PlatformKind, CGFloat)?
    private var holdUntil = 0.0
    private var napLength = 0.0
    private var requested: Game?
    private var rng = SystemRandomNumberGenerator()

    public init(_ a: Fox, _ b: Fox) {
        self.a = a; self.b = b; lead = b
    }

    /// Ask for a game (it starts on the next frame if both are free). `nil` = pick one.
    public func play(_ g: Game?) { requested = g ?? Game.allCases.randomElement(using: &rng) }

    public func stop() { if game != nil { end() }; if tagAlong { tagAlong = false; b.playing = false } }

    private func other(_ f: Fox) -> Fox { f === a ? b : a }

    // MARK: Frame

    public func update(_ inp: Inputs, world: World) {
        now = inp.now
        if nextGameAt == nil { nextGameAt = now + Double.random(in: 20...40, using: &rng) }
        func free(_ f: Fox) -> Bool { f.task == nil && f.motion != .held && !f.wantsSleep(inp) }
        // Asleep in the den at the same time: curl up nose to nose.
        if game == nil, a.atHome, b.atHome, a.activity == .sleep || a.activity == .nap, b.activity == .sleep || b.activity == .nap {
            a.face(toward: b.pos.x); b.face(toward: a.pos.x)
        }

        // Errands: Kit goes, her friend comes along.
        if a.task != nil {
            if game != nil { end() }
            if b.motion == .held || b.task != nil { if tagAlong { tagAlong = false; b.playing = false }; return }
            tagAlongTick(world)
            return
        } else if tagAlong {
            tagAlong = false
            b.playing = false
            if b.motion == .ground && !b.isMoving { b.setActivity(.sit, for: 3) }
        }

        if let g = game {
            if !free(a) || !free(b) || now - gameT > 80 { end(); return }
            tick(g, world)
            return
        }
        if let r = requested {
            requested = nil
            if free(a) && free(b) { begin(r) }
            return
        }
        guard spontaneous, free(a), free(b) else { return }
        if a.isIdle && b.isIdle && world.nearestScreen(to: a.pos) == world.nearestScreen(to: b.pos) {
            // Bumping into each other: say hi.
            if a.support == b.support, abs(a.pos.x - b.pos.x) < 180, now - lastGreet > 150 { begin(.greet); return }
            if now >= nextGameAt! { begin(pick()); return }
        } else if now >= nextGameAt! {
            nextGameAt = now + Double.random(in: 6...12, using: &rng)
        }
        makeRoom(world)
    }

    private func pick() -> Game {
        let r = Double.random(in: 0...1, using: &rng)
        switch r {
        case ..<0.24: return .chase
        case ..<0.44: return .leapfrog
        case ..<0.62: return .chat
        case ..<0.80: return .walk
        case ..<0.92: return .greet
        default: return .nap
        }
    }

    private func begin(_ g: Game) {
        game = g; gameT = now; step = 0; stepT = now; count = 0
        a.playing = true; b.playing = true
        a.letGo(); b.letGo()
        lead = Bool.random(using: &rng) ? a : b
        switch g {
        case .chase: rounds = Int.random(in: 3...5, using: &rng)
        case .leapfrog: rounds = Int.random(in: 3...6, using: &rng)
        case .chat: rounds = Int.random(in: 4...7, using: &rng)
        case .walk: rounds = Int.random(in: 2...3, using: &rng)
        case .greet, .nap: rounds = 1
        }
    }

    private func end(settle: Bool = true, done: Bool = false) {
        if done, let game { onFinish?(game) }
        if game == .greet || game == .chat { lastGreet = now }
        game = nil
        for f in [a, b] {
            f.playing = false
            if settle, f.motion == .ground, f.activity == .none || f.activity == .bow { f.setActivity(.sit, for: Double.random(in: 2...4, using: &rng)) }
        }
        nextGameAt = now + Double.random(in: eager ? 20...50 : 45...120, using: &rng)
    }

    private func next(_ s: Int? = nil) { step = s ?? step + 1; stepT = now }
    private var inStep: Double { now - stepT }

    // MARK: Games

    private func tick(_ g: Game, _ world: World) {
        switch g {
        case .greet:
            switch step {
            case 0:
                if meet(world, gap: Duo.meetGap) { both { $0.setActivity(.petted, for: 2.6) }; next() }
                else if inStep > 25 { end() }
            default:
                if inStep > 2.6 { end(done: true) }
            }

        case .chat:
            switch step {
            case 0:
                if meet(world, gap: Duo.meetGap) { both { $0.setActivity(.sit, for: 40) }; holdUntil = now + 0.6; next() }
                else if inStep > 25 { end() }
            case 1:
                guard now >= holdUntil else { return }
                if count >= rounds { both { $0.setActivity(.petted, for: 2.6) }; next(); return }
                let e: [Emote] = [.music, .question, .exclaim, .heart, .dots, .music]
                lead.show(e.randomElement(using: &rng)!, for: 1.4)
                lead.face(toward: other(lead).pos.x)
                lead = other(lead)
                count += 1
                holdUntil = now + Double.random(in: 1.5...2.1, using: &rng)
            default:
                if inStep > 2.6 { end(done: true) }
            }

        case .leapfrog:
            switch step {
            case 0:
                if meet(world, gap: 70) { both { $0.setActivity(.bow, for: 1.3) }; holdUntil = now + 1.3; next() }
                else if inStep > 25 { end() }
            case 1:  // the leader jumps over the other, who ducks
                guard now >= holdUntil else { return }
                let o = other(lead)
                let dir: CGFloat = o.pos.x >= lead.pos.x ? 1 : -1
                lead.leap(to: o.pos.x + dir * 70, height: 54)
                o.setActivity(.crouch, for: 0.7)
                next()
            case 2:  // landed: turn around, swap
                guard !lead.isJumping || inStep > 2 else { return }
                guard lead.motion == .ground else { if inStep > 3 { end() }; return }
                both { $0.face(toward: self.other($0).pos.x) }
                count += 1
                if count >= rounds { both { $0.setActivity(.petted, for: 2.6) }; next(3); return }
                lead = other(lead)
                lead.setActivity(.bow, for: 0.7)
                holdUntil = now + 0.7
                next(1)
            default:
                if inStep > 2.6 { end(done: true) }
            }

        case .chase:
            let runner = lead, chaser = other(lead)
            switch step {
            case 0:  // runner dashes off, chaser bows ("I'm gonna get you")
                dest = farSpot(runner, awayFrom: chaser, world)
                runner.playGoal = dest; runner.playRun = true
                runner.show(.exclaim, for: 0.8)
                chaser.playGoal = nil
                chaser.face(toward: runner.pos.x)
                chaser.setActivity(.bow, for: 0.9)
                holdUntil = 0
                next()
            case 1:
                if inStep < 0.9 { return }
                // Chaser follows the runner wherever she lands.
                if runner.motion == .ground, let k = runner.support { chaser.playGoal = (k, runner.pos.x); chaser.playRun = true }
                // Runner reached her spot: glance back, then dash again.
                if let d = dest, at(runner, d) {
                    runner.playGoal = nil
                    runner.face(toward: chaser.pos.x)
                    if holdUntil == 0 { holdUntil = now + 0.9; runner.setActivity(.bow, for: 0.9) }
                    else if now >= holdUntil { holdUntil = 0; dest = farSpot(runner, awayFrom: chaser, world); runner.playGoal = dest }
                }
                // Tag!
                if runner.motion != .jump, chaser.motion != .jump, hypot(runner.pos.x - chaser.pos.x, runner.pos.y - chaser.pos.y) < 46 {
                    runner.show(.exclaim, for: 0.9)
                    chaser.playGoal = nil; runner.playGoal = nil
                    chaser.leap(to: chaser.pos.x, height: 24)
                    count += 1
                    if count >= rounds { both { $0.setActivity(.petted, for: 2.6) }; next(3); return }
                    lead = chaser  // roles swap: the one who tagged now runs
                    next(2)
                } else if inStep > 22 { end() }
            case 2:
                if inStep > 0.5 { next(0) }
            default:
                if inStep > 2.6 { end(done: true) }
            }

        case .walk:
            let leader = lead, follower = other(lead)
            switch step {
            case 0:
                dest = farSpot(leader, awayFrom: leader, world, minDist: 180)
                guard dest != nil else { end(); return }
                leader.playGoal = dest; leader.playRun = false
                next()
            case 1:
                if leader.motion == .ground, let k = leader.support, let seg = world.segment(k, at: leader.pos.x, slack: 6) {
                    let dir: CGFloat = (dest.map { $0.1 } ?? leader.pos.x) >= leader.pos.x ? 1 : -1
                    let fx = seg.clamp(leader.pos.x - dir * 64, inset: 10)
                    follower.playGoal = (k, fx)
                    follower.playRun = abs(follower.pos.x - fx) > 170 || follower.support != k
                }
                if let d = dest, at(leader, d) {
                    leader.playGoal = nil
                    if (follower.playGoal.map { at(follower, $0) } ?? false) || inStep > 25 {
                        follower.playGoal = nil
                        let look = leader.pos.x + (leader.pos.x >= follower.pos.x ? 100 : -100)
                        both { $0.face(toward: look); $0.setActivity(.sit, for: 4) }
                        if Bool.random(using: &rng) { follower.show(.music, for: 2.5) }
                        next()
                    }
                } else if inStep > 30 { end() }
            default:
                if inStep > 3.5 {
                    count += 1
                    if count >= rounds { end(done: true) } else { next(0) }
                }
            }

        case .nap:
            switch step {
            case 0:
                for f in [a, b] {
                    f.playGoal = (.floor(f.homeScreen), f.homeX)
                    f.playRun = abs(f.pos.x - f.homeX) > 400
                }
                if at(a, a.playGoal!) && at(b, b.playGoal!) {
                    a.playGoal = nil; b.playGoal = nil
                    a.face(toward: b.pos.x); b.face(toward: a.pos.x)
                    napLength = Double.random(in: 40...90, using: &rng)
                    both { $0.setActivity(.nap, for: self.napLength + 5) }
                    next()
                } else if inStep > 35 { end() }
            default:
                // Wake together: when one is woken (or the nap is over), the other stretches too.
                if a.activity != .nap || b.activity != .nap || inStep > napLength {
                    both { $0.setActivity(.stretch, for: 1.4) }
                    end(settle: false, done: true)
                }
            }
        }
    }

    private func both(_ f: (Fox) -> Void) { f(a); f(b) }

    // MARK: Helpers

    /// `lead` walks over to stand `gap` away from the other, then they face each other.
    private func meet(_ world: World, gap: CGFloat) -> Bool {
        let m = lead, s = other(lead)
        s.playGoal = nil
        guard let g = spot(m, beside: s, gap: gap, world) else { return false }
        m.playGoal = g
        m.playRun = abs(m.pos.x - g.1) > 240 || m.support != g.0
        if abs(m.pos.x - s.pos.x) < 400 { s.face(toward: m.pos.x) }
        if at(m, g) {
            m.playGoal = nil
            m.face(toward: s.pos.x); s.face(toward: m.pos.x)
            return true
        }
        return false
    }

    /// A spot `gap` away from `s` on her platform, on `m`'s side if there's room.
    private func spot(_ m: Fox, beside s: Fox, gap: CGFloat, _ world: World) -> (PlatformKind, CGFloat)? {
        guard s.motion == .ground, let k = s.support, let seg = world.segment(k, at: s.pos.x, slack: 6) else { return nil }
        let pref: CGFloat = m.pos.x < s.pos.x ? -1 : 1
        for side in [pref, -pref] {
            let x = s.pos.x + side * gap
            if x >= seg.x0 + 10 && x <= seg.x1 - 10 { return (k, x) }
        }
        return (k, seg.clamp(s.pos.x + pref * gap, inset: 10))
    }

    private func at(_ f: Fox, _ g: (PlatformKind, CGFloat)) -> Bool {
        f.motion == .ground && f.support == g.0 && abs(f.pos.x - g.1) < 6
    }

    /// Somewhere on her screen, well away from the other fox.
    private func farSpot(_ f: Fox, awayFrom o: Fox, _ world: World, minDist: CGFloat = 260) -> (PlatformKind, CGFloat)? {
        let si = world.nearestScreen(to: f.pos)
        let cands = world.platforms.filter { !$0.isCeiling && $0.screen == si && $0.width > 80 }
        guard !cands.isEmpty else { return nil }
        var best: (PlatformKind, CGFloat)?, bestD: CGFloat = -1
        for _ in 0..<16 {
            let p = cands.randomElement(using: &rng)!
            let x = p.clamp(CGFloat.random(in: p.x0...p.x1, using: &rng), inset: 24)
            let d = hypot(x - o.pos.x, (p.y - o.pos.y) * 0.5)
            if d >= minDist && d < 1100 { return (p.kind, x) }
            if d > bestD { bestD = d; best = (p.kind, x) }
        }
        return best
    }

    /// While Kit is on an errand, her friend trots along and sits next to her.
    private func tagAlongTick(_ world: World) {
        if !tagAlong {
            tagAlong = true
            b.playing = true
            b.letGo()
            if b.activity == .sleep || b.activity == .nap { b.setActivity(.stretch, for: 0.8) }
            b.show(.exclaim, for: 0.8)
        }
        guard let g = spot(b, beside: a, gap: 80, world) else { return }
        if at(b, g) {
            b.playGoal = nil
            b.face(toward: a.pos.x)
            if b.activity == .none { b.setActivity(.sit, for: 3) }
        } else {
            b.playGoal = g
            b.playRun = abs(b.pos.x - g.1) > 150 || b.support != g.0
        }
    }

    /// Two idle foxes standing on top of each other: one steps aside.
    private func makeRoom(_ world: World) {
        guard a.isIdle, b.isIdle, a.support == b.support, abs(a.pos.x - b.pos.x) < 34,
              let k = b.support, let seg = world.segment(k, at: b.pos.x, slack: 6) else { return }
        let dir: CGFloat = b.pos.x <= a.pos.x ? -1 : 1
        var x = seg.clamp(b.pos.x + dir * 70, inset: 10)
        if abs(x - a.pos.x) < 34 { x = seg.clamp(a.pos.x - dir * 70, inset: 10) }
        b.stroll(to: k, x: x)
    }
}
