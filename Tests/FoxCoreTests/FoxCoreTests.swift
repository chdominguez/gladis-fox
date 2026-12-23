import CoreGraphics
import XCTest
@testable import FoxCore

final class WorldTests: XCTestCase {
    let screen = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visible: CGRect(x: 0, y: 70, width: 1440, height: 800))

    func testFloorAndMenuBar() {
        let w = World(screens: [screen], windows: [])
        XCTAssertEqual(w.segments(.floor(0)).first?.y, 0)
        XCTAssertEqual(w.segments(.ceiling(0)).first?.y, 870)
    }

    func testDockIsOnlyWhereTheDockIs() {
        var s = screen
        s.dock = 400...1040
        let w = World(screens: [s], windows: [])
        XCTAssertEqual(w.segments(.dock(0)).map(\.y), [70])
        XCTAssertEqual(w.segments(.floor(0)).map(\.x1).sorted(), [400, 1440])
        XCTAssertEqual(w.support(below: CGPoint(x: 100, y: 60))?.kind, .floor(0))
        XCTAssertEqual(w.support(below: CGPoint(x: 700, y: 200))?.kind, .dock(0))
        // Dock hidden: one floor at the very bottom.
        XCTAssertEqual(World(screens: [screen], windows: []).segments(.floor(0)).count, 1)
    }

    func testFrontWindowHidesPartOfEdge() {
        let back = WindowInfo(id: 1, frame: CGRect(x: 100, y: 200, width: 600, height: 400), owner: "A")   // top at 600
        let front = WindowInfo(id: 2, frame: CGRect(x: 300, y: 300, width: 200, height: 400), owner: "B")  // covers x 300..500 at y 600
        let w = World(screens: [screen], windows: [front, back])
        let segs = w.segments(.window(1)).sorted { $0.x0 < $1.x0 }
        XCTAssertEqual(segs.count, 2)
        XCTAssertEqual(segs[0].x1, 300); XCTAssertEqual(segs[1].x0, 500)
    }

    func testWindowTooCloseToMenuBarIsNotStandable() {
        let maxed = WindowInfo(id: 1, frame: CGRect(x: 0, y: 70, width: 1440, height: 800), owner: "A")
        XCTAssertTrue(World(screens: [screen], windows: [maxed]).segments(.window(1)).isEmpty)
    }

    func testTwoScreensSplitAWindowEdge() {
        let right = ScreenInfo(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080), visible: CGRect(x: 1440, y: 0, width: 1920, height: 1050))
        let win = WindowInfo(id: 7, frame: CGRect(x: 1200, y: 200, width: 600, height: 300), owner: "A")
        let segs = World(screens: [screen, right], windows: [win]).segments(.window(7))
        XCTAssertEqual(Set(segs.map(\.screen)), [0, 1])
    }

    func testSupportBelowPicksHighest() {
        let win = WindowInfo(id: 1, frame: CGRect(x: 100, y: 200, width: 600, height: 300), owner: "A")
        let w = World(screens: [screen], windows: [win])
        XCTAssertEqual(w.support(below: CGPoint(x: 300, y: 700))?.kind, .window(1))
        XCTAssertEqual(w.support(below: CGPoint(x: 900, y: 700))?.kind, .floor(0))
    }
}

final class NavigatorTests: XCTestCase {
    let screen = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visible: CGRect(x: 0, y: 70, width: 1440, height: 800))

    func testWalkOnSamePlatform() {
        let w = World(screens: [screen], windows: [])
        let f = w.segments(.floor(0))[0]
        XCTAssertEqual(Navigator.plan(w, on: f, x: 100, goal: f, goalX: 400), .walk(400))
        XCTAssertEqual(Navigator.plan(w, on: f, x: 400, goal: f, goalX: 401), .arrive)
    }

    func testJumpOntoLowWindow() {
        let win = WindowInfo(id: 1, frame: CGRect(x: 300, y: 0, width: 500, height: 150), owner: "A")  // top 150 above floor
        let w = World(screens: [screen], windows: [win])
        let f = w.segments(.floor(0))[0], t = w.segments(.window(1))[0]
        guard case .some(let m) = Navigator.plan(w, on: f, x: 500, goal: t, goalX: 500) else { return XCTFail("no plan") }
        if case .jump(let p, _, _) = m { XCTAssertEqual(p.kind, .window(1)) } else if case .walk = m {} else { XCTFail("\(m)") }
    }

    func testClimbTallWindow() {
        let win = WindowInfo(id: 1, frame: CGRect(x: 600, y: 0, width: 500, height: 600), owner: "A")  // top 600, far too high to jump
        let w = World(screens: [screen], windows: [win])
        let f = w.segments(.floor(0))[0], t = w.segments(.window(1))[0]
        var m = Navigator.plan(w, on: f, x: 100, goal: t, goalX: 800)
        if case .walk(let x) = m { m = Navigator.plan(w, on: f, x: x, goal: t, goalX: 800) }
        guard case .climb(let p, let wallX, let side, _) = m else { return XCTFail("\(String(describing: m))") }
        XCTAssertEqual(p.kind, .window(1)); XCTAssertEqual(wallX, 600); XCTAssertEqual(side, 1)
    }

    func testHangFromMenuBarViaHighWindow() {
        let win = WindowInfo(id: 1, frame: CGRect(x: 200, y: 70, width: 800, height: 650), owner: "A")  // top 720; menu bar at 870
        let w = World(screens: [screen], windows: [win])
        let t = w.segments(.window(1))[0], c = w.segments(.ceiling(0))[0]
        guard case .jump(let p, _, _) = Navigator.plan(w, on: t, x: 600, goal: c, goalX: 600) ?? .arrive else { return XCTFail() }
        XCTAssertTrue(p.isCeiling)
    }
}

final class FoxTests: XCTestCase {
    let screen = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visible: CGRect(x: 0, y: 70, width: 1440, height: 800))

    func run(_ fox: Fox, _ world: World, seconds: Double, cursor: CGPoint = CGPoint(x: 1400, y: 880), t0: inout Double) {
        let dt = 1.0 / 60
        for _ in 0..<Int(seconds * 60) {
            t0 += dt
            fox.tick(Inputs(now: t0, dt: dt, cursor: cursor, cursorVel: .zero, userIdle: 30, quiet: false), world: world)
        }
    }

    func testFallsAndLands() {
        let w = World(screens: [screen], windows: [])
        let fox = Fox(at: CGPoint(x: 500, y: 600))
        var t = 0.0
        run(fox, w, seconds: 2, t0: &t)
        XCTAssertEqual(fox.motion, .ground)
        XCTAssertEqual(fox.support, .floor(0))
        XCTAssertEqual(fox.pos.y, 0)
    }

    func testRidesAMovingWindowAndFallsWhenItCloses() {
        var win = WindowInfo(id: 9, frame: CGRect(x: 300, y: 200, width: 500, height: 200), owner: "A")
        let fox = Fox(at: CGPoint(x: 500, y: 700))
        fox.task = .place(.window(9), 500)
        var t = 0.0
        run(fox, World(screens: [screen], windows: [win]), seconds: 2, t0: &t)
        XCTAssertEqual(fox.support, .window(9))
        win.frame.origin.x += 100; win.frame.origin.y += 50
        fox.task = .place(.window(9), 600)
        run(fox, World(screens: [screen], windows: [win]), seconds: 0.1, t0: &t)
        XCTAssertEqual(fox.pos.y, 450)
        run(fox, World(screens: [screen], windows: []), seconds: 2, t0: &t)
        XCTAssertEqual(fox.support, .floor(0))
    }

    func testDoesNotChaseWhileUserDrags() {
        let w = World(screens: [screen], windows: [])
        let fox = Fox(at: CGPoint(x: 500, y: 10))
        var t = 0.0
        run(fox, w, seconds: 1, t0: &t)
        let x = fox.pos.x
        for i in 0..<120 {  // cursor dragging back and forth right next to her
            t += 1.0 / 60
            fox.tick(Inputs(now: t, dt: 1.0 / 60, cursor: CGPoint(x: x + 150 + CGFloat(i % 20) * 5, y: 60), cursorVel: CGVector(dx: 300, dy: 0),
                            userIdle: 0, quiet: false, buttonDown: true), world: w)
            // She may still wander on her own, but never goes after the cursor.
            XCTAssertFalse(fox.isChasingCursor)
        }
    }

    func testTaskReachesCursorOnAnotherWindow() {
        let a = WindowInfo(id: 1, frame: CGRect(x: 100, y: 0, width: 400, height: 140), owner: "A")
        let b = WindowInfo(id: 2, frame: CGRect(x: 700, y: 0, width: 500, height: 520), owner: "B")
        let w = World(screens: [screen], windows: [a, b])
        let fox = Fox(at: CGPoint(x: 200, y: 400))
        fox.task = .cursor
        var t = 0.0
        run(fox, w, seconds: 15, cursor: CGPoint(x: 950, y: 650), t0: &t)
        XCTAssertTrue(fox.arrived)
        XCTAssertEqual(fox.support, .window(2))
    }
}

final class DuoTests: XCTestCase {
    let screen = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visible: CGRect(x: 0, y: 70, width: 1440, height: 800))

    /// Runs the pair; returns the closest they got and whether the game finished.
    func simulate(_ duo: Duo, _ world: World, seconds: Double, t: inout Double, until done: (() -> Bool)? = nil) -> CGFloat {
        let dt = 1.0 / 60
        var closest = CGFloat.infinity
        for _ in 0..<Int(seconds * 60) {
            t += dt
            let inp = Inputs(now: t, dt: dt, cursor: CGPoint(x: 1400, y: 880), cursorVel: .zero, userIdle: 30, quiet: false)
            duo.update(inp, world: world)
            duo.a.tick(inp, world: world); duo.b.tick(inp, world: world)
            if duo.game != nil { closest = min(closest, abs(duo.a.pos.x - duo.b.pos.x)) }
            if let done, done() { break }
        }
        return closest
    }

    func pair(_ world: World, t: inout Double) -> Duo {
        let a = Fox(at: CGPoint(x: 200, y: 300)), b = Fox(at: CGPoint(x: 1100, y: 300), coat: .yellow)
        a.homeX = 100; b.homeX = 46
        let duo = Duo(a, b)
        duo.spontaneous = false
        _ = simulate(duo, world, seconds: 1.5, t: &t)
        return duo
    }

    func testEveryGameMeetsUpAndFinishes() {
        let win = WindowInfo(id: 1, frame: CGRect(x: 500, y: 0, width: 500, height: 160), owner: "A")
        let world = World(screens: [screen], windows: [win])
        for g in Duo.Game.allCases where g != .nap {
            var t = 100.0
            let duo = pair(world, t: &t)
            duo.play(g)
            _ = simulate(duo, world, seconds: 0.1, t: &t)
            XCTAssertEqual(duo.game, g)
            XCTAssertTrue(duo.a.playing && duo.b.playing)
            let t0 = t
            let closest = simulate(duo, world, seconds: 85, t: &t) { duo.game == nil }
            print("game \(g): \(Int(t - t0)) s, closest \(Int(closest)) pt")
            XCTAssertNil(duo.game, "\(g) never finished")
            XCTAssertLessThan(closest, 160, "\(g): they never got close")
            XCTAssertFalse(duo.a.playing || duo.b.playing)
        }
    }

    func testNapTogetherAtHome() {
        let world = World(screens: [screen], windows: [])
        var t = 100.0
        let duo = pair(world, t: &t)
        duo.play(.nap)
        var napped = false
        _ = simulate(duo, world, seconds: 40, t: &t) {
            napped = duo.a.activity == .nap && duo.b.activity == .nap
            return napped
        }
        XCTAssertTrue(napped)
        XCTAssertTrue(duo.a.atHome && duo.b.atHome)
        XCTAssertEqual(duo.a.pose.kind, .sleep)
        XCTAssertEqual(duo.b.pose.coat, .yellow)
        // Waking one wakes the other.
        duo.b.poke()
        _ = simulate(duo, world, seconds: 0.2, t: &t)
        XCTAssertNil(duo.game)
        XCTAssertNotEqual(duo.a.activity, .nap)
    }

    func testFriendTagsAlongOnErrands() {
        let world = World(screens: [screen], windows: [])
        var t = 100.0
        let duo = pair(world, t: &t)
        duo.a.task = .place(.floor(0), 700)
        _ = simulate(duo, world, seconds: 12, t: &t)
        XCTAssertTrue(duo.a.arrived)
        XCTAssertEqual(abs(duo.b.pos.x - duo.a.pos.x), 80, accuracy: 14)
        duo.a.task = nil
        _ = simulate(duo, world, seconds: 0.1, t: &t)
        XCTAssertFalse(duo.b.playing)
    }
}

final class ProtocolTests: XCTestCase {
    func testRoundTrip() throws {
        let r = FoxRequest(cmd: "ask", text: "Deploy?", options: ["Yes", "No"], freeText: false, timeout: 60)
        let d = FoxWire.line(r)
        XCTAssertTrue(String(decoding: d, as: UTF8.self).contains("\"free_text\":false"))
        XCTAssertEqual(try FoxWire.decoder().decode(FoxRequest.self, from: d.dropLast()), r)
        var resp = FoxResponse(status: "answered", answer: "Yes"); resp.userIdleS = 2
        XCTAssertEqual(String(decoding: FoxWire.line(resp), as: UTF8.self), "{\"answer\":\"Yes\",\"status\":\"answered\",\"user_idle_s\":2}\n")
    }

    func testSpritesRender() {
        for k in PoseKind.allCases { XCTAssertGreaterThan(FoxArt.sprite(Pose(kind: k)).alpha.filter { $0 > 0 }.count, 100, "\(k)") }
    }
}
