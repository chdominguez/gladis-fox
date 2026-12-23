import Foundation

/// One request from the `fox` CLI to the app: a JSON object on one line over the Unix socket.
public struct FoxRequest: Codable, Equatable, Sendable {
    public var cmd: String
    public var text: String?
    public var options: [String]?
    public var freeText: Bool?
    public var timeout: Double?
    public var wait: Bool?
    public var app: String?
    public var screen: Int?
    public var emote: String?
    public var home: Bool?
    public init(cmd: String, text: String? = nil, options: [String]? = nil, freeText: Bool? = nil, timeout: Double? = nil,
                wait: Bool? = nil, app: String? = nil, screen: Int? = nil, emote: String? = nil) {
        self.cmd = cmd; self.text = text; self.options = options; self.freeText = freeText; self.timeout = timeout
        self.wait = wait; self.app = app; self.screen = screen; self.emote = emote
    }
}

/// The app's single reply, also one JSON line.
public struct FoxResponse: Codable, Equatable, Sendable {
    public var status: String
    public var answer: String?
    public var error: String?
    public var waitedS: Double?
    // `status` command
    public var state: String?
    public var position: [Double]?
    public var screen: Int?
    public var atHome: Bool?
    public var userIdleS: Double?
    public var quiet: Bool?
    public var mailbox: Int?
    public var queue: Int?
    /// The friend's state (or "off"), and the game they're playing.
    public var friend: String?
    public var game: String?
    /// The garden (`farm` command).
    public var farm: FarmReport?
    public init(status: String, answer: String? = nil, error: String? = nil) { self.status = status; self.answer = answer; self.error = error }

    public static func error(_ msg: String) -> FoxResponse { FoxResponse(status: "error", error: msg) }
    /// Statuses that mean "it worked" for the CLI's exit code.
    public var ok: Bool { ["ok", "shown", "read", "answered", "found", "arrived"].contains(status) }
}

/// What `fox farm` prints.
public struct FarmReport: Codable, Equatable, Sendable {
    public struct Bed: Codable, Equatable, Sendable {
        public var crop: String?
        public var ripe: Bool
        public var dry: Bool
        public var ripeInS: Double?
    }
    public var coins: Int, level: Int, season: String, sky: String
    public var plots: [Bed]
    public var bag: [String: Int], seeds: [String: Int]
    /// Per fox name: food, energy, fun and love, 0 to 100.
    public var needs: [String: [String: Int]]
    public struct Goal: Codable, Equatable, Sendable { public var wish: String, done: Int, of: Int }
    public var den: String, wishes: [Goal], stickers: Int, postcards: Int
    /// Seconds until a travelling fox is back, and until focus time ends.
    public var tripBackInS: Double?, focusLeftS: Double?

    public init(_ s: FarmState, season: Season, sky: Sky, foxes: [(String, Needs)], now: Date = Date()) {
        den = s.den.title.lowercased(); stickers = s.stickers.count; postcards = s.postcards.count
        wishes = s.wishes.map { Goal(wish: $0.title, done: s.progress($0), of: $0.goal) }
        tripBackInS = s.trip.map { $0.remaining(now).rounded() }; focusLeftS = s.focus.map { $0.remaining(now).rounded() }
        coins = s.coins; level = s.level; self.season = season.rawValue; self.sky = sky.rawValue
        plots = s.plots.map { Bed(crop: $0.crop?.rawValue, ripe: $0.ripe, dry: $0.dry, ripeInS: $0.crop == nil ? nil : $0.remaining.rounded()) }
        bag = Dictionary(uniqueKeysWithValues: s.bag.map { ($0.key.rawValue, $0.value) })
        seeds = Dictionary(uniqueKeysWithValues: s.seeds.map { ($0.key.rawValue, $0.value) })
        needs = Dictionary(foxes.map { ($0.0, ["food": Int($0.1.food), "energy": Int($0.1.energy), "fun": Int($0.1.fun), "love": Int($0.1.love)]) }) { a, _ in a }
    }
}

public enum FoxWire {
    public static func encoder() -> JSONEncoder {
        let e = JSONEncoder(); e.keyEncodingStrategy = .convertToSnakeCase; e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return e
    }
    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase; return d
    }
    public static func line<T: Encodable>(_ v: T) -> Data {
        var d = (try? encoder().encode(v)) ?? Data("{}".utf8); d.append(10); return d
    }
    public static var socketPath: String {
        // Another folder means another, separate fox (development).
        if let dir = ProcessInfo.processInfo.environment["FOX_HOME"], !dir.isEmpty { return dir + "/fox.sock" }
        let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/GladisFox")
        return base.appendingPathComponent("fox.sock").path
    }
}
