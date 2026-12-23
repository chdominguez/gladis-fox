import Foundation

// The bigger goals around the garden: a den that grows, trips, guests, wishes, stickers and focus time.
// Same promise as the garden: nothing dies, nothing is taken away, and missing a day costs nothing.

// MARK: - Den

/// Places in and around the den that hold one furnishing each.
public enum Spot: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case yard, door, window, roof, branch, crown
    /// Den tier that opens it.
    public var tier: Int { switch self { case .yard, .door: 0; case .window, .roof: 1; case .branch, .crown: 2 } }
    public var title: String {
        switch self { case .yard: "Yard"; case .door: "Door"; case .window: "Window"; case .roof: "Roof"; case .branch: "Branch"; case .crown: "Treetop" }
    }
}

public enum Furnishing: String, Codable, CaseIterable, Sendable {
    case gnome, toadstools, wreath, bunting, flowerBox, windChime, weathervane, chimney, fairyLights, swing, telescope, flag
    public var spot: Spot {
        switch self {
        case .gnome, .toadstools: .yard; case .wreath, .bunting: .door; case .flowerBox, .windChime: .window
        case .weathervane, .chimney: .roof; case .fairyLights, .swing: .branch; case .telescope, .flag: .crown
        }
    }
    public var price: Int {
        switch self {
        case .toadstools: 30; case .wreath: 40; case .gnome: 55; case .bunting: 60; case .flowerBox: 70; case .windChime: 85
        case .weathervane: 95; case .chimney: 120; case .swing: 140; case .fairyLights: 160; case .flag: 130; case .telescope: 220
        }
    }
    public var title: String {
        switch self {
        case .flowerBox: "Flower box"; case .windChime: "Wind chime"; case .fairyLights: "Fairy lights"; default: rawValue.capitalized
        }
    }
}

public enum DenTier: Int, CaseIterable, Sendable {
    case burrow, cottage, treehouse
    public var title: String { switch self { case .burrow: "Burrow"; case .cottage: "Cottage"; case .treehouse: "Treehouse" } }
    public var price: Int { switch self { case .burrow: 0; case .cottage: 300; case .treehouse: 900 } }
    public var level: Int { switch self { case .burrow: 1; case .cottage: 3; case .treehouse: 6 } }
    public var next: DenTier? { DenTier(rawValue: rawValue + 1) }
}

// MARK: - Trips

public enum Place: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case meadow, forest, seaside, town, mountain, hollow
    public var title: String {
        switch self {
        case .meadow: "Sunny Meadow"; case .forest: "Whispering Woods"; case .seaside: "Pebble Bay"
        case .town: "Lantern Town"; case .mountain: "Windy Peak"; case .hollow: "Moonlit Hollow"
        }
    }
    /// Level from which she wanders there on her own. The hollow is only found with a moonflower.
    public var level: Int? { switch self { case .meadow, .forest: 1; case .seaside: 2; case .town: 3; case .mountain: 4; case .hollow: nil } }
    public var duration: Double {
        switch self { case .meadow: 1800; case .forest: 3600; case .seaside, .town: 7200; case .mountain: 10800; case .hollow: 14400 }
    }
    /// What to pack to be sure she goes there.
    public var charm: Good? {
        switch self { case .meadow: .sunflower; case .forest: .mushroom; case .town: .honey; case .mountain: .feather; case .hollow: .moonflower; case .seaside: nil }
    }
    public var souvenirs: [Souvenir] { Souvenir.allCases.filter { $0.place == self } }
    public var clue: String {
        if self == .hollow { return "Only a moonflower knows the way" }
        let lvl = "Level \(level ?? 1)"
        return charm.map { "\(lvl), or pack a \($0.rawValue)" } ?? lvl
    }
}

public enum Souvenir: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case clover, kite, acorn, amber, shell, bottle, ticket, snowGlobe, bell, crystal, stardust, moonstone
    public var place: Place {
        switch self {
        case .clover, .kite: .meadow; case .acorn, .amber: .forest; case .shell, .bottle: .seaside
        case .ticket, .snowGlobe: .town; case .bell, .crystal: .mountain; case .stardust, .moonstone: .hollow
        }
    }
    public var rare: Bool { [.kite, .amber, .bottle, .snowGlobe, .crystal, .moonstone].contains(self) }
    public var title: String {
        switch self {
        case .clover: "Lucky clover"; case .kite: "Lost kite"; case .bottle: "Message bottle"; case .ticket: "Train ticket"
        case .snowGlobe: "Snow globe"; case .bell: "Goat bell"; default: rawValue.capitalized
        }
    }
}

public struct Trip: Codable, Equatable, Sendable {
    public var place: Place, friend: Bool, start: Date, end: Date, snack: Good, charm: Good?
    public func remaining(_ now: Date) -> Double { max(0, end.timeIntervalSince(now)) }
    public func progress(_ now: Date) -> Double {
        let total = end.timeIntervalSince(start)
        return total > 0 ? min(1, max(0, now.timeIntervalSince(start) / total)) : 1
    }
}

/// What she brought home.
public struct Haul: Equatable, Sendable {
    public var trip: Trip, souvenir: Souvenir, new: Bool, coins: Int
}

// MARK: - Guests

public enum Guest: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case rabbit, hedgehog, frog, robin, squirrel, owl, badger, moonHare
    public static let friendsAfter = 3
    public var title: String { self == .moonHare ? "Moon hare" : rawValue.capitalized }
    /// How to attract it.
    public var clue: String {
        switch self {
        case .rabbit: "Grow carrots or radishes"
        case .hedgehog: "Keep a mushroom in the pantry"
        case .frog: "Loves a rainy day"
        case .robin: "Put up a bird bath"
        case .squirrel: "Grow a sunflower"
        case .owl: "Light a lantern, wait for night"
        case .badger: "Comes to a cottage after dark"
        case .moonHare: "Grow a moonflower, wait for night"
        }
    }
    public var keepsake: String {
        switch self {
        case .rabbit: "Woven basket"; case .hedgehog: "Tiny teacup"; case .frog: "Lily umbrella"; case .robin: "Blue egg"
        case .squirrel: "Walnut boat"; case .owl: "Old spectacles"; case .badger: "Brass key"; case .moonHare: "Silver ribbon"
        }
    }
    public func likes(_ s: FarmState, sky: Sky, night: Bool) -> Bool {
        func grows(_ c: Crop...) -> Bool { s.plots.contains { p in p.crop.map { c.contains($0) && p.stage >= 1 } ?? false } }
        return switch self {
        case .rabbit: !night && grows(.carrot, .radish)
        case .hedgehog: s.bag[.mushroom, default: 0] > 0
        case .frog: sky == .rain
        case .robin: !night && s.items.contains(.birdBath)
        case .squirrel: !night && grows(.sunflower)
        case .owl: night && s.items.contains(.lantern)
        case .badger: night && s.denTier >= 1
        case .moonHare: night && grows(.moonflower)
        }
    }
}

/// When a guest is in the garden. Times are in app seconds, like `Visitors`.
public struct GuestVisit: Sendable {
    public private(set) var guest: Guest?
    public private(set) var greeted = false
    private var since = 0.0, next: Double?
    public static let stay = 240.0, walk = 3.0

    public init() {}

    /// Returns the guest that has just arrived, if any. `comfort` makes them come more often.
    public mutating func update(now: Double, liked: [Guest], met: [Guest: Int], calm: Bool, comfort: Int) -> Guest? {
        if next == nil { next = now + .random(in: 120...420) }
        if guest != nil {
            if now - since > Self.stay { guest = nil }
            return nil
        }
        guard now > next! else { return nil }
        // Nobody around? Look again soon, so a change in the garden is noticed.
        guard !calm, !liked.isEmpty else { next = now + 60; return nil }
        next = now + Self.stay + .random(in: 1200...3000) / (1 + 0.12 * Double(comfort))
        // Those you've seen least come first.
        let least = liked.map { met[$0, default: 0] }.min()!
        guest = liked.filter { met[$0, default: 0] == least }.randomElement()
        since = now; greeted = false
        return guest
    }

    /// Says hello. False when there's nobody, or you already did.
    public mutating func greet() -> Bool {
        guard guest != nil, !greeted else { return false }
        greeted = true
        return true
    }
    public mutating func summon() { next = 0 }

    /// 0 = still outside, 1 = at its spot.
    public func arrival(now: Double) -> Double {
        guard guest != nil else { return 0 }
        let t = now - since
        return max(0, min(1, t / Self.walk, (Self.stay - t) / Self.walk))
    }
}

// MARK: - Wishes and stickers

/// Things worth counting.
public enum Deed: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case plant, water, harvest, pet, feed, play, sell, greet, trip, focus, crow
}

/// A small daily wish.
public struct Wish: Equatable, Sendable {
    public var deed: Deed, goal: Int, reward: Int
    public var title: String {
        switch deed {
        case .plant: "Sow \(goal) seeds"; case .harvest: "Pick \(goal) crops"; case .pet: "Pet a fox \(goal) times"
        case .feed: "Give \(goal) treats"; case .play: "Play \(goal) times"; case .sell: "Sell \(goal) goods"
        case .trip: "Pack for a trip"; case .focus: "Finish a focus session"
        case .water: "Water \(goal) plots"; case .greet: "Greet a guest"; case .crow: "Chase the crow"
        }
    }
    static let pool = [Wish(deed: .plant, goal: 3, reward: 8), Wish(deed: .harvest, goal: 3, reward: 10), Wish(deed: .pet, goal: 3, reward: 6),
                       Wish(deed: .feed, goal: 2, reward: 8), Wish(deed: .play, goal: 2, reward: 8), Wish(deed: .sell, goal: 4, reward: 8),
                       Wish(deed: .trip, goal: 1, reward: 10), Wish(deed: .focus, goal: 1, reward: 12)]
    /// Three for the day, always the same three for the same date.
    static func of(day: String) -> [Wish] {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in day.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        var left = pool, out: [Wish] = []
        for _ in 0..<3 {
            h ^= h >> 29; h = h &* 0xBF58_476D_1CE4_E5B9; h ^= h >> 32
            out.append(left.remove(at: Int(h % UInt64(left.count))))
        }
        return out
    }
}

public enum Sticker: String, Codable, CaseIterable, Sendable {
    case firstHarvest, greenThumb, scarecrow, wellLoved, bestFriends, soulmates, firstTrip, explorer, treasures, goodHost, keepsakes, cottage, treehouse, decorator, focused, deepWork
    public var title: String {
        switch self {
        case .firstHarvest: "First harvest"; case .greenThumb: "Green thumb"; case .scarecrow: "Crow patrol"; case .wellLoved: "Well loved"
        case .bestFriends: "Best friends"; case .soulmates: "Soulmates"; case .firstTrip: "Bon voyage"; case .explorer: "Explorer"
        case .treasures: "Curator"; case .goodHost: "Good host"; case .keepsakes: "Old friends"; case .cottage: "Moving up"
        case .treehouse: "Top branch"; case .decorator: "Decorator"; case .focused: "In the zone"; case .deepWork: "Deep work"
        }
    }
    public var hint: String {
        switch self {
        case .firstHarvest: "Pick a crop"; case .greenThumb: "Pick 50 crops"; case .scarecrow: "Chase off 10 crows"; case .wellLoved: "Pet the foxes 100 times"
        case .bestFriends: "Reach level 5"; case .soulmates: "Reach level 10"; case .firstTrip: "A fox comes back from a trip"; case .explorer: "Get all 6 postcards"
        case .treasures: "Find all 12 souvenirs"; case .goodHost: "Meet all 8 guests"; case .keepsakes: "Get all 8 keepsakes"; case .cottage: "Build the cottage"
        case .treehouse: "Build the treehouse"; case .decorator: "Fill all 6 den spots"; case .focused: "Finish 5 focus sessions"; case .deepWork: "Finish 50 focus sessions"
        }
    }
    public var goal: Int {
        switch self {
        case .firstHarvest, .firstTrip, .cottage: 1; case .treehouse: 2; case .greenThumb, .deepWork: 50; case .scarecrow, .soulmates: 10
        case .wellLoved: 100; case .bestFriends, .focused: 5; case .explorer, .decorator: 6; case .treasures: 12; case .goodHost, .keepsakes: 8
        }
    }
    public var reward: Int {
        switch self {
        case .firstHarvest, .firstTrip: 15; case .cottage, .focused, .scarecrow: 30; case .bestFriends, .greenThumb, .goodHost, .wellLoved: 50
        case .treehouse, .decorator, .explorer: 80; case .treasures, .keepsakes, .soulmates, .deepWork: 150
        }
    }
    public func progress(_ s: FarmState) -> Int {
        let n = switch self {
        case .firstHarvest, .greenThumb: s.deeds[.harvest, default: 0]
        case .scarecrow: s.deeds[.crow, default: 0]
        case .wellLoved: s.deeds[.pet, default: 0]
        case .bestFriends, .soulmates: s.level
        case .firstTrip: s.postcards.values.reduce(0, +)
        case .explorer: s.postcards.count
        case .treasures: s.souvenirs.count
        case .goodHost: s.guests.count
        case .keepsakes: s.guests.values.filter { $0 >= Guest.friendsAfter }.count
        case .cottage, .treehouse: s.denTier
        case .decorator: s.placed.count
        case .focused, .deepWork: s.deeds[.focus, default: 0]
        }
        return min(goal, n)
    }
}

// MARK: - Focus

public struct FocusSession: Codable, Equatable, Sendable {
    public var start: Date, minutes: Int
    public static let lengths = [15, 25, 50]
    public init(start: Date, minutes: Int) { self.start = start; self.minutes = minutes }
    public var end: Date { start.addingTimeInterval(Double(minutes) * 60) }
    public func remaining(_ now: Date) -> Double { max(0, end.timeIntervalSince(now)) }
    public func progress(_ now: Date) -> Double { min(1, max(0, 1 - remaining(now) / (Double(minutes) * 60))) }
}

public struct FocusReward: Equatable, Sendable { public var minutes: Int, coins: Int, seed: Crop? }

// MARK: - Rules

extension FarmState {
    // Den

    public var den: DenTier { DenTier(rawValue: denTier) ?? .burrow }
    /// A comfier den means better naps and more guests.
    public var comfort: Int { denTier * 2 + placed.count }

    public mutating func upgradeDen() throws {
        guard let n = den.next else { throw FarmError.owned }
        try pay(n.price, level: n.level)
        denTier = n.rawValue
    }

    /// Buys it and puts it up right away.
    public mutating func buy(_ f: Furnishing) throws {
        guard !furnishings.contains(f) else { throw FarmError.owned }
        guard denTier >= f.spot.tier else { throw FarmError.needsDen(DenTier(rawValue: f.spot.tier)!.title) }
        try pay(f.price, level: 1)
        furnishings.append(f)
        placed[f.spot] = f
    }

    /// Puts it in its spot, or takes it down when it's already there.
    public mutating func place(_ f: Furnishing) throws {
        guard furnishings.contains(f) else { throw FarmError.nothing }
        placed[f.spot] = placed[f.spot] == f ? nil : f
    }

    // Trips

    /// Off she goes. `roll` is random in 0..<1 and picks the place when no charm does.
    public mutating func leave(friend: Bool, snack: Good, charm: Good? = nil, now: Date = Date(), roll: Double, speed: Double = 1) throws {
        guard trip == nil else { throw FarmError.away }
        guard focus == nil else { throw FarmError.focusing }
        guard snack.food > 0 else { throw FarmError.notFood }
        // The snack and the charm can be the same kind of thing (two mushrooms).
        guard bag[snack, default: 0] >= (charm == snack ? 2 : 1), charm.map({ bag[$0, default: 0] > 0 }) ?? true else { throw FarmError.nothing }
        var place = charm.flatMap { c in Place.allCases.first { $0.charm == c } }
        if place == nil {
            // Places she hasn't been to are three times as likely.
            let options = Place.allCases.filter { ($0.level ?? .max) <= level }
            let weights = options.map { postcards[$0] == nil ? 3.0 : 1.0 }
            var r = roll * weights.reduce(0, +)
            for (p, w) in zip(options, weights) { place = p; r -= w; if r < 0 { break } }
        }
        Self.take(&bag, snack)
        if let charm { Self.take(&bag, charm) }
        trip = Trip(place: place!, friend: friend, start: now, end: now.addingTimeInterval(place!.duration / max(1, speed)), snack: snack, charm: charm)
        tally(.trip)
    }

    /// Changed your mind: she comes home and everything you packed goes back in the pantry.
    public mutating func callBack() throws {
        guard let t = trip else { throw FarmError.nothing }
        bag[t.snack, default: 0] += 1
        if let c = t.charm { bag[c, default: 0] += 1 }
        trip = nil
    }

    /// Chance of the rare souvenir: better snacks take her further.
    static func rareChance(_ snack: Good) -> Double { min(0.6, 0.2 + Double(snack.price) / 100) }

    /// She's back, when it's time: a postcard, a souvenir and some coins.
    public mutating func comeHome(now: Date = Date(), roll: Double) -> Haul? {
        guard let t = trip, now >= t.end else { return nil }
        trip = nil
        let common = t.place.souvenirs.first { !$0.rare }!, rare = t.place.souvenirs.first { $0.rare }!
        // Once you have the common one, the odds of the missing rare one double.
        let hunting = souvenirs[common] != nil && souvenirs[rare] == nil
        let s = roll < Self.rareChance(t.snack) * (hunting ? 2 : 1) ? rare : common
        let new = souvenirs[s] == nil
        souvenirs[s, default: 0] += 1
        let found = Int(t.place.duration / 3600 * 4) + 4 + (new ? 0 : s.rare ? 25 : 10)
        coins += found
        postcards[t.place, default: 0] += 1
        if t.friend { friendCards.insert(t.place) } else { friendCards.remove(t.place) }
        unread.append(t.place)
        bond(.trip, now: now)
        let who = t.friend ? \FarmState.friend : \FarmState.kit
        self[keyPath: who].add(\.fun, 40); self[keyPath: who].add(\.food, t.snack.food)
        return Haul(trip: t, souvenir: s, new: new, coins: found)
    }

    // Guests

    /// Returns true when this visit earned its keepsake.
    @discardableResult
    public mutating func visited(by g: Guest) -> Bool {
        guests[g, default: 0] += 1
        return guests[g] == Guest.friendsAfter
    }

    public static let greetCoins = 5
    public mutating func greet(_ g: Guest) { coins += Self.greetCoins; tally(.greet) }

    // Wishes and stickers

    /// Counts something done, for wishes and stickers.
    public mutating func tally(_ d: Deed, _ n: Int = 1) { deeds[d, default: 0] += n; dayDeeds[d, default: 0] += n }

    public var wishes: [Wish] { Wish.of(day: day) }
    public func progress(_ w: Wish) -> Int { min(w.goal, dayDeeds[w.deed, default: 0]) }
    public func canGrant(_ w: Wish) -> Bool { !granted.contains(w.deed) && progress(w) >= w.goal && wishes.contains(w) }
    public static let allWishesBonus = 15

    public mutating func grant(_ w: Wish) throws {
        guard canGrant(w) else { throw FarmError.nothing }
        granted.append(w.deed)
        coins += w.reward
        if granted.count == 3 { coins += Self.allWishesBonus }
    }

    /// Hands out the stickers that are due, with their coins.
    public mutating func awardStickers() -> [Sticker] {
        let due = Sticker.allCases.filter { !stickers.contains($0) && $0.progress(self) >= $0.goal }
        for s in due { stickers.append(s); coins += s.reward }
        return due
    }

    // Focus

    public static let focusCoinsPerDay = 80

    public mutating func startFocus(minutes: Int, now: Date = Date()) throws {
        guard focus == nil else { throw FarmError.focusing }
        guard (1...180).contains(minutes) else { throw FarmError.badLength }
        focus = FocusSession(start: now, minutes: minutes)
    }

    public mutating func stopFocus() { focus = nil }

    /// Time's up: coins (up to a daily limit), friendship and maybe a seed. Tiny sessions don't count for stickers.
    public mutating func finishFocus(now: Date = Date(), roll: Double) -> FocusReward? {
        guard let f = focus, now >= f.end else { return nil }
        focus = nil
        rollDay(now)
        let c = min(f.minutes * 2 / 5, Self.focusCoinsPerDay - today["focusCoins", default: 0])
        today["focusCoins", default: 0] += c
        coins += c
        var seed: Crop?
        if f.minutes >= 15 {
            tally(.focus)
            bond(.focus, now: now)
            if roll < 0.4 {
                let kinds: [Crop] = [.carrot, .strawberry, .tomato, .pumpkin]
                seed = kinds[min(3, Int(roll / 0.4 * 4))]
                seeds[seed!, default: 0] += 1
            }
        }
        return FocusReward(minutes: f.minutes, coins: c, seed: seed)
    }
}
