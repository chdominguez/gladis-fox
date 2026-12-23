import CoreGraphics
import XCTest
@testable import FoxCore

final class FarmTests: XCTestCase {
    /// A long dry spell, so rain doesn't interfere.
    static let dryStart: Date = {
        var t = Date(timeIntervalSince1970: 1_780_000_000)
        while (0..<8).contains(where: { Weather.sky(t.addingTimeInterval(Double($0) * 3600)) != .clear }) { t.addTimeInterval(3600) }
        return t
    }()
    func farm() -> FarmState { FarmState(now: Self.dryStart) }
    func later(_ s: Double) -> Date { Self.dryStart.addingTimeInterval(s) }

    func testWateredGrowsFasterThanDryAndBothRipen() throws {
        var f = farm()
        try f.plant(.radish, in: 0); try f.plant(.radish, in: 1)
        for m in 1...30 {
            if f.plots[0].dry { try f.water(0) }
            f.advance(to: later(Double(m) * 60))
        }
        XCTAssertTrue(f.plots[0].ripe)
        XCTAssertFalse(f.plots[1].ripe)
        XCTAssertEqual(f.plots[1].grown, 1800 * FarmState.dryRate, accuracy: 1)
        f.advance(to: later(1800 / FarmState.dryRate + 5))
        XCTAssertTrue(f.plots[1].ripe)
    }

    func testOneBigStepEqualsManySmallOnes() throws {
        var a = farm(); try a.plant(.carrot, in: 0); try a.water(0)
        var b = a
        a.advance(to: later(3000))
        for i in 1...3000 { b.advance(to: later(Double(i))) }
        XCTAssertEqual(a.plots[0].grown, b.plots[0].grown, accuracy: 0.01)
    }

    func testAwayForDays() throws {
        var f = farm()
        f.coins = 1000; f.friendship = 1000
        try f.buySeed(.sunflower); try f.plant(.sunflower, in: 0)
        f.kit.food = 90; f.kit.love = 20
        f.advance(to: later(6 * 86400))
        XCTAssertTrue(f.plots[0].ripe)  // and still there: nothing dies
        XCTAssertEqual(f.kit.food, 40)
        XCTAssertEqual(f.kit.love, 20)  // was already low: being away doesn't make it worse
    }

    func testClockGoingBackwardsIsHarmless() throws {
        var f = farm(); try f.plant(.radish, in: 0)
        f.advance(to: later(600))
        let g = f.plots[0].grown, n = f.kit
        f.advance(to: later(-86400))
        XCTAssertEqual(f.plots[0].grown, g); XCTAssertEqual(f.kit, n)
        f.advance(to: later(-86400 + 60))
        XCTAssertGreaterThan(f.plots[0].grown, g)
    }

    func testRainWaters() throws {
        var t = Self.dryStart
        while Weather.sky(t) == .clear { t.addTimeInterval(3600) }
        var f = FarmState(now: t); f.seeds[.pumpkin] = 1; try f.plant(.pumpkin, in: 0)
        f.advance(to: t.addingTimeInterval(1))
        XCTAssertFalse(f.plots[0].dry)
        // Some rain over a year, but not most of the time.
        let wet = (0..<4380).filter { Weather.sky(Self.dryStart.addingTimeInterval(Double($0) * 7200)) != .clear }.count
        XCTAssertTrue((400...1200).contains(wet), "\(wet)")
    }

    func testSeasons() {
        var c = Calendar(identifier: .gregorian); c.timeZone = .gmt
        func d(_ m: Int) -> Date { c.date(from: DateComponents(year: 2026, month: m, day: 15))! }
        XCTAssertEqual([1, 4, 7, 10, 12].map { Weather.season(d($0), calendar: c) }, [.winter, .spring, .summer, .autumn, .winter])
        XCTAssertEqual([1, 7].map { Weather.season(d($0), southern: true, calendar: c) }, [.summer, .winter])
    }

    func testPlantHarvestSell() throws {
        var f = farm()
        XCTAssertThrowsError(try f.plant(.pumpkin)) { XCTAssertEqual($0 as? FarmError, .noSeed) }
        try f.plant(.carrot, in: 0)
        XCTAssertNil(f.seeds[.carrot])
        XCTAssertThrowsError(try f.plant(.radish, in: 0)) { XCTAssertEqual($0 as? FarmError, .plotBusy) }
        XCTAssertThrowsError(try f.plant(.radish, in: 9)) { XCTAssertEqual($0 as? FarmError, .noPlot) }
        XCTAssertThrowsError(try f.harvest(0)) { XCTAssertEqual($0 as? FarmError, .notRipe) }
        f.plots[0].grown = 1e6
        let h = try f.harvest(0)
        XCTAssertTrue((2...3).contains(h.count))
        XCTAssertNil(f.plots[0].crop)
        try f.sell(.carrot)
        XCTAssertEqual(f.coins, 24)
        XCTAssertThrowsError(try f.sell(.carrot, count: 9))
        XCTAssertEqual(f.coins, 24)
    }

    func testShopLimits() throws {
        var f = farm()
        XCTAssertThrowsError(try f.buy(.scarf)) { XCTAssertEqual($0 as? FarmError, .level(2)) }
        XCTAssertThrowsError(try f.buy(.flower)) { XCTAssertEqual($0 as? FarmError, .noCoins) }
        XCTAssertEqual(f.coins, 20)
        f.coins = 5000; f.friendship = 5000
        XCTAssertEqual(f.level, 10)
        for _ in 0..<3 { try f.buyPlot() }
        XCTAssertEqual(f.plots.count, FarmState.maxPlots)
        XCTAssertThrowsError(try f.buyPlot())
        XCTAssertThrowsError(try f.wear(.scarf, friend: false))
        try f.buy(.scarf); try f.buy(.strawHat); try f.buy(.flower)
        XCTAssertThrowsError(try f.buy(.scarf)) { XCTAssertEqual($0 as? FarmError, .owned) }
        try f.wear(.scarf, friend: false); try f.wear(.strawHat, friend: false); try f.wear(.flower, friend: false)
        XCTAssertEqual(f.kitOutfit, Outfit(head: .flower, neck: .scarf))
        try f.wear(.flower, friend: false)
        XCTAssertNil(f.kitOutfit.head)
    }

    func testNeedsStayInRangeAndEating() throws {
        var f = farm()
        for i in 1...2000 { f.advance(to: later(Double(i) * 60)) }  // over a day, app open
        for k in Needs.all { XCTAssertEqual(f.kit[keyPath: k], 0) }
        XCTAssertNil(f.eatAlone(friend: false))  // empty pantry: berries
        XCTAssertEqual(f.kit.food, 30)
        f.bag = [.pumpkin: 1, .radish: 1, .feather: 1]
        XCTAssertEqual(f.eatAlone(friend: true), .radish)
        XCTAssertThrowsError(try f.feed(.feather, friend: false)) { XCTAssertEqual($0 as? FarmError, .notFood) }
        for _ in 0..<3 { f.bag[.pumpkin] = 1; try f.feed(.pumpkin, friend: false) }
        XCTAssertEqual(f.kit.food, 100)
        XCTAssertEqual(f.bag, [.feather: 1])
    }

    func testDailyCaps() {
        var f = farm()
        for _ in 0..<100 { f.bond(.pet, now: later(0)) }
        XCTAssertEqual(f.friendship, 20)
        f.bond(.pet, now: later(86400))
        XCTAssertEqual(f.friendship, 22)
        XCTAssertNil(f.find(roll: 0.5, pick: 0.5, now: later(86400)))
        let finds = stride(from: 0.0, to: 1, by: 0.01).compactMap { f.find(roll: 0, pick: $0, now: later(86400)) }
        XCTAssertEqual(finds.count, FarmState.maxTreasures)
        for p in stride(from: 0.0, to: 1, by: 0.001) { var g = farm(); XCTAssertNotNil(g.find(roll: 0, pick: p)) }
    }

    func testSaveLoadAndBrokenFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fox-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FarmStore(url: dir.appendingPathComponent("farm.json"))
        XCTAssertEqual(store.load(now: later(0)), farm())
        var f = farm(); try f.plant(.carrot); f.items = [.scarf]; f.bag = [.tomato: 2]; f.kitOutfit.neck = .scarf
        try store.save(f)
        XCTAssertEqual(store.load(), f)
        // An older save without some field keeps everything else.
        var j = try JSONSerialization.jsonObject(with: Data(contentsOf: store.url)) as! [String: Any]
        j["today"] = nil; j["friendOutfit"] = nil
        try JSONSerialization.data(withJSONObject: j).write(to: store.url)
        XCTAssertEqual(store.load(), f)
        try Data("{oops".utf8).write(to: store.url)
        XCTAssertEqual(store.load(now: later(0)), farm())
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(files.count, 1); XCTAssertTrue(files[0].contains("broken"))
    }

    func testVisitors() {
        var v = Visitors()
        v.summon()
        var feather = 0, phases: [Visitors.CrowPhase] = []
        func run(_ t: ClosedRange<Double>) {
            for i in stride(from: t.lowerBound, through: t.upperBound, by: 0.1) {
                if v.update(now: i, plots: [1], calm: false, day: true, scarecrow: false) { feather += 1 }
                if phases.last != v.crow { phases.append(v.crow) }
                XCTAssertEqual(v.crowFlyer(now: i, bedX: 50, width: 100) == nil, v.crow == .away)
            }
        }
        run(1...50)
        XCTAssertEqual(feather, 1); XCTAssertEqual(phases, [.arriving, .perched, .leaving, .away])
        v.summon(); run(51...55); v.shoo(now: 55); run(55...60)
        XCTAssertEqual(v.crow, .away); XCTAssertEqual(feather, 1)
    }
}

final class KeeperTests: XCTestCase {
    let world = World(screens: [ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visible: CGRect(x: 0, y: 70, width: 1440, height: 800))], windows: [])
    var a = Fox(at: CGPoint(x: 300, y: 50)), b = Fox(at: CGPoint(x: 700, y: 50), coat: .yellow)
    var keeper = Keeper(), duo: Duo?, t = 100.0, quiet = false
    var todo: [Keeper.Chore] = [], done: [Keeper.Chore] = []

    override func setUp() {
        keeper.todo = { [unowned self] in todo }
        keeper.place = { [unowned self] c in c == .eat || todo.contains(c) ? 500 : nil }
        keeper.perform = { [unowned self] c, _ in done.append(c); todo.removeAll { $0 == c }; return .carrot }
        a.homeX = 100; b.homeX = 46
        duo = Duo(a, b); duo!.spontaneous = false
        run(1)
    }

    func run(_ s: Double, until stop: () -> Bool = { false }) {
        for _ in 0..<Int(s * 60) where !stop() {
            t += 1 / 60.0
            let i = Inputs(now: t, dt: 1 / 60.0, cursor: CGPoint(x: 1400, y: 880), cursorVel: .zero, userIdle: 30, quiet: quiet)
            duo?.update(i, world: world)
            keeper.update(i, world: world, foxes: [a, b], duo: duo)
            a.tick(i, world: world); b.tick(i, world: world)
        }
    }
    var worker: Fox? { [a, b].first { keeper.chore(of: $0) != nil } }

    func testDoesChoresOnceAndLetsGo() {
        todo = [.harvest(0), .water(1), .shoo]
        run(200) { done.count == 3 && worker == nil }
        XCTAssertEqual(Set(done), [.harvest(0), .water(1), .shoo]); XCTAssertEqual(done.count, 3)
        XCTAssertNil(worker)
        XCTAssertFalse(a.playing || b.playing)
        XCTAssertEqual(a.prop, .none)
    }

    func testEatsAtHomeWhenHungry() {
        keeper.isHungry = { [unowned self] in $0 === a && done.isEmpty }
        run(150) { a.activity == .eat }
        XCTAssertEqual(a.activity, .eat); XCTAssertTrue(a.atHome); XCTAssertEqual(a.pose.prop, .good(.carrot))
    }

    func startWork() -> Fox {
        todo = [.water(1)]
        run(150) { worker != nil }
        XCTAssertNotNil(worker)
        return worker!
    }

    func testErrandWins() {
        duo = nil
        let f = startWork()
        f.task = .place(.floor(0), 1200)
        run(0.1)
        XCTAssertFalse(keeper.chore(of: f) != nil || f.playing); XCTAssertEqual(f.prop, .none)
        todo = []
        run(15) { f.arrived }
        XCTAssertTrue(f.arrived); XCTAssertEqual(f.pos.x, 1200, accuracy: 6)
    }

    func testTagAlongKeepsDuoInCharge() {
        _ = startWork()
        a.task = .place(.floor(0), 1000); todo = []
        run(12)
        XCTAssertNil(worker); XCTAssertTrue(b.playing); XCTAssertEqual(abs(a.pos.x - b.pos.x), 80, accuracy: 14)
    }

    func testGameTakesOver() {
        _ = startWork()
        duo!.play(.greet); todo = []
        run(0.1)
        XCTAssertEqual(duo!.game, .greet); XCTAssertNil(worker); XCTAssertTrue(a.playing && b.playing)
        run(40) { duo!.game == nil }
        XCTAssertNil(duo!.game); XCTAssertFalse(a.playing || b.playing)
    }

    func testPickedUpOrBedtime() {
        var f = startWork()
        f.grab(cursor: CGPoint(x: 400, y: 400)); run(0.05)
        XCTAssertNil(keeper.chore(of: f)); XCTAssertFalse(f.playing)
        f.release(velocity: .zero); run(1)
        f = startWork()
        quiet = true; run(0.05)
        XCTAssertNil(worker); XCTAssertFalse(f.playing)
        run(30)
        XCTAssertTrue(a.atHome && b.atHome); XCTAssertEqual(a.activity, .sleep)
    }
}
