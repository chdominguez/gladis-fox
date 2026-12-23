import Foundation

public enum Season: String, Codable, CaseIterable, Sendable { case spring, summer, autumn, winter }
public enum Sky: String, Codable, Sendable { case clear, rain, snow }

/// Make-believe weather, worked out from the date alone: no network, no location, and the same answer every
/// time you ask about the same hour (so hours that passed while the app was closed count too).
public enum Weather {
    public static func season(_ d: Date, southern: Bool = false, calendar: Calendar = .current) -> Season {
        let m = calendar.component(.month, from: d)
        let i = ((m % 12) / 3 + (southern ? 2 : 0)) % 4  // Dec, Jan, Feb = 0
        return [.winter, .spring, .summer, .autumn][i]
    }

    /// Showers come in two-hour blocks.
    public static func sky(_ d: Date, southern: Bool = false, calendar: Calendar = .current) -> Sky {
        let s = season(d, southern: southern, calendar: calendar)
        let chance: Double = switch s { case .spring: 0.22; case .summer: 0.08; case .autumn: 0.22; case .winter: 0.18 }
        var z = UInt64(bitPattern: Int64((d.timeIntervalSince1970 / 7200).rounded(.down))) &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        guard Double(z % 10_000) / 10_000 < chance else { return .clear }
        return s == .winter ? .snow : .rain
    }
}
