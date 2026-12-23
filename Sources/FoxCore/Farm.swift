import Foundation

// The garden game: plots, pantry, coins, needs and friendship. Pure rules and data, no drawing.
// Nothing ever dies and nothing is ever taken away: neglect only makes things slower.

/// Anything that can sit in the bag.
public enum Good: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case radish, carrot, strawberry, tomato, pumpkin, sunflower, moonflower, mushroom, feather, honey
    public var price: Int {
        switch self {
        case .radish: 2; case .carrot: 4; case .strawberry: 8; case .tomato: 14; case .pumpkin: 28
        case .sunflower: 42; case .moonflower: 90; case .mushroom: 12; case .feather: 10; case .honey: 18
        }
    }
    /// How much hunger it takes away. 0 = not food.
    public var food: Double {
        switch self {
        case .radish: 25; case .carrot: 30; case .strawberry: 35; case .tomato: 40; case .pumpkin: 60; case .mushroom: 40; case .honey: 45
        case .sunflower, .moonflower, .feather: 0
        }
    }
    public var title: String { rawValue.capitalized }
}

public enum Crop: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case radish, carrot, strawberry, tomato, pumpkin, sunflower, moonflower
    /// Seconds to ripen when kept watered.
    public var growTime: Double {
        switch self {
        case .radish: 1800; case .carrot: 3600; case .strawberry: 3 * 3600; case .tomato: 6 * 3600
        case .pumpkin: 12 * 3600; case .sunflower: 24 * 3600; case .moonflower: 24 * 3600
        }
    }
    /// 0 = free and endless, nil = can't be bought, only found.
    public var seedPrice: Int? {
        switch self {
        case .radish: 0; case .carrot: 3; case .strawberry: 6; case .tomato: 10; case .pumpkin: 18; case .sunflower: 25; case .moonflower: nil
        }
    }
    public var level: Int {
        switch self {
        case .radish, .carrot, .moonflower: 1; case .strawberry: 2; case .tomato: 3; case .pumpkin: 4; case .sunflower: 5
        }
    }
    /// Gives one more in its season.
    public var season: Season {
        switch self {
        case .radish, .strawberry: .spring; case .tomato, .sunflower: .summer; case .carrot, .pumpkin: .autumn; case .moonflower: .winter
        }
    }
    public var good: Good { Good(rawValue: rawValue)! }
    public var title: String { rawValue.capitalized }
    /// One watering lasts a third of the growing time.
    public var waterTime: Double { growTime / 3 }
}

public enum Item: String, Codable, CaseIterable, Sendable {
    case flower, scarf, strawHat, fence, lantern, scarecrow
    case birdBath, compost, sprinkler, beehive, bowTie, beanie, crown
    public var price: Int {
        switch self {
        case .flower: 25; case .scarf: 60; case .strawHat: 90; case .fence: 40; case .lantern: 80; case .scarecrow: 120
        case .birdBath: 100; case .compost: 180; case .sprinkler: 240; case .beehive: 320; case .bowTie: 75; case .beanie: 110; case .crown: 600
        }
    }
    public var level: Int {
        switch self {
        case .flower: 1; case .scarf, .fence: 2; case .strawHat, .lantern, .birdBath, .bowTie: 3; case .scarecrow, .compost, .beanie: 4
        case .sprinkler: 5; case .beehive: 6; case .crown: 8
        }
    }
    public var onNeck: Bool { self == .scarf || self == .bowTie }
    public var wearable: Bool { onNeck || [.flower, .strawHat, .beanie, .crown].contains(self) }
    public var title: String {
        switch self { case .strawHat: "Straw hat"; case .birdBath: "Bird bath"; case .bowTie: "Bow tie"; default: rawValue.capitalized }
    }
    /// What it does, in a few words.
    public var perk: String {
        switch self {
        case .fence: "Looks lovely"; case .lantern: "Owls like it"; case .scarecrow: "Fewer crows"; case .birdBath: "Robins like it"
        case .compost: "+1 every harvest"; case .sprinkler: "Always watered"; case .beehive: "Honey every 6 h"
        default: "To wear"
        }
    }
}

/// What a fox is wearing.
public struct Outfit: Codable, Hashable, Sendable {
    public var head: Item?
    public var neck: Item?
    public init(head: Item? = nil, neck: Item? = nil) { self.head = head; self.neck = neck }
    public func has(_ i: Item) -> Bool { head == i || neck == i }
    public mutating func toggle(_ i: Item) {
        if i.onNeck { neck = neck == i ? nil : i } else { head = head == i ? nil : i }
    }
}

/// 0 (empty) to 100 (full).
public struct Needs: Codable, Equatable, Sendable {
    public var food = 80.0, energy = 80.0, fun = 70.0, love = 70.0
    public init() {}
    static let all: [WritableKeyPath<Needs, Double>] = [\.food, \.energy, \.fun, \.love]
    public mutating func add(_ k: WritableKeyPath<Needs, Double>, _ v: Double) { self[keyPath: k] = min(100, max(0, self[keyPath: k] + v)) }
}

public struct Plot: Codable, Equatable, Sendable {
    public var crop: Crop?
    /// Growing seconds so far, and seconds of moisture left.
    public var grown = 0.0, water = 0.0
    public init() {}
    public var ripe: Bool { crop.map { grown >= $0.growTime } ?? false }
    public var dry: Bool { crop != nil && !ripe && water <= 0 }
    /// 0 seed, 1 sprout, 2 leafy, 3 ripe.
    public var stage: Int {
        guard let crop else { return 0 }
        return ripe ? 3 : min(2, Int(grown / crop.growTime * 3))
    }
    /// Time to ripe if it's kept watered.
    public var remaining: Double { crop.map { max(0, $0.growTime - grown) } ?? 0 }
    mutating func grow(_ dt: Double) {
        guard crop != nil, !ripe else { return }
        let wet = min(water, dt)
        grown += wet + (dt - wet) * FarmState.dryRate
        water -= wet
    }
}

public enum FarmError: Error, Equatable, CustomStringConvertible, Sendable {
    case noPlot, plotBusy, notRipe, noSeed, noCoins, level(Int), owned, nothing, notFood
    case away, focusing, badLength, needsDen(String)
    public var description: String {
        switch self {
        case .noPlot: "no such plot"; case .plotBusy: "no free plot"; case .notRipe: "not ripe yet"; case .noSeed: "no seeds of that kind"
        case .noCoins: "not enough coins"; case .level(let n): "needs friendship level \(n)"; case .owned: "already yours"
        case .nothing: "nothing there"; case .notFood: "that isn't food"
        case .away: "someone is already on a trip"; case .focusing: "it's focus time"; case .badLength: "pick 1 to 180 minutes"
        case .needsDen(let d): "needs the \(d.lowercased())"
        }
    }
}

public enum Treasure: Equatable, Sendable {
    case coins(Int), good(Good), seed(Crop)
}

public enum Bond: String, Sendable {
    case pet, game, harvest, feed, trip, focus
    var points: Int { switch self { case .pet: 2; case .game: 3; case .harvest: 4; case .feed: 3; case .trip: 8; case .focus: 6 } }
    /// Most points a day from this, so nobody has to grind.
    var dailyCap: Int { switch self { case .pet: 20; case .game: 18; case .harvest: 60; case .feed: 15; case .trip: 24; case .focus: 24 } }
}

public struct FarmState: Codable, Equatable, Sendable {
    public static let dryRate = 0.6, maxPlots = 6, maxTreasures = 4
    /// A longer gap than this means the app was closed (or the Mac asleep).
    static let awayGap = 120.0
    static let honeyTime = 6.0 * 3600

    public var version = 1
    public var plots = [Plot(), Plot(), Plot()]
    public var bag: [Good: Int] = [:]
    public var seeds: [Crop: Int] = [.carrot: 1]
    public var coins = 20
    public var friendship = 0
    public var kit = Needs(), friend = Needs()
    public var kitOutfit = Outfit(), friendOutfit = Outfit()
    public var items: [Item] = []
    public var lastTick: Date
    public var day = ""
    public var today: [String: Int] = [:]

    // See Adventures.swift.
    public var denTier = 0
    public var furnishings: [Furnishing] = []
    public var placed: [Spot: Furnishing] = [:]
    public var trip: Trip?
    /// Postcards by place (how many trips), which show the friend, and which you haven't looked at.
    public var postcards: [Place: Int] = [:]
    public var friendCards: Set<Place> = []
    public var unread: [Place] = []
    public var souvenirs: [Souvenir: Int] = [:]
    public var guests: [Guest: Int] = [:]
    /// Everything done so far, and today.
    public var deeds: [Deed: Int] = [:], dayDeeds: [Deed: Int] = [:]
    /// Today's wishes already rewarded.
    public var granted: [Deed] = []
    public var stickers: [Sticker] = []
    public var focus: FocusSession?
    /// Seconds of work the bees have put into the next jar.
    public var honey = 0.0

    public init(now: Date = Date()) { lastTick = now }

    // MARK: Time

    /// Catches up to `now`, whether that is one second or a week. `speed` is for development.
    public mutating func advance(to now: Date, asleep: Bool = false, southern: Bool = false, speed: Double = 1) {
        let real = now.timeIntervalSince(lastTick)
        defer { lastTick = now }  // also when the clock went backwards: just carry on from there
        rollDay(now)
        guard real > 0 else { return }
        let dt = real * speed
        // Hour by hour, so showers while you were away count. Two days dry is enough for any crop.
        var left = min(dt, 48 * 3600), t = now.addingTimeInterval(-min(real, 48 * 3600))
        while left > 0 {
            let step = min(left, 3600)
            if Weather.sky(t, southern: southern) != .clear { waterAll() }
            if items.contains(.sprinkler) { waterAll(); for i in plots.indices { plots[i].water = max(plots[i].water, step) } }
            for i in plots.indices { plots[i].grow(step) }
            left -= step; t.addTimeInterval(step / speed)
        }
        if items.contains(.beehive) {
            honey += min(dt, 48 * 3600)
            let jars = Int(honey / Self.honeyTime)
            if jars > 0 { bag[.honey, default: 0] += jars; honey -= Double(jars) * Self.honeyTime }
        }
        let away = real > Self.awayGap
        let h = dt / 3600 * (away ? 0.5 : asleep ? 0.25 : 1)
        for who in [\FarmState.kit, \FarmState.friend] {
            for (k, rate) in [(\Needs.food, 8.0), (\Needs.energy, asleep && !away ? 0 : 6), (\Needs.fun, 10), (\Needs.love, 7)] {
                let v = self[keyPath: who][keyPath: k]
                // Away: never below 40 because of it.
                self[keyPath: who][keyPath: k] = away ? max(min(v, 40), v - rate * h) : max(0, v - rate * h)
            }
        }
    }

    public mutating func waterAll() {
        for i in plots.indices { if let c = plots[i].crop, !plots[i].ripe { plots[i].water = c.waterTime } }
    }

    // MARK: Garden

    public func hasSeed(_ c: Crop) -> Bool { c.seedPrice == 0 || seeds[c, default: 0] > 0 }

    public mutating func plant(_ c: Crop, in i: Int? = nil) throws {
        guard let i = i ?? plots.firstIndex(where: { $0.crop == nil }) else { throw FarmError.plotBusy }
        guard plots.indices.contains(i) else { throw FarmError.noPlot }
        guard plots[i].crop == nil else { throw FarmError.plotBusy }
        guard hasSeed(c) else { throw FarmError.noSeed }
        if c.seedPrice != 0 { Self.take(&seeds, c) }
        plots[i] = Plot()
        plots[i].crop = c
        tally(.plant)
    }

    public mutating func water(_ i: Int) throws {
        guard plots.indices.contains(i) else { throw FarmError.noPlot }
        guard let c = plots[i].crop, !plots[i].ripe else { throw FarmError.nothing }
        plots[i].water = c.waterTime
        tally(.water)
    }

    @discardableResult
    public mutating func harvest(_ i: Int, now: Date = Date(), southern: Bool = false) throws -> (good: Good, count: Int) {
        guard plots.indices.contains(i) else { throw FarmError.noPlot }
        guard let c = plots[i].crop else { throw FarmError.nothing }
        guard plots[i].ripe else { throw FarmError.notRipe }
        let n = (Weather.season(now, southern: southern) == c.season ? 3 : 2) + (items.contains(.compost) ? 1 : 0)
        plots[i] = Plot()
        bag[c.good, default: 0] += n
        bond(.harvest, now: now)
        tally(.harvest)
        return (c.good, n)
    }

    // MARK: Shop

    public mutating func sell(_ g: Good, count: Int = 1) throws {
        guard count > 0, bag[g, default: 0] >= count else { throw FarmError.nothing }
        for _ in 0..<count { Self.take(&bag, g) }
        coins += g.price * count
        tally(.sell, count)
    }

    public mutating func buySeed(_ c: Crop) throws {
        guard let p = c.seedPrice, p > 0 else { throw FarmError.nothing }
        try pay(p, level: c.level)
        seeds[c, default: 0] += 1
    }

    public mutating func buy(_ i: Item) throws {
        guard !items.contains(i) else { throw FarmError.owned }
        try pay(i.price, level: i.level)
        items.append(i)
    }

    /// Price and level of the next plot, nil when there are no more.
    public var nextPlot: (price: Int, level: Int)? {
        switch plots.count { case 3: (50, 2); case 4: (120, 4); case 5: (250, 6); default: nil }
    }

    public mutating func buyPlot() throws {
        guard let n = nextPlot else { throw FarmError.owned }
        try pay(n.price, level: n.level)
        plots.append(Plot())
    }

    mutating func pay(_ p: Int, level l: Int) throws {
        guard level >= l else { throw FarmError.level(l) }
        guard coins >= p else { throw FarmError.noCoins }
        coins -= p
    }

    static func take<K>(_ d: inout [K: Int], _ k: K) { d[k] = (d[k] ?? 0) > 1 ? d[k]! - 1 : nil }

    // MARK: Foxes

    public mutating func wear(_ i: Item, friend isFriend: Bool) throws {
        guard i.wearable, items.contains(i) else { throw FarmError.nothing }
        if isFriend { friendOutfit.toggle(i) } else { kitOutfit.toggle(i) }
    }

    /// The food they help themselves to: the cheapest there is.
    public var snack: Good? { bag.keys.filter { $0.food > 0 }.min { $0.price < $1.price } }

    /// A treat from you.
    public mutating func feed(_ g: Good, friend isFriend: Bool, now: Date = Date()) throws {
        guard g.food > 0 else { throw FarmError.notFood }
        guard bag[g, default: 0] > 0 else { throw FarmError.nothing }
        Self.take(&bag, g)
        let who = isFriend ? \FarmState.friend : \FarmState.kit
        self[keyPath: who].add(\.food, g.food)
        self[keyPath: who].add(\.love, 5)
        bond(.feed, now: now)
        tally(.feed)
    }

    /// She helps herself: something from the pantry, or wild berries when it's empty.
    @discardableResult
    public mutating func eatAlone(friend isFriend: Bool) -> Good? {
        let g = snack
        if let g { Self.take(&bag, g) }
        self[keyPath: isFriend ? \FarmState.friend : \FarmState.kit].add(\.food, g?.food ?? 30)
        return g
    }

    // MARK: Friendship and finds

    /// Points needed to reach a level: 0, 40, 120, 240, 400...
    public static func points(for level: Int) -> Int { 20 * level * (level - 1) }
    public var level: Int { (1...10).last { friendship >= Self.points(for: $0) } ?? 1 }
    /// 0...1 towards the next level.
    public var levelProgress: Double {
        guard level < 10 else { return 1 }
        let a = Self.points(for: level), b = Self.points(for: level + 1)
        return Double(friendship - a) / Double(b - a)
    }

    /// A new day: new wishes. Any you'd fulfilled but not collected are paid now.
    mutating func rollDay(_ now: Date) {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: now)
        let d = "\(c.year!)-\(c.month!)-\(c.day!)"
        guard d != day else { return }
        for w in wishes where canGrant(w) { try? grant(w) }
        day = d; today = [:]; dayDeeds = [:]; granted = []
    }

    public mutating func bond(_ b: Bond, now: Date = Date()) {
        rollDay(now)
        if b == .pet { tally(.pet) } else if b == .game { tally(.play) }
        let p = min(b.points, b.dailyCap - today[b.rawValue, default: 0])
        guard p > 0 else { return }
        today[b.rawValue, default: 0] += p
        friendship += p
    }

    /// Maybe she found something on her walk. `roll` and `pick` are random numbers in 0..<1.
    public mutating func find(roll: Double, pick: Double, now: Date = Date()) -> Treasure? {
        rollDay(now)
        guard roll < 0.12, today["treasure", default: 0] < Self.maxTreasures else { return nil }
        today["treasure", default: 0] += 1
        let t: Treasure
        switch pick {
        case ..<0.4: t = .coins(3 + Int(pick * 15))
        case ..<0.6: t = .good(.mushroom)
        case ..<0.75: t = .good(.feather)
        case ..<0.95: t = .seed([.carrot, .strawberry, .tomato, .pumpkin][Int((pick - 0.75) * 19.99)])
        default: t = .seed(.moonflower)
        }
        switch t {
        case .coins(let n): coins += n
        case .good(let g): bag[g, default: 0] += 1
        case .seed(let c): seeds[c, default: 0] += 1
        }
        return t
    }
}

/// Saves the garden as JSON. A file it can't read is moved aside, never overwritten.
public struct FarmStore: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }

    private static func coder() -> (JSONEncoder, JSONDecoder) {
        let e = JSONEncoder(), d = JSONDecoder()
        e.dateEncodingStrategy = .secondsSince1970; d.dateDecodingStrategy = .secondsSince1970
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (e, d)
    }

    public func save(_ s: FarmState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.coder().0.encode(s).write(to: url, options: .atomic)
    }

    public func load(now: Date = Date()) -> FarmState {
        let fresh = FarmState(now: now)
        guard FileManager.default.fileExists(atPath: url.path) else { return fresh }
        let (e, d) = Self.coder()
        do {
            // Start from the defaults, so saves from older versions keep working when fields are added.
            var base = try JSONSerialization.jsonObject(with: e.encode(fresh)) as? [String: Any] ?? [:]
            guard let saved = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any], saved["plots"] != nil
            else { throw CocoaError(.fileReadCorruptFile) }
            base.merge(saved) { $1 }
            return try d.decode(FarmState.self, from: JSONSerialization.data(withJSONObject: base))
        } catch {
            let aside = url.deletingPathExtension().appendingPathExtension("broken-\(Int(now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: aside)
            return fresh
        }
    }
}
