import CoreGraphics
import XCTest
@testable import FoxCore

final class AdventureTests: XCTestCase {
    let t0 = FarmTests.dryStart
    func later(_ s: Double) -> Date { t0.addingTimeInterval(s) }
    func farm(coins: Int = 5000, friendship: Int = 5000) -> FarmState {
        var f = FarmState(now: t0); f.advance(to: later(1)); f.coins = coins; f.friendship = friendship; return f
    }

    func testDenGrowsAndHoldsOneThingPerSpot() throws {
        var f = farm(coins: 299)
        XCTAssertThrowsError(try f.upgradeDen()) { XCTAssertEqual($0 as? FarmError, .noCoins) }
        XCTAssertThrowsError(try f.buy(.chimney)) { XCTAssertEqual($0 as? FarmError, .needsDen("Cottage")) }
        XCTAssertEqual(f.coins, 299)
        f.coins = 5000; f.friendship = 0
        XCTAssertThrowsError(try f.upgradeDen()) { XCTAssertEqual($0 as? FarmError, .level(3)) }
        f.friendship = 5000
        try f.upgradeDen(); try f.upgradeDen()
        XCTAssertEqual(f.den, .treehouse); XCTAssertEqual(f.coins, 5000 - 1200)
        XCTAssertThrowsError(try f.upgradeDen())
        try f.buy(.gnome); try f.buy(.toadstools)
        XCTAssertEqual(f.placed[.yard], .toadstools)
        XCTAssertThrowsError(try f.buy(.gnome)) { XCTAssertEqual($0 as? FarmError, .owned) }
        try f.place(.gnome); XCTAssertEqual(f.placed[.yard], .gnome)
        try f.place(.gnome); XCTAssertNil(f.placed[.yard])
        XCTAssertThrowsError(try f.place(.flag))
        // Two choices for every spot.
        for s in Spot.allCases { XCTAssertEqual(Furnishing.allCases.filter { $0.spot == s }.count, 2) }
    }

    func testTripThereAndBack() throws {
        var f = farm(); f.bag = [.radish: 1, .feather: 1]
        try f.leave(friend: true, snack: .radish, charm: .feather, now: t0, roll: 0)
        XCTAssertEqual(f.trip?.place, .mountain); XCTAssertEqual(f.bag, [:])
        XCTAssertThrowsError(try f.leave(friend: false, snack: .radish, now: t0, roll: 0)) { XCTAssertEqual($0 as? FarmError, .away) }
        XCTAssertNil(f.comeHome(now: later(3 * 3600 - 1), roll: 0.99))
        f.dayDeeds = [:]  // or the finished wish is paid at midnight
        let c = f.coins
        let h = f.comeHome(now: later(3 * 3600), roll: 0.99)
        XCTAssertEqual(h?.souvenir, .bell); XCTAssertEqual(h?.new, true); XCTAssertEqual(f.coins, c + h!.coins)
        XCTAssertNil(f.trip); XCTAssertEqual(f.unread, [.mountain]); XCTAssertEqual(f.friendCards, [.mountain])
        XCTAssertNil(f.comeHome(now: later(1e6), roll: 0))
    }

    func testCallBackReturnsEverything() throws {
        var f = farm(); f.bag = [.mushroom: 2]
        try f.leave(friend: false, snack: .mushroom, charm: .mushroom, now: t0, roll: 0)
        XCTAssertEqual(f.bag, [:])
        try f.callBack()
        XCTAssertEqual(f.bag, [.mushroom: 2]); XCTAssertNil(f.trip)
        f.bag = [.mushroom: 1]
        XCTAssertThrowsError(try f.leave(friend: false, snack: .mushroom, charm: .mushroom, now: t0, roll: 0))
        XCTAssertThrowsError(try f.leave(friend: false, snack: .feather, now: t0, roll: 0))
        XCTAssertEqual(f.bag, [.mushroom: 1]); XCTAssertNil(f.trip)
    }

    func testPlacesFollowTheLevel() throws {
        func places(_ friendship: Int) throws -> Set<Place> {
            Set(try stride(from: 0.0, to: 1, by: 0.01).map { r in
                var f = farm(friendship: friendship); f.bag = [.radish: 1]
                try f.leave(friend: false, snack: .radish, now: t0, roll: r)
                return f.trip!.place
            })
        }
        XCTAssertEqual(try places(0), [.meadow, .forest])
        XCTAssertEqual(try places(5000), Set(Place.allCases).subtracting([.hollow]))  // only a moonflower finds it
        for p in Place.allCases { XCTAssertEqual(p.souvenirs.map(\.rare).filter { $0 }.count, 1); XCTAssertEqual(p.souvenirs.count, 2) }
    }

    func testAlbumCanBeCompleted() throws {
        var f = farm(), trips = 0
        var rng = SystemRandomNumberGenerator()
        while f.souvenirs.count < 12, trips < 2000 {
            trips += 1
            let p = Place.allCases[trips % 6]
            f.bag = [.pumpkin: 1]; if let c = p.charm { f.bag[c] = 1 }
            try f.leave(friend: false, snack: .pumpkin, charm: p.charm, now: t0, roll: .random(in: 0..<1, using: &rng))
            XCTAssertNotNil(f.comeHome(now: later(1e5), roll: .random(in: 0..<1, using: &rng)))
        }
        XCTAssertEqual(f.souvenirs.count, 12); XCTAssertLessThan(trips, 400)
    }

    func testWishes() throws {
        var kinds = Set<Deed>()
        for d in 1...60 {
            let w = Wish.of(day: "2026-12-\(d)")
            XCTAssertEqual(w, Wish.of(day: "2026-12-\(d)")); XCTAssertEqual(Set(w.map(\.deed)).count, 3)
            kinds.formUnion(w.map(\.deed))
        }
        XCTAssertEqual(kinds, Set(Wish.pool.map(\.deed)))
        var f = farm(coins: 0)
        let w = f.wishes
        XCTAssertThrowsError(try f.grant(w[0]))
        for x in w { f.tally(x.deed, x.goal) }
        try f.grant(w[0])
        XCTAssertThrowsError(try f.grant(w[0]))
        XCTAssertEqual(f.coins, w[0].reward)
        // Forgot to collect the other two: they're paid overnight, bonus included.
        f.advance(to: later(86400 + 1))
        XCTAssertEqual(f.coins, w.map(\.reward).reduce(0, +) + FarmState.allWishesBonus)
        XCTAssertEqual(f.dayDeeds, [:]); XCTAssertEqual(f.granted, []); XCTAssertEqual(f.deeds[w[0].deed], w[0].goal)
    }

    func testDeedsAreCounted() throws {
        var f = farm()
        try f.plant(.radish, in: 0); try f.water(0); f.plots[0].grown = 1e6; try f.harvest(0, now: t0)
        try f.feed(.radish, friend: false, now: t0); try f.sell(.radish); f.bond(.pet, now: t0); f.bond(.game, now: t0)
        XCTAssertEqual(f.deeds, [.plant: 1, .water: 1, .harvest: 1, .feed: 1, .sell: 1, .pet: 1, .play: 1])
    }

    func testStickersOnceEach() {
        var f = farm(coins: 0, friendship: 0)
        XCTAssertEqual(f.awardStickers(), [])
        f.tally(.harvest)
        XCTAssertEqual(f.awardStickers(), [.firstHarvest]); XCTAssertEqual(f.coins, 15)
        XCTAssertEqual(f.awardStickers(), [])
        // Everything done: every sticker is reachable.
        f.friendship = 5000; f.denTier = 2
        for d in Deed.allCases { f.tally(d, 100) }
        for p in Place.allCases { f.postcards[p] = 1 }; for v in Souvenir.allCases { f.souvenirs[v] = 1 }
        for g in Guest.allCases { f.guests[g] = 3 }; for x in Furnishing.allCases { f.placed[x.spot] = x }
        _ = f.awardStickers()
        XCTAssertEqual(Set(f.stickers), Set(Sticker.allCases))
    }

    func testFocus() throws {
        var f = farm(coins: 0)
        try f.startFocus(minutes: 25, now: t0)
        XCTAssertThrowsError(try f.startFocus(minutes: 25, now: t0)) { XCTAssertEqual($0 as? FarmError, .focusing) }
        XCTAssertNil(f.finishFocus(now: later(1499), roll: 0))
        let r = f.finishFocus(now: later(1500), roll: 0)
        XCTAssertEqual(r, FocusReward(minutes: 25, coins: 10, seed: .carrot)); XCTAssertEqual(f.coins, 10)
        XCTAssertNil(f.finishFocus(now: later(3000), roll: 0))
        for _ in 0..<20 { try f.startFocus(minutes: 50, now: t0); _ = f.finishFocus(now: later(3600), roll: 0.9) }
        XCTAssertEqual(f.coins, FarmState.focusCoinsPerDay)
        XCTAssertThrowsError(try f.startFocus(minutes: 0)) { XCTAssertEqual($0 as? FarmError, .badLength) }
        // A one-minute session isn't worth a sticker.
        let n = f.deeds[.focus]
        try f.startFocus(minutes: 1, now: t0); _ = f.finishFocus(now: later(60), roll: 0)
        XCTAssertEqual(f.deeds[.focus], n)
    }

    func testUpgrades() throws {
        var f = farm()
        f.items = [.sprinkler, .beehive, .compost]
        try f.plant(.radish, in: 0)
        f.advance(to: later(1801))
        XCTAssertTrue(f.plots[0].ripe)  // never dried out
        XCTAssertEqual(try f.harvest(0, now: t0).count, Weather.season(t0) == .spring ? 4 : 3)
        f.bag = [:]
        f.advance(to: later(1801 + 12 * 3600))
        XCTAssertEqual(f.bag[.honey], 2)
        f.items = [.bowTie, .scarf]
        try f.wear(.scarf, friend: false); try f.wear(.bowTie, friend: false)
        XCTAssertEqual(f.kitOutfit, Outfit(neck: .bowTie))
    }

    func testGuests() {
        var f = farm()
        XCTAssertFalse(Guest.allCases.contains { $0.likes(f, sky: .clear, night: false) })
        XCTAssertTrue(Guest.frog.likes(f, sky: .rain, night: false))
        f.items = [.lantern]; XCTAssertTrue(Guest.owl.likes(f, sky: .clear, night: true)); XCTAssertFalse(Guest.owl.likes(f, sky: .clear, night: false))
        XCTAssertEqual((1...4).map { _ in f.visited(by: .owl) }, [false, false, true, false])

        var v = GuestVisit(); v.summon()
        XCTAssertNil(v.update(now: 10, liked: [.owl], met: [:], calm: true, comfort: 0))  // you're away
        XCTAssertNil(v.update(now: 71, liked: [], met: [:], calm: false, comfort: 0))
        // Whoever has come least goes first.
        XCTAssertEqual(v.update(now: 132, liked: [.owl, .badger], met: [.owl: 4], calm: false, comfort: 0), .badger)
        XCTAssertNil(v.update(now: 133, liked: [.owl], met: [:], calm: false, comfort: 0))
        XCTAssertTrue(v.greet()); XCTAssertFalse(v.greet())
        XCTAssertEqual(v.arrival(now: 140), 1)
        _ = v.update(now: 400, liked: [], met: [:], calm: false, comfort: 0)
        XCTAssertNil(v.guest); XCTAssertFalse(v.greet())
    }

    func testOldSavesLoadAndNewOnesRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fox-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = FarmStore(url: dir.appendingPathComponent("farm.json"))
        // Exactly what the version before trips and dens wrote.
        let old = """
        {"bag":{},"coins":26,"day":"2026-12-22","friend":{"energy":99.8,"food":64.4,"fun":99.9,"love":99.4},"friendOutfit":{},"friendship":65,"items":["flower"],
         "kit":{"energy":99.8,"food":68.9,"fun":99.9,"love":99.4},"kitOutfit":{"head":"flower"},"lastTick":1797973175.4,
         "plots":[{"crop":"strawberry","grown":0.6,"water":0},{"grown":0,"water":0},{"crop":"moonflower","grown":30766.9,"water":28557.8}],
         "seeds":{},"today":{"feed":3,"game":18,"harvest":24,"pet":20,"treasure":4},"version":1}
        """
        try Data(old.utf8).write(to: store.url)
        var f = store.load()
        XCTAssertEqual(f.coins, 26); XCTAssertEqual(f.friendship, 65); XCTAssertEqual(f.plots[2].crop, .moonflower); XCTAssertEqual(f.den, .burrow)
        f.coins = 5000; f.friendship = 5000; f.bag = [.honey: 1]
        try f.upgradeDen(); try f.buy(.chimney); try f.leave(friend: true, snack: .honey, now: later(0), roll: 0.5); f.guests[.owl] = 2; f.friendCards = [.town]; f.stickers = [.cottage]
        try store.save(f)
        XCTAssertEqual(store.load(), f)
        f.trip = nil; try f.startFocus(minutes: 25, now: later(0)); try store.save(f)
        XCTAssertEqual(store.load(), f)
    }

    func testEverythingHasArt() {
        for t in DenTier.allCases {
            let s = FoxArt.den(DenScene(tier: t))
            XCTAssertEqual(s.height, FoxArt.denHeight(t)); XCTAssertEqual(s.width, FoxArt.denW)
            for f in Furnishing.allCases where f.spot.tier <= t.rawValue {
                XCTAssertNotEqual(FoxArt.den(DenScene(tier: t, placed: [f.spot: f])).image.dataProvider?.data, s.image.dataProvider?.data, "\(f) can't be seen on the \(t)")
            }
        }
        let icons = Guest.allCases.map { FoxArt.icon($0) } + Souvenir.allCases.map { FoxArt.icon($0) } + Furnishing.allCases.map { FoxArt.icon($0) }
            + Item.allCases.map { FoxArt.icon($0) } + Good.allCases.map { FoxArt.icon($0) }
        XCTAssertTrue(icons.allSatisfy { $0.alpha.contains { $0 > 0 } })
        for p in Place.allCases { XCTAssertTrue(FoxArt.postcard(p, friend: false).alpha.allSatisfy { $0 == 255 }, "\(p)") }
    }

    func testAppIconFillsItsSquare() {
        let s = FoxArt.appIcon()
        XCTAssertEqual(s.width, s.height)
        XCTAssertTrue(s.alpha.allSatisfy { $0 == 255 })
    }
}
