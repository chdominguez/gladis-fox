import CoreGraphics
import Foundation

// Everything is in Cocoa global coordinates: origin at the bottom-left of the main screen, y up.

public enum PlatformKind: Hashable, Sendable, CustomStringConvertible {
    case window(UInt32)
    case floor(Int)      // screen index: the Dock top / screen bottom
    case ceiling(Int)    // screen index: underside of the menu bar, she hangs from it
    case dock(Int)       // screen index: top of the Dock, only while it is showing
    public var description: String {
        switch self {
        case .window(let id): "window \(id)"
        case .floor(let i): "floor \(i)"
        case .ceiling(let i): "menu bar \(i)"
        case .dock(let i): "dock \(i)"
        }
    }
}

public struct Platform: Equatable, Sendable {
    public var kind: PlatformKind
    public var x0: CGFloat, x1: CGFloat, y: CGFloat
    public var screen: Int
    public init(kind: PlatformKind, x0: CGFloat, x1: CGFloat, y: CGFloat, screen: Int) {
        self.kind = kind; self.x0 = x0; self.x1 = x1; self.y = y; self.screen = screen
    }
    public var isCeiling: Bool { if case .ceiling = kind { true } else { false } }
    public var width: CGFloat { x1 - x0 }
    public func contains(x: CGFloat, slack: CGFloat = 0) -> Bool { x >= x0 - slack && x <= x1 + slack }
    public func clamp(_ x: CGFloat, inset: CGFloat = 0) -> CGFloat {
        let i = min(inset, width / 2)
        return min(max(x, x0 + i), x1 - i)
    }
}

public struct WindowInfo: Equatable, Sendable {
    public var id: UInt32, frame: CGRect, owner: String, pid: Int32
    public init(id: UInt32, frame: CGRect, owner: String, pid: Int32 = 0) { self.id = id; self.frame = frame; self.owner = owner; self.pid = pid }
}

public struct ScreenInfo: Equatable, Sendable {
    public var frame: CGRect, visible: CGRect
    /// Horizontal extent of the Dock when it is showing at the bottom of this screen.
    public var dock: ClosedRange<CGFloat>?
    public init(frame: CGRect, visible: CGRect, dock: ClosedRange<CGFloat>? = nil) { self.frame = frame; self.visible = visible; self.dock = dock }
    /// Top of the Dock (the usable area's bottom edge).
    public var dockTop: CGFloat { visible.minY }
    /// Bottom of the menu bar (top of the usable area).
    public var menuBarBottom: CGFloat { visible.maxY }
    public var hasMenuBar: Bool { frame.maxY - visible.maxY > 10 }
}

public struct World: Sendable {
    public var screens: [ScreenInfo]
    /// Front to back.
    public var windows: [WindowInfo]
    public var platforms: [Platform]

    public static let minWindowWidth: CGFloat = 140
    public static let minSegment: CGFloat = 40
    /// Headroom she needs under the menu bar to stand on a window top.
    public static let headroom: CGFloat = 60

    public init(screens: [ScreenInfo], windows: [WindowInfo]) {
        self.screens = screens
        self.windows = windows
        self.platforms = World.build(screens: screens, windows: windows)
    }

    static func build(screens: [ScreenInfo], windows: [WindowInfo]) -> [Platform] {
        var out: [Platform] = []
        for (i, s) in screens.enumerated() {
            // The floor is the real bottom of the screen. Windows can reach it whenever the Dock is
            // hidden, so the Dock is its own platform, and only where it actually is.
            if let d = s.dock, s.dockTop > s.frame.minY + 8 {
                let a = max(d.lowerBound, s.frame.minX), b = min(d.upperBound, s.frame.maxX)
                out.append(Platform(kind: .dock(i), x0: a, x1: b, y: s.dockTop, screen: i))
                if a - s.frame.minX >= minSegment { out.append(Platform(kind: .floor(i), x0: s.frame.minX, x1: a, y: s.frame.minY, screen: i)) }
                if s.frame.maxX - b >= minSegment { out.append(Platform(kind: .floor(i), x0: b, x1: s.frame.maxX, y: s.frame.minY, screen: i)) }
            } else {
                out.append(Platform(kind: .floor(i), x0: s.frame.minX, x1: s.frame.maxX, y: s.frame.minY, screen: i))
            }
            if s.hasMenuBar {
                out.append(Platform(kind: .ceiling(i), x0: s.frame.minX + 4, x1: s.frame.maxX - 4, y: s.menuBarBottom, screen: i))
            }
        }
        for (idx, w) in windows.enumerated() {
            let f = w.frame
            guard f.width >= minWindowWidth, f.height >= 60 else { continue }
            let y = f.maxY
            // Rounded corners: keep her off the very ends.
            var segs: [(CGFloat, CGFloat, Int)] = []
            for (si, s) in screens.enumerated() where y > s.frame.minY + 20 && y <= s.visible.maxY - headroom {
                let a = max(f.minX + 6, s.frame.minX), b = min(f.maxX - 6, s.frame.maxX)
                if b > a { segs.append((a, b, si)) }
            }
            // Windows in front hide the part of this edge they cover.
            for front in windows[..<idx] {
                let g = front.frame
                guard g.minY <= y + 2, g.maxY >= y - 2 else { continue }
                segs = segs.flatMap { seg -> [(CGFloat, CGFloat, Int)] in
                    let (a, b, si) = seg
                    if g.maxX <= a || g.minX >= b { return [seg] }
                    var r: [(CGFloat, CGFloat, Int)] = []
                    if g.minX > a { r.append((a, g.minX, si)) }
                    if g.maxX < b { r.append((g.maxX, b, si)) }
                    return r
                }
            }
            for (a, b, si) in segs where b - a >= minSegment {
                out.append(Platform(kind: .window(w.id), x0: a, x1: b, y: y, screen: si))
            }
        }
        return out
    }

    public func segments(_ kind: PlatformKind) -> [Platform] { platforms.filter { $0.kind == kind } }

    /// The segment of `kind` that contains x, or the nearest one.
    public func segment(_ kind: PlatformKind, near x: CGFloat, slack: CGFloat = 3) -> Platform? {
        let segs = segments(kind)
        if let s = segs.first(where: { $0.contains(x: x, slack: slack) }) { return s }
        return segs.min { dist($0, x) < dist($1, x) }
    }

    /// Like `segment` but only when x is actually on it.
    public func segment(_ kind: PlatformKind, at x: CGFloat, slack: CGFloat = 3) -> Platform? {
        segments(kind).first { $0.contains(x: x, slack: slack) }
    }

    func dist(_ p: Platform, _ x: CGFloat) -> CGFloat { x < p.x0 ? p.x0 - x : (x > p.x1 ? x - p.x1 : 0) }

    public func window(_ id: UInt32) -> WindowInfo? { windows.first { $0.id == id } }

    public func screenIndex(at p: CGPoint) -> Int? {
        if let i = screens.firstIndex(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(p) }) { return i }
        return nil
    }

    public func nearestScreen(to p: CGPoint) -> Int {
        if let i = screenIndex(at: p) { return i }
        var best = 0, bd = CGFloat.infinity
        for (i, s) in screens.enumerated() {
            let dx = max(s.frame.minX - p.x, 0, p.x - s.frame.maxX), dy = max(s.frame.minY - p.y, 0, p.y - s.frame.maxY)
            let d = dx * dx + dy * dy
            if d < bd { bd = d; best = i }
        }
        return best
    }

    /// The highest standable platform under a point (what she would land on falling from there).
    public func support(below p: CGPoint, slack: CGFloat = 1) -> Platform? {
        platforms.filter { !$0.isCeiling && $0.contains(x: p.x) && $0.y <= p.y + slack }.max { $0.y < $1.y }
    }

    /// Where she should go to be next to a point (e.g. the cursor).
    public func target(near p: CGPoint, from foxX: CGFloat, gap: CGFloat = 50) -> (Platform, CGFloat)? {
        let si = nearestScreen(to: p)
        let s = screens.isEmpty ? nil : screens[si]
        if let s, p.y > s.menuBarBottom - 4, let c = segment(.ceiling(si), near: p.x) {
            return (c, c.clamp(p.x + (foxX < p.x ? -gap : gap), inset: 20))
        }
        let plat = support(below: p) ?? segments(.floor(si)).first
        guard let plat else { return nil }
        let x = p.x + (foxX < p.x ? -gap : gap)
        return (plat, plat.clamp(x, inset: 20))
    }

    public var lowestFloor: CGFloat { screens.map(\.frame.minY).min() ?? 0 }
}
