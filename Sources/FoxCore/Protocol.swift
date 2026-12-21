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
    public init(status: String, answer: String? = nil, error: String? = nil) { self.status = status; self.answer = answer; self.error = error }

    public static func error(_ msg: String) -> FoxResponse { FoxResponse(status: "error", error: msg) }
    /// Statuses that mean "it worked" for the CLI's exit code.
    public var ok: Bool { ["ok", "shown", "read", "answered", "found", "arrived"].contains(status) }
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
        let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/GladisFox")
        return base.appendingPathComponent("fox.sock").path
    }
}
