import CoreGraphics
import Foundation

/// Gives idle foxes something to do in the garden: water, harvest, eat, shoo the crow. It steers them the way
/// `Duo` does (through `playing` and `playGoal`) and lets go at once when anything more important comes up:
/// an errand, a game, being picked up, or bedtime.
///
/// Call `update` every frame, after `Duo.update` and before ticking the foxes.
public final class Keeper {
    public enum Chore: Hashable, Sendable { case water(Int), harvest(Int), shoo, eat }

    final class Job {
        let fox: Fox, chore: Chore
        var step = 0, stepT: Double
        let start: Double
        init(_ f: Fox, _ c: Chore, _ now: Double) { fox = f; chore = c; stepT = now; start = now }
    }

    /// Work waiting in the garden, most urgent first (asked when a fox is free).
    public var todo: () -> [Chore] = { [] }
    public var isHungry: (Fox) -> Bool = { _ in false }
    /// Global x of a chore (a bed's middle, the crow), nil when it no longer makes sense.
    public var place: (Chore) -> CGFloat? = { _ in nil }
    /// She did it. For a harvest or a meal, returns what she got, to carry or munch.
    public var perform: (Chore, Fox) -> Good? = { _, _ in nil }
    public var homeScreen = 0

    private var jobs: [Job] = []
    private var restUntil: [ObjectIdentifier: Double] = [:]
    private var rng = SystemRandomNumberGenerator()

    public init() {}

    public func chore(of f: Fox) -> Chore? { jobs.first { $0.fox === f }?.chore }

    public func update(_ inp: Inputs, world: World, foxes: [Fox], duo: Duo?) {
        let now = inp.now
        for j in jobs {
            let f = j.fox
            let led = duo.map { d in d.game != nil || (d.tagAlong && f === d.b) } ?? false
            if led || !foxes.contains(where: { $0 === f }) || f.task != nil || f.motion == .held || f.wantsSleep(inp) || now - j.start > 45 {
                drop(j, now, stillLed: led)
            } else { step(j, now, world) }
        }
        guard duo?.game == nil else { return }
        for f in foxes where f.isIdle && !f.wantsSleep(inp) && !jobs.contains(where: { $0.fox === f }) {
            let taken = Set(jobs.map(\.chore))
            let rested = now >= restUntil[ObjectIdentifier(f), default: 0]
            var next = todo().first { !taken.contains($0) && (rested || $0 == .shoo) }
            if next != .shoo, rested, isHungry(f) { next = .eat }
            guard let c = next else { continue }
            f.playing = true; f.playDig = true
            if case .water = c { f.hold(.can) }
            jobs.append(Job(f, c, now))
        }
    }

    public func stopAll(now: Double) { for j in jobs { drop(j, now, stillLed: false) } }

    private func drop(_ j: Job, _ now: Double, stillLed: Bool) {
        jobs.removeAll { $0 === j }
        let f = j.fox
        f.hold(.none)
        f.playDig = false
        if [.water, .dig, .eat].contains(f.activity) { f.setActivity(.none, for: 0) }
        if !stillLed { f.playing = false }  // the Duo owns `playing` when it has taken over
        restUntil[ObjectIdentifier(f)] = now + Double.random(in: 4...10, using: &rng)
    }

    private func go(_ f: Fox, _ x: CGFloat, _ world: World, run: Bool? = nil) -> Bool {
        let k = PlatformKind.floor(homeScreen)
        guard let seg = world.segment(k, near: x) else { return false }
        let gx = seg.clamp(x, inset: 10)
        if f.motion == .ground, f.support == k, abs(f.pos.x - gx) < 6 { f.playGoal = nil; return true }
        f.playGoal = (k, gx)
        f.playRun = run ?? (abs(f.pos.x - gx) > 350)
        return false
    }

    private func step(_ j: Job, _ now: Double, _ world: World) {
        let f = j.fox
        func next() { j.step += 1; j.stepT = now }
        let t = now - j.stepT
        switch (j.chore, j.step) {
        case (.eat, 0):
            if go(f, f.homeX, world) {
                f.hold(.good(perform(.eat, f) ?? .strawberry))  // nothing in the pantry: wild berries
                f.setActivity(.eat, for: 3.2); next()
            }
        case (.eat, _):
            if t > 3.2 { f.show(.heart, for: 1.2); drop(j, now, stillLed: false) }
        case (.shoo, 0):
            guard let x = place(.shoo) else { drop(j, now, stillLed: false); return }
            if go(f, x, world, run: true) || (f.support == .floor(homeScreen) && abs(f.pos.x - x) < 60) {
                f.playGoal = nil
                f.face(toward: x); f.show(.exclaim, for: 0.8)
                f.leap(to: f.pos.x, height: 26)
                _ = perform(.shoo, f); next()
            }
        case (.shoo, _):
            if t > 1.2 { drop(j, now, stillLed: false) }
        case (.water, 0), (.harvest, 0):
            guard let x = place(j.chore) else { drop(j, now, stillLed: false); return }
            // Stand to the side of the bed so the can (or her paws) are over it.
            let reach: CGFloat
            if case .water = j.chore { reach = 38 } else { reach = 28 }
            if go(f, x + (f.pos.x < x ? -reach : reach), world) {
                f.face(toward: x)
                if case .water = j.chore { f.setActivity(.water, for: 2.4) } else { f.setActivity(.dig, for: 1.8) }
                next()
            }
        case (.water, _):
            if t > 2.2 { _ = perform(j.chore, f); drop(j, now, stillLed: false) }
        case (.harvest, 1):
            if t > 1.8 {
                guard let g = perform(j.chore, f) else { drop(j, now, stillLed: false); return }
                f.hold(.good(g)); f.show(.music, for: 1.5); next()
            }
        case (.harvest, _):
            // It's already in the pantry; carrying it home is for show.
            if go(f, f.homeX, world, run: false) { f.show(.heart, for: 1.2); drop(j, now, stillLed: false) }
        }
    }
}

/// The crow and the butterfly: when they come, where they are, when they go.
public struct Visitors: Sendable {
    public enum CrowPhase: Equatable, Sendable { case away, arriving, perched, leaving }
    public private(set) var crow: CrowPhase = .away
    public private(set) var plot = 0
    public private(set) var butterflyUntil = 0.0
    private var crowT = 0.0, nextCrow: Double?, nextButterfly: Double?
    private var shooed = false
    public static let flight = 1.6, stay = 40.0

    public init() {}

    /// Call about once a frame. `plots` are beds worth sitting on. Returns true when the crow leaves
    /// unbothered, dropping a feather.
    public mutating func update(now: Double, plots: [Int], calm: Bool, day: Bool, scarecrow: Bool) -> Bool {
        let gap = (scarecrow ? 5400.0...10800 : 1500.0...3600)
        if nextCrow == nil { nextCrow = now + .random(in: gap) / 2 }
        if nextButterfly == nil { nextButterfly = now + .random(in: 60...300) }
        if now > nextButterfly! {
            nextButterfly = now + .random(in: 400...1200)
            if day && !plots.isEmpty { butterflyUntil = now + 45 }
        }
        let t = now - crowT
        switch crow {
        case .away:
            if now > nextCrow! {
                nextCrow = now + .random(in: gap)
                if day, !calm, let p = plots.randomElement() { plot = p; crow = .arriving; crowT = now; shooed = false }
            }
        case .arriving: if t > Self.flight { crow = .perched; crowT = now }
        case .perched: if t > Self.stay { crow = .leaving; crowT = now }
        case .leaving: if t > Self.flight { crow = .away; return !shooed }
        }
        return false
    }

    public mutating func shoo(now: Double) {
        guard crow == .perched || crow == .arriving else { return }
        crow = .leaving; crowT = now; shooed = true
    }
    /// Bring the crow or butterfly right now (development).
    public mutating func summon() { nextCrow = 0; nextButterfly = 0 }

    public func crowFlyer(now: Double, bedX: Int, width: Int) -> GardenScene.Flyer? {
        let u = min(1, max(0, (now - crowT) / Self.flight)), wing = Int(now * 8), y0 = 16
        switch crow {
        case .away: return nil
        case .arriving: return .init(x: width - Int(Double(width - bedX + 5) * u), y: y0 + Int(28 * (1 - u)), wing: wing, facing: -1, perched: false)
        case .perched: return .init(x: bedX - 5, y: y0, wing: Int(now * 5) % 16, facing: -1, perched: true)
        case .leaving: return .init(x: bedX - 5 + Int(Double(width - bedX + 5) * u), y: y0 + Int(32 * u), wing: wing, facing: 1, perched: false)
        }
    }
    public func butterfly(now: Double, width: Int) -> GardenScene.Flyer? {
        guard now < butterflyUntil else { return nil }
        let x = Double(width) * (0.5 + 0.38 * sin(now * 0.35)), y = 30 + 7 * sin(now * 1.7) + 3 * sin(now * 3.1)
        return .init(x: Int(x), y: Int(y), wing: Int(now * 5), facing: 1, perched: false)
    }
}
