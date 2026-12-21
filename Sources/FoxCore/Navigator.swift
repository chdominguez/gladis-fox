import CoreGraphics
import Foundation

public enum NavMove: Equatable, Sendable {
    case arrive
    case walk(CGFloat)
    case jump(Platform, from: CGFloat, to: CGFloat)
    /// Climb a window side. `wallX` is the wall, `side` is +1 when the wall is on her right.
    case climb(Platform, wallX: CGFloat, side: Int, to: CGFloat)
    /// Let go of the menu bar.
    case drop(CGFloat)
}

public enum Navigator {
    public static var maxUp: CGFloat = 170
    public static var maxDX: CGFloat = 280
    public static var maxDownDX: CGFloat = 380
    /// Distance from her feet to her grip when hanging.
    public static var hangDrop: CGFloat = 35 * 2.5
    /// From her anchor to the wall when climbing.
    public static var climbOffset: CGFloat = 8 * 2.5

    struct Edge { var from: CGFloat; var to: CGFloat; var cost: CGFloat; var move: NavMove }

    static func edge(_ world: World, _ a: Platform, _ b: Platform) -> Edge? {
        if a.kind == b.kind && a.x0 == b.x0 { return nil }
        let lo = max(a.x0, b.x0), hi = min(a.x1, b.x1)
        let overlap = hi - lo
        if a.isCeiling {
            guard !b.isCeiling, b.y < a.y, overlap > 30 else { return nil }
            let x = (lo + hi) / 2
            return Edge(from: x, to: x, cost: 40 + (a.y - b.y) * 0.3, move: .drop(x))
        }
        if b.isCeiling {
            let need = b.y - hangDrop - a.y
            guard need <= maxUp, need > -30, overlap > 40 else { return nil }
            let x = (lo + hi) / 2
            return Edge(from: x, to: x, cost: 80 + need, move: .jump(b, from: x, to: x))
        }
        let dy = b.y - a.y
        if dy > maxUp { return climbEdge(world, a, b) }
        if overlap > 40 {
            if abs(dy) < 2 { // same height and overlapping: practically one surface, hop over
                let x = (lo + hi) / 2
                return Edge(from: x, to: x, cost: 20, move: .jump(b, from: x, to: x))
            }
            // Jump straight up through it or down onto it, at the overlap end closest to a's middle.
            let x = min(max((a.x0 + a.x1) / 2, lo + 20), hi - 20)
            return Edge(from: x, to: x, cost: 40 + abs(dy) * 0.6, move: .jump(b, from: x, to: x))
        }
        let rightward = b.x0 >= a.x1 - 40
        let gap = rightward ? b.x0 - a.x1 : a.x0 - b.x1
        let limit = dy > 0 ? maxDX - dy * 0.5 : maxDownDX
        if gap > limit { return dy > 0 ? climbEdge(world, a, b) : nil }
        let from = rightward ? a.x1 - 10 : a.x0 + 10
        let to = rightward ? max(b.x0 + 16, min(b.x1 - 16, from + 30)) : min(b.x1 - 16, max(b.x0 + 16, from - 30))
        return Edge(from: from, to: to, cost: 40 + hypot(to - from, dy) * 1.1, move: .jump(b, from: from, to: to))
    }

    static func climbEdge(_ world: World, _ a: Platform, _ b: Platform) -> Edge? {
        guard case .window(let id) = b.kind, let w = world.window(id) else { return nil }
        let f = w.frame
        guard f.minY <= a.y + 12 else { return nil }  // the wall has to reach down to where she stands
        let dy = b.y - a.y
        // Left wall: she stands left of it, climbs with the wall on her right.
        if b.x0 <= f.minX + 10, a.contains(x: f.minX - climbOffset - 4), f.minX - climbOffset - 4 > a.x0 + 4 {
            let from = f.minX - climbOffset
            return Edge(from: from, to: b.clamp(f.minX + 24, inset: 10), cost: 80 + dy * 1.4, move: .climb(b, wallX: f.minX, side: 1, to: b.clamp(f.minX + 24, inset: 10)))
        }
        if b.x1 >= f.maxX - 10, a.contains(x: f.maxX + climbOffset + 4), f.maxX + climbOffset + 4 < a.x1 - 4 {
            let from = f.maxX + climbOffset
            return Edge(from: from, to: b.clamp(f.maxX - 24, inset: 10), cost: 80 + dy * 1.4, move: .climb(b, wallX: f.maxX, side: -1, to: b.clamp(f.maxX - 24, inset: 10)))
        }
        return nil
    }

    /// The next thing to do to get from (on, x) to (goal, goalX). nil when there is no way.
    public static func plan(_ world: World, on: Platform, x: CGFloat, goal: Platform, goalX: CGFloat) -> NavMove? {
        if on.kind == goal.kind && on.x0 == goal.x0 {
            return abs(x - goalX) < 4 ? .arrive : .walk(goalX)
        }
        let ps = world.platforms
        guard let start = ps.firstIndex(where: { $0.kind == on.kind && $0.x0 == on.x0 }),
              let end = ps.firstIndex(where: { $0.kind == goal.kind && $0.x0 == goal.x0 }) else { return nil }
        var dist = [CGFloat](repeating: .infinity, count: ps.count)
        var arrX = [CGFloat](repeating: 0, count: ps.count)
        var prev = [(Int, Edge)?](repeating: nil, count: ps.count)
        var done = [Bool](repeating: false, count: ps.count)
        dist[start] = 0; arrX[start] = x
        while true {
            var u = -1, best = CGFloat.infinity
            for i in ps.indices where !done[i] && dist[i] < best { best = dist[i]; u = i }
            if u < 0 { return nil }
            if u == end { break }
            done[u] = true
            for v in ps.indices where !done[v] && v != u {
                guard let e = edge(world, ps[u], ps[v]) else { continue }
                let c = dist[u] + abs(arrX[u] - e.from) + e.cost
                if c < dist[v] { dist[v] = c; arrX[v] = e.to; prev[v] = (u, e) }
            }
        }
        var node = end
        var first: Edge?
        while let (p, e) = prev[node] {
            first = e
            if p == start { break }
            node = p
        }
        guard let e = first else { return nil }
        if abs(x - e.from) > 4 {
            if on.isCeiling { return .walk(e.from) }
            return .walk(e.from)
        }
        return e.move
    }
}
