import CoreGraphics
import Foundation

// Original pixel-art fox. She is drawn from a small "rig" (body, head, legs, tail) into a tiny
// bitmap with antialiasing off, then given a 1-pixel dark outline. Displayed with nearest-neighbor
// scaling, that reads as hand-made pixel art, and every pose is just different rig numbers.

public enum Eyes: Hashable, Sendable { case open, closed, happy, wide }

public enum Emote: String, Hashable, CaseIterable, Sendable {
    case none, exclaim, question, heart, music, dots, zzz
}

public enum PoseKind: String, Hashable, CaseIterable, Sendable {
    case idle, walk, run, jump, fall, startled, sit, sleep, hang, hangMove, climb, held, wave, crouch, stretch, read, happy, bow, water, dig, eat
}

/// Something she carries in her mouth.
public enum Prop: Hashable, Sendable { case none, can, good(Good) }

/// Fur color. Kit is orange; her friend is yellow.
public enum Coat: String, Hashable, CaseIterable, Sendable { case orange, yellow }

public struct Pose: Hashable, Sendable {
    public var kind: PoseKind
    public var frame: Int
    public var facing: Int
    public var eyes: Eyes
    public var emote: Emote
    public var mouth: Bool
    public var coat: Coat
    public var outfit: Outfit
    public var prop: Prop
    public init(kind: PoseKind, frame: Int = 0, facing: Int = 1, eyes: Eyes = .open, emote: Emote = .none, mouth: Bool = false, coat: Coat = .orange,
                outfit: Outfit = Outfit(), prop: Prop = .none) {
        self.outfit = outfit; self.prop = prop
        self.kind = kind; self.frame = frame; self.facing = facing; self.eyes = eyes; self.emote = emote; self.mouth = mouth; self.coat = coat
    }
}

/// A rendered frame: the image plus its alpha, so the app can tell whether the cursor is on her.
public struct Sprite: @unchecked Sendable {
    public let image: CGImage
    public let width: Int, height: Int
    public let alpha: [UInt8]
    /// Alpha at a pixel, origin bottom-left.
    public func opaque(x: Int, y: Int) -> Bool {
        guard x >= 0, y >= 0, x < width, y < height else { return false }
        return alpha[(height - 1 - y) * width + x] > 0
    }
}

public enum Palette {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255, a])!
    }
    public static let orange = c(0xEC7A2C)
    public static let orangeDark = c(0xC75B1F)
    public static let cream = c(0xFFF1DC)
    public static let dark = c(0x3A2418)
    public static let white = c(0xFFFFFF)
    public static let sock = c(0x5C3A28)
    public static let blush = c(0xF5A3A3)
    public static let heart = c(0xE5484D)
    public static let grass = c(0x7FB069)
    public static let grassDark = c(0x5E8F4E)
    public static let earth = c(0x3B2417)
    public static let earthWarm = c(0x5A3622)
    public static let lamp = c(0xFFD27A)
    public static let red = c(0xC8473B)
    public static let wood = c(0x8B5A3C)
    public static let paper = c(0xF7E7C4)
}

/// Low-res drawing surface with antialiasing off and an outline pass.
final class Canvas {
    let w: Int, h: Int
    let ctx: CGContext
    init(w: Int, h: Int) {
        self.w = w; self.h = h
        ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: Palette.space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setAllowsAntialiasing(false); ctx.setShouldAntialias(false); ctx.interpolationQuality = .none
    }
    func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ ew: CGFloat, _ eh: CGFloat, _ col: CGColor) {
        ctx.setFillColor(col); ctx.fillEllipse(in: CGRect(x: cx - ew / 2, y: cy - eh / 2, width: ew, height: eh))
    }
    func rect(_ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat, _ col: CGColor) {
        ctx.setFillColor(col); ctx.fill(CGRect(x: x, y: y, width: rw, height: rh))
    }
    func poly(_ pts: [CGPoint], _ col: CGColor) {
        ctx.setFillColor(col); ctx.beginPath(); ctx.addLines(between: pts); ctx.closePath(); ctx.fillPath()
    }
    func line(_ a: CGPoint, _ b: CGPoint, _ width: CGFloat, _ col: CGColor) {
        ctx.setStrokeColor(col); ctx.setLineWidth(width); ctx.setLineCap(.round)
        ctx.beginPath(); ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
    }
    /// Pixel pattern, rows top to bottom, "#" = color, origin = bottom-left pixel.
    func pattern(_ rows: [String], x: Int, y: Int, _ col: CGColor) {
        for (r, row) in rows.enumerated() {
            for (cIdx, ch) in row.enumerated() where ch == "#" {
                rect(CGFloat(x + cIdx), CGFloat(y + rows.count - 1 - r), 1, 1, col)
            }
        }
    }

    /// Adds a 1-pixel dark outline around everything drawn so far.
    func outline(_ col: CGColor = Palette.dark) {
        guard let data = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return }
        let comps = col.converted(to: Palette.space, intent: .defaultIntent, options: nil)?.components ?? [0, 0, 0, 1]
        let rgb = comps.prefix(3).map { UInt8(max(0, min(255, $0 * 255))) }
        // Rows in memory are top to bottom.
        let snapshot = (0..<(w * h)).map { data[$0 * 4 + 3] }
        for y in 0..<h {
            for x in 0..<w where snapshot[y * w + x] == 0 {
                let n = (x > 0 && snapshot[y * w + x - 1] > 0) || (x < w - 1 && snapshot[y * w + x + 1] > 0)
                    || (y > 0 && snapshot[(y - 1) * w + x] > 0) || (y < h - 1 && snapshot[(y + 1) * w + x] > 0)
                if n {
                    let i = (y * w + x) * 4
                    data[i] = rgb[0]; data[i + 1] = rgb[1]; data[i + 2] = rgb[2]; data[i + 3] = 255
                }
            }
        }
    }

    func sprite() -> Sprite {
        let img = ctx.makeImage()!
        var alpha = [UInt8](repeating: 0, count: w * h)
        if let data = ctx.data?.assumingMemoryBound(to: UInt8.self) {
            for i in 0..<(w * h) { alpha[i] = data[i * 4 + 3] }
        }
        return Sprite(image: img, width: w, height: h, alpha: alpha)
    }
}

// MARK: - The rig

struct Leg { var hip: CGPoint; var angle: CGFloat; var len: CGFloat; var far: Bool }

struct Rig {
    var body = CGPoint(x: 22, y: 13), bodyAngle: CGFloat = 0, bodyLen: CGFloat = 20, bodyH: CGFloat = 10
    var head = CGPoint(x: 33, y: 20), headTilt: CGFloat = 0
    var legs: [Leg] = []
    var tailBase = CGPoint(x: 13, y: 14), tailCtrl = CGPoint(x: 5, y: 12), tailTip = CGPoint(x: 2, y: 20)
    var eyes: Eyes = .open
    var mouth = false
    var earsBack = false
    var scroll = false
    var tailFront = false
    var outfit = Outfit()
    var prop = Prop.none
    var pour: Int?

    static func standingLegs(_ a: [CGFloat] = [0, 0, 0, 0], len: CGFloat = 8.5, hipY: CGFloat = 11) -> [Leg] {
        [Leg(hip: CGPoint(x: 15.5, y: hipY), angle: a[0], len: len, far: true),
         Leg(hip: CGPoint(x: 27, y: hipY), angle: a[2], len: len, far: true),
         Leg(hip: CGPoint(x: 18.5, y: hipY), angle: a[1], len: len, far: false),
         Leg(hip: CGPoint(x: 29.5, y: hipY), angle: a[3], len: len, far: false)]
    }
}

public enum FoxStyle: String, CaseIterable, Sendable { case cozy, flame }

public struct Look: Sendable {
    public var body, bodyDark, light, tip, ink, blush, sock: CGColor
}

public enum FoxArt {
    /// Which fox: the round cozy kit, or the sleek flame fox.
    nonisolated(unsafe) public static var style: FoxStyle = .cozy { didSet { if style != oldValue { lock.lock(); cache.removeAll(); lock.unlock() } } }
    /// The coat being drawn right now (set by `render`, which runs under the cache lock).
    nonisolated(unsafe) static var coat: Coat = .orange
    static var L: Look { look(style, coat) }
    public static func look(_ style: FoxStyle, _ coat: Coat) -> Look {
        switch (style, coat) {
        case (.cozy, .orange): Look(body: Palette.orange, bodyDark: Palette.orangeDark, light: Palette.cream, tip: Palette.white, ink: Palette.dark, blush: Palette.blush, sock: Palette.sock)
        case (.cozy, .yellow): Look(body: Palette.c(0xF5C03A), bodyDark: Palette.c(0xD9961E), light: Palette.cream, tip: Palette.white, ink: Palette.dark, blush: Palette.c(0xF59A8A), sock: Palette.c(0x6E4524))
        case (.flame, .orange): Look(body: Palette.c(0xE2521D), bodyDark: Palette.c(0xB0301A), light: Palette.c(0xFFC94A), tip: Palette.c(0xFFE07A), ink: Palette.c(0x4A160C), blush: Palette.blush, sock: Palette.c(0x7A2412))
        case (.flame, .yellow): Look(body: Palette.c(0xF0AE1E), bodyDark: Palette.c(0xC97A14), light: Palette.c(0xFFE58A), tip: Palette.c(0xFFF6C2), ink: Palette.c(0x4A2A0C), blush: Palette.blush, sock: Palette.c(0x7A4A12))
        }
    }
    /// Rig units per canvas pixel and the canvas size. One canvas pixel is one "art pixel".
    /// Size of one art pixel on screen, in points. Bigger = chunkier. She stays the same size.
    nonisolated(unsafe) public static var pixelSize: Int = 2 { didSet { if pixelSize != oldValue { lock.lock(); cache.removeAll(); lock.unlock() } } }
    static var px: CGFloat { CGFloat(pixelSize) }
    public static var rigScale: CGFloat { 2.5 / px }
    public static var canvasW: Int { Int((136 / px).rounded(.up)) }
    public static var canvasH: Int { Int((100 / px).rounded(.up)) }
    static var margin: CGFloat { (8 / px).rounded() }
    /// Where her feet (or, when hanging, her grip) are, in canvas pixels.
    public static var feetAnchor: CGPoint { CGPoint(x: 24 * rigScale + margin, y: 3 * rigScale) }
    public static var gripAnchor: CGPoint { CGPoint(x: 24 * rigScale + margin, y: 38 * rigScale) }

    nonisolated(unsafe) private static var cache: [Pose: Sprite] = [:]
    private static let lock = NSLock()

    public static func sprite(_ pose: Pose) -> Sprite {
        lock.lock(); defer { lock.unlock() }
        if let s = cache[pose] { return s }
        let s = render(pose)
        if cache.count > 2000 { cache.removeAll() }
        cache[pose] = s
        return s
    }

    static func rig(for pose: Pose) -> Rig {
        var r = Rig()
        let f = CGFloat(pose.frame)
        let tau = CGFloat.pi * 2
        r.eyes = pose.eyes
        r.mouth = pose.mouth
        switch pose.kind {
        case .idle:
            let s = sin(f / 30 * tau)
            r.legs = Rig.standingLegs()
            r.tailTip.y += 1.5 * s; r.tailTip.x += 0.5 * s; r.tailCtrl.y += 0.5 * s
            if pose.eyes == .open && pose.frame % 37 == 0 { r.eyes = .closed }
            if pose.frame % 53 < 2 { r.earsBack = true }
        case .walk:
            let p = f / 8 * tau
            let a: CGFloat = 0.5
            r.legs = Rig.standingLegs([a * sin(p + .pi), a * sin(p), a * sin(p), a * sin(p + .pi)])
            let bob = abs(sin(p)) * 0.6
            r.body.y += bob; r.head.y += bob
            r.tailTip.y += sin(p) * 0.8
        case .run:
            let p = f / 6 * tau
            r.bodyLen = 22
            r.legs = Rig.standingLegs([0.9 * sin(p), 0.9 * sin(p + 0.4), 0.9 * sin(p + .pi), 0.9 * sin(p + .pi + 0.4)], len: 8)
            r.bodyAngle = 0.08 * sin(p)
            r.body.y += sin(p) * 0.8; r.head.y += sin(p + 0.5) * 0.6; r.head.x += 1
            r.tailBase = CGPoint(x: 12, y: 14); r.tailCtrl = CGPoint(x: 5, y: 15); r.tailTip = CGPoint(x: 0, y: 17 + sin(p))
            r.earsBack = true
        case .jump:
            r.bodyAngle = 0.35; r.body.y += 1; r.head = CGPoint(x: 31.5, y: 23.5); r.headTilt = 0.15
            r.legs = Rig.standingLegs([-1.1, -0.95, 1.0, 0.85], len: 8.5)
            r.tailBase = CGPoint(x: 13, y: 11); r.tailCtrl = CGPoint(x: 6, y: 8); r.tailTip = CGPoint(x: 1, y: 7)
        case .fall:
            r.bodyAngle = -0.2; r.head = CGPoint(x: 33.5, y: 18.5); r.headTilt = -0.15
            r.legs = Rig.standingLegs([0.4, 0.2, 0.6, 0.35], len: 8.5)
            r.tailBase = CGPoint(x: 13, y: 15); r.tailCtrl = CGPoint(x: 7, y: 21); r.tailTip = CGPoint(x: 4, y: 27)
        case .startled:
            r.legs = Rig.standingLegs([-1.3, -1.0, 1.3, 1.0], len: 8)
            r.head = CGPoint(x: 33, y: 21); r.eyes = .wide
            r.tailBase = CGPoint(x: 13, y: 15); r.tailCtrl = CGPoint(x: 9, y: 23); r.tailTip = CGPoint(x: 6, y: 29)
            r.mouth = true
        case .sit, .read, .wave, .happy, .eat:
            let s = sin(f / 40 * tau)
            r.body = CGPoint(x: 21, y: 12); r.bodyAngle = 1.0; r.bodyLen = 17; r.bodyH = 11
            r.head = CGPoint(x: 27.5, y: 25); r.headTilt = 0.05
            r.legs = [Leg(hip: CGPoint(x: 16, y: 8), angle: 1.45, len: 6, far: true),
                      Leg(hip: CGPoint(x: 25, y: 14), angle: 0.02, len: 11, far: true),
                      Leg(hip: CGPoint(x: 18, y: 7.5), angle: 1.5, len: 6, far: false),
                      Leg(hip: CGPoint(x: 27, y: 14), angle: -0.02, len: 11, far: false)]
            r.tailBase = CGPoint(x: 14, y: 6); r.tailCtrl = CGPoint(x: 10 - s, y: 1); r.tailTip = CGPoint(x: 31 + s, y: 3.5)
            if pose.kind == .sit, pose.eyes == .open, pose.frame % 41 == 0 { r.eyes = .closed }
            if pose.kind == .happy {
                r.eyes = .happy; r.head.y += abs(sin(f / 6 * tau)) * 0.8; r.headTilt = 0.15 * sin(f / 12 * tau)
            }
            if pose.kind == .eat {
                let chew = pose.frame % 4 < 2
                r.head.y -= chew ? 1.2 : 0.4; r.headTilt = chew ? -0.2 : -0.08; r.mouth = chew
                r.eyes = .happy
            }
            if pose.kind == .wave {
                r.legs[3] = Leg(hip: CGPoint(x: 27, y: 16), angle: .pi - 0.6 + 0.45 * sin(f / 6 * tau), len: 8, far: false)
                r.mouth = true
            }
            if pose.kind == .read {
                r.legs[1].angle = 1.25; r.legs[1].len = 8; r.legs[1].hip.y = 15
                r.legs[3].angle = 1.15; r.legs[3].len = 8; r.legs[3].hip.y = 16
                r.headTilt = -0.25; r.scroll = true
                if pose.frame % 29 == 0 { r.eyes = .closed }
            }
        case .sleep:
            let s = sin(f / 30 * tau)
            r.body = CGPoint(x: 21, y: 9.5); r.bodyLen = 22; r.bodyH = 11 + 0.6 * s
            r.head = CGPoint(x: 30.5, y: 9.5); r.headTilt = -0.3
            r.legs = []
            r.eyes = .closed
            r.tailBase = CGPoint(x: 11, y: 8); r.tailCtrl = CGPoint(x: 20, y: 1); r.tailTip = CGPoint(x: 36, y: 6)
            r.tailFront = true
        case .hang, .hangMove:
            let s = pose.kind == .hangMove ? sin(f / 8 * tau) : sin(f / 20 * tau) * 0.5
            r.body = CGPoint(x: 23 + s, y: 21); r.bodyAngle = 1.5 + 0.1 * s; r.bodyLen = 18
            r.head = CGPoint(x: 26.5, y: 30); r.headTilt = 0.25
            r.legs = [Leg(hip: CGPoint(x: 21.5 + s, y: 15), angle: 0.1 + 0.2 * s, len: 8, far: true),
                      Leg(hip: CGPoint(x: 23, y: 29), angle: .pi + 0.15 + 0.25 * s, len: 9, far: true),
                      Leg(hip: CGPoint(x: 24 + s, y: 15), angle: -0.1 - 0.2 * s, len: 8, far: false),
                      Leg(hip: CGPoint(x: 25.5, y: 29), angle: .pi - 0.15 + 0.25 * s, len: 9, far: false)]
            r.tailBase = CGPoint(x: 21.5 + s, y: 13); r.tailCtrl = CGPoint(x: 19 - 2 * s, y: 7); r.tailTip = CGPoint(x: 22 - 3 * s, y: 1)
        case .climb:
            let p = f / 6 * tau
            r.body = CGPoint(x: 24, y: 16); r.bodyAngle = .pi / 2; r.bodyLen = 18
            r.head = CGPoint(x: 26, y: 27.5); r.headTilt = 0.9
            r.legs = [Leg(hip: CGPoint(x: 24, y: 10), angle: 1.3 + 0.4 * sin(p), len: 7, far: true),
                      Leg(hip: CGPoint(x: 25, y: 21), angle: 1.9 + 0.4 * sin(p + .pi), len: 7, far: true),
                      Leg(hip: CGPoint(x: 25, y: 10), angle: 1.3 + 0.4 * sin(p + .pi), len: 7, far: false),
                      Leg(hip: CGPoint(x: 26, y: 21), angle: 1.9 + 0.4 * sin(p), len: 7, far: false)]
            r.tailBase = CGPoint(x: 22.5, y: 8); r.tailCtrl = CGPoint(x: 18, y: 4); r.tailTip = CGPoint(x: 18 + sin(p), y: -1)
        case .held:
            let s = sin(f / 20 * tau)
            r.body = CGPoint(x: 24 + s * 0.8, y: 19); r.bodyAngle = .pi / 2 + 0.08 * s; r.bodyLen = 18
            r.head = CGPoint(x: 25, y: 30); r.headTilt = 0.1
            r.legs = [Leg(hip: CGPoint(x: 22.5 + s, y: 12), angle: 0.15 * s, len: 8, far: true),
                      Leg(hip: CGPoint(x: 25, y: 22), angle: 0.25, len: 7, far: true),
                      Leg(hip: CGPoint(x: 25 + s, y: 12), angle: -0.1 * s, len: 8, far: false),
                      Leg(hip: CGPoint(x: 27, y: 22), angle: 0.35, len: 7, far: false)]
            r.tailBase = CGPoint(x: 23 + s, y: 11); r.tailCtrl = CGPoint(x: 21, y: 5); r.tailTip = CGPoint(x: 23 - 3 * s, y: 0)
            if pose.eyes == .open { r.eyes = .happy }
        case .crouch:
            let w = sin(f / 2 * .pi) * 1.0
            r.body = CGPoint(x: 21, y: 9.5); r.bodyAngle = -0.18
            r.head = CGPoint(x: 32.5, y: 13.5); r.headTilt = -0.05
            r.legs = Rig.standingLegs([-0.5, -0.4, 0.9, 1.0], len: 7, hipY: 8.5)
            r.legs[0].hip.y = 10; r.legs[2].hip.y = 10
            r.tailBase = CGPoint(x: 12, y: 12); r.tailCtrl = CGPoint(x: 7 + w, y: 18); r.tailTip = CGPoint(x: 4 + 2 * w, y: 24)
            if pose.eyes == .open { r.eyes = .wide }
        case .bow:
            // Play bow: chest down, rump and tail up, tail wagging. "Let's play!"
            let w = sin(f / 4 * tau)
            r.body = CGPoint(x: 21, y: 11); r.bodyAngle = -0.3; r.bodyLen = 21
            r.head = CGPoint(x: 32.5, y: 10); r.headTilt = 0.1
            r.legs = [Leg(hip: CGPoint(x: 14.5, y: 13), angle: -0.15, len: 10.5, far: true),
                      Leg(hip: CGPoint(x: 27, y: 8), angle: 1.35, len: 8.5, far: true),
                      Leg(hip: CGPoint(x: 17, y: 13), angle: 0.1, len: 10.5, far: false),
                      Leg(hip: CGPoint(x: 28, y: 7), angle: 1.45, len: 8.5, far: false)]
            r.tailBase = CGPoint(x: 12, y: 17); r.tailCtrl = CGPoint(x: 8 + 2 * w, y: 24); r.tailTip = CGPoint(x: 6 + 4 * w, y: 30)
            if pose.eyes == .open { r.eyes = .wide }
            r.mouth = true
        case .water:
            // Leaning over with the watering can in her mouth.
            r.legs = Rig.standingLegs()
            r.bodyAngle = -0.06; r.head.y -= 1.5; r.headTilt = -0.12
            r.tailTip.y += sin(f / 8 * tau) * 1.5
            r.pour = pose.frame
        case .dig:
            // Chest down, front paws going.
            let p = f / 6 * tau
            r.body = CGPoint(x: 21, y: 11.5); r.bodyAngle = -0.25; r.bodyLen = 21
            r.head = CGPoint(x: 32.5, y: 12.5 + sin(p * 2) * 0.6); r.headTilt = -0.3
            r.legs = [Leg(hip: CGPoint(x: 14.5, y: 13), angle: -0.1, len: 10.5, far: true),
                      Leg(hip: CGPoint(x: 27, y: 9), angle: 0.7 + 0.5 * sin(p), len: 7.5, far: true),
                      Leg(hip: CGPoint(x: 17, y: 13), angle: 0.1, len: 10.5, far: false),
                      Leg(hip: CGPoint(x: 28.5, y: 9), angle: 0.7 - 0.5 * sin(p), len: 7.5, far: false)]
            r.tailBase = CGPoint(x: 12, y: 16); r.tailCtrl = CGPoint(x: 7, y: 21); r.tailTip = CGPoint(x: 5 + 2 * sin(p), y: 27)
        case .stretch:
            r.body = CGPoint(x: 21, y: 11); r.bodyAngle = -0.3; r.bodyLen = 22
            r.head = CGPoint(x: 33, y: 9); r.headTilt = -0.1
            r.legs = [Leg(hip: CGPoint(x: 14.5, y: 13), angle: -0.2, len: 10.5, far: true),
                      Leg(hip: CGPoint(x: 27, y: 8), angle: 1.35, len: 9, far: true),
                      Leg(hip: CGPoint(x: 17, y: 13), angle: 0.1, len: 10.5, far: false),
                      Leg(hip: CGPoint(x: 28, y: 7), angle: 1.45, len: 9, far: false)]
            r.tailBase = CGPoint(x: 12, y: 17); r.tailCtrl = CGPoint(x: 8, y: 25); r.tailTip = CGPoint(x: 5, y: 31)
            r.eyes = .closed; r.mouth = true
        }
        r.outfit = pose.outfit; r.prop = pose.prop
        if style == .flame { r.bodyH *= 0.82; r.bodyLen += 1.5; r.head.x += 0.5 }
        return r
    }

    static func render(_ pose: Pose) -> Sprite {
        coat = pose.coat
        defer { coat = .orange }
        let cv = Canvas(w: canvasW, h: canvasH)
        let ctx = cv.ctx
        ctx.saveGState()
        if pose.facing < 0 { ctx.translateBy(x: 2 * (24 * rigScale + margin), y: 0); ctx.scaleBy(x: -1, y: 1) }
        ctx.saveGState()
        ctx.translateBy(x: margin, y: 0)
        ctx.scaleBy(x: rigScale, y: rigScale)
        draw(rig(for: pose), cv)
        ctx.restoreGState()
        ctx.restoreGState()
        drawEmote(pose, cv)
        cv.outline(L.ink)
        return cv.sprite()
    }

    static func draw(_ r: Rig, _ cv: Canvas) {
        for leg in r.legs where leg.far { drawLeg(leg, cv) }
        if !r.tailFront { drawTail(r, cv) }
        drawBody(r, cv)
        for leg in r.legs where !leg.far { drawLeg(leg, cv) }
        // Neck: join body front to head.
        let front = CGPoint(x: r.body.x + cos(r.bodyAngle) * r.bodyLen * 0.32, y: r.body.y + sin(r.bodyAngle) * r.bodyLen * 0.32)
        cv.line(front, CGPoint(x: r.head.x - 1, y: r.head.y - 1), 7, L.body)
        cv.ellipse(front.x + 1.5, front.y - 0.5, 5, 6, L.light)
        if r.outfit.neck == .scarf { drawScarf(from: front, to: r.head, cv) }
        drawHead(r, cv)
        if r.outfit.neck == .bowTie { drawBowTie(from: front, to: r.head, cv) }
        if r.tailFront { drawTail(r, cv) }
        if r.scroll {
            cv.rect(32, 13, 7, 8, Palette.paper)
            cv.rect(33, 18, 5, 0.8, L.bodyDark); cv.rect(33, 16, 4, 0.8, L.bodyDark); cv.rect(33, 14.3, 5, 0.8, L.bodyDark)
            cv.rect(31.5, 20.2, 8, 1.4, Palette.wood); cv.rect(31.5, 12.2, 8, 1.4, Palette.wood)
        }
    }

    static func drawLeg(_ l: Leg, _ cv: Canvas) {
        let foot = CGPoint(x: l.hip.x + sin(l.angle) * l.len, y: l.hip.y - cos(l.angle) * l.len)
        let sock = CGPoint(x: l.hip.x + sin(l.angle) * l.len * 0.7, y: l.hip.y - cos(l.angle) * l.len * 0.7)
        cv.line(l.hip, foot, 2.6, l.far ? L.bodyDark : L.body)
        cv.line(sock, foot, 2.4, L.sock)
    }

    static func drawTail(_ r: Rig, _ cv: Canvas) {
        let n = 26
        var pts: [(CGPoint, CGFloat, Bool)] = []
        for i in 0...n {
            let u = CGFloat(i) / CGFloat(n)
            let a = (1 - u) * (1 - u), b = 2 * (1 - u) * u, c = u * u
            let p = CGPoint(x: a * r.tailBase.x + b * r.tailCtrl.x + c * r.tailTip.x, y: a * r.tailBase.y + b * r.tailCtrl.y + c * r.tailTip.y)
            let rad = 1.6 + 2.7 * sin(.pi * (0.12 + 0.78 * u))
            pts.append((p, rad, u > 0.8))
        }
        if style == .flame { drawFlameTail(r, cv); return }
        if r.tailFront { for (p, rad, _) in pts { cv.ellipse(p.x, p.y, rad * 2 + 1.4, rad * 2 + 1.4, L.ink) } }
        for (p, rad, _) in pts { cv.ellipse(p.x, p.y, rad * 2, rad * 2, L.body) }
        for (p, rad, tip) in pts where tip { cv.ellipse(p.x, p.y, rad * 2, rad * 2, L.tip) }
    }

    static func drawBody(_ r: Rig, _ cv: Canvas) {
        let ctx = cv.ctx
        ctx.saveGState()
        ctx.translateBy(x: r.body.x, y: r.body.y); ctx.rotate(by: r.bodyAngle)
        let bodyRect = CGRect(x: -r.bodyLen / 2, y: -r.bodyH / 2, width: r.bodyLen, height: r.bodyH)
        cv.ellipse(0, 0, r.bodyLen, r.bodyH, L.body)
        ctx.addEllipse(in: bodyRect); ctx.clip()
        cv.ellipse(1, -r.bodyH * 0.42, r.bodyLen * 0.72, r.bodyH * 0.55, L.light)
        ctx.restoreGState()
    }

    static func drawHead(_ r: Rig, _ cv: Canvas) {
        let ctx = cv.ctx
        ctx.saveGState()
        ctx.translateBy(x: r.head.x, y: r.head.y); ctx.rotate(by: r.headTilt)
        let back: CGFloat = r.earsBack ? -1.8 : 0
        let flame = style == .flame
        // Far ear
        cv.poly([CGPoint(x: -4.8, y: 2.5), CGPoint(x: -1, y: 4), CGPoint(x: -4 + back, y: flame ? 11 : 9.5)], L.bodyDark)
        if px <= 2 { cv.poly([CGPoint(x: -4.4 + back * 0.5, y: 7), CGPoint(x: -2.9 + back * 0.5, y: 7.4), CGPoint(x: -4 + back, y: flame ? 11 : 9.5)], L.ink) }
        // Head and cheeks
        cv.ellipse(0, 0, 12, 10, L.body)
        cv.ellipse(flame ? 7 : 6.2, -1.6, flame ? 11 : 9, flame ? 4.4 : 5, L.body)
        cv.ellipse(1.8, -2.6, 9, 4.6, L.light)
        cv.ellipse(flame ? 7 : 6, -2.9, flame ? 10 : 8.5, 2.6, L.light)
        // Near ear
        cv.poly([CGPoint(x: -0.8, y: 4), CGPoint(x: 3.6, y: 3), CGPoint(x: 1.2 + back, y: flame ? 11.5 : 10)], L.body)
        cv.poly([CGPoint(x: 0.4, y: 4.5), CGPoint(x: 2.6, y: 4), CGPoint(x: 1.3 + back * 0.6, y: 7.6)], L.light)
        if px <= 2 { cv.poly([CGPoint(x: 0.4 + back * 0.7, y: 8), CGPoint(x: 2 + back * 0.7, y: 7.8), CGPoint(x: 1.2 + back, y: flame ? 11.5 : 10)], L.ink) }
        else { cv.rect(1.2 + back - px / 5, (flame ? 11.5 : 10) - px / 2.5, px / 2.5, px / 2.5, L.ink) }
        // Nose
        cv.rect(flame ? 11.4 : 9.6, -1.4, 1.7, 1.7, L.ink)
        // Eye
        switch r.eyes {
        case .open: if px > 2 { let u = px / 2.5; cv.rect(3.2, 0.2, u * 0.9, u * 1.8, L.ink) } else { cv.rect(3.1, 0.2, 1.4, 2.3, L.ink) }
        case .closed: cv.rect(2.5, 0.6, 2.6, 0.9, L.ink)
        case .happy:
            cv.rect(2.4, 0.5, 0.9, 0.9, L.ink); cv.rect(3.2, 1.3, 0.9, 0.9, L.ink); cv.rect(4.0, 0.5, 0.9, 0.9, L.ink)
        case .wide:
            cv.rect(2.8, 0.0, 2.2, 2.8, L.ink); cv.rect(3.9, 1.6, 0.8, 0.8, L.tip)
        }
        // Blush
        if !flame { cv.rect(3.6, -2.2, 1.6, 0.8, L.blush) }
        if r.mouth { cv.rect(7, -3.6, 1.8, 1, L.ink) }
        drawHeadwear(r, cv)
        ctx.restoreGState()
        if r.prop != .none { drawProp(r, cv) }
    }

    /// Flame-shaped tail: tapered to a point, layered red, orange and gold.
    static func drawFlameTail(_ r: Rig, _ cv: Canvas) {
        let base = r.tailBase
        let ctrl = CGPoint(x: base.x + (r.tailCtrl.x - base.x) * 1.25, y: base.y + (r.tailCtrl.y - base.y) * 1.25)
        let tip = CGPoint(x: base.x + (r.tailTip.x - base.x) * 1.3, y: base.y + (r.tailTip.y - base.y) * 1.3)
        let n = 30
        var pts: [(CGPoint, CGFloat)] = []
        for i in 0...n {
            let u = CGFloat(i) / CGFloat(n)
            let a = (1 - u) * (1 - u), b = 2 * (1 - u) * u, c = u * u
            let p = CGPoint(x: a * base.x + b * ctrl.x + c * tip.x, y: a * base.y + b * ctrl.y + c * tip.y)
            // Thick near the body, tapering to a flame point.
            let rad = max(0.4, 4.6 * sin(.pi * min(1, 0.25 + u * 0.95)) * (1 - u * 0.55))
            pts.append((p, rad))
        }
        if r.tailFront { for (p, rad) in pts { cv.ellipse(p.x, p.y, rad * 2 + 1.4, rad * 2 + 1.4, L.ink) } }
        for (p, rad) in pts { cv.ellipse(p.x, p.y, rad * 2, rad * 2, L.bodyDark) }
        for (p, rad) in pts.dropLast(4) { cv.ellipse(p.x, p.y + 0.6, rad * 1.3, rad * 1.3, L.body) }
        for (p, rad) in pts.dropLast(10).dropFirst(4) { cv.ellipse(p.x, p.y + 0.9, rad * 0.6, rad * 0.6, L.tip) }
    }

    static func drawEmote(_ pose: Pose, _ cv: Canvas) {
        // Above her head, in canvas pixels (not mirrored, so text reads right).
        let k = 2 / px
        func sx(_ v: Int) -> Int { Int((CGFloat(v) * k).rounded()) }
        let headX = sx(pose.facing > 0 ? 44 : 18)
        let hy = sx(pose.kind == .sleep ? 18 : 38)
        let f = pose.frame
        switch pose.emote {
        case .none: break
        case .exclaim:
            cv.pattern(["##", "##", "##", "##", "  ", "##"], x: headX, y: hy + 3, Palette.white)
        case .question:
            cv.pattern([" ### ", "#   #", "   # ", "  #  ", "     ", "  #  "], x: headX - 2, y: hy + 3, Palette.white)
        case .dots:
            for i in 0..<3 where i <= (f / 4) % 4 { cv.rect(CGFloat(headX - 3 + i * 3), CGFloat(hy + 4), 2, 2, Palette.white) }
        case .music:
            let dy = f % 10 / 5
            cv.pattern(["  ##", "  # ", "  # ", "### ", "### "], x: headX, y: hy + 3 + dy, Palette.white)
        case .heart:
            heart(cv, x: headX - 2, y: hy + 3 + (f % 10) / 4)
        case .zzz:
            let zx = sx(pose.facing > 0 ? 48 : 16)
            let kk = f % 30
            let z = ["####", "  # ", " #  ", "####"]
            cv.pattern(z, x: zx, y: sx(20) + kk / 5, Palette.white)
            if kk > 10 { cv.pattern(["###", " # ", "###"], x: zx + 5, y: sx(26) + (kk - 10) / 5, Palette.white) }
        }
        if pose.kind == .happy {
            heart(cv, x: sx(pose.facing > 0 ? 48 : 14) + (f % 20 < 10 ? 0 : 1), y: sx(34) + (f % 20) / 5)
            if f % 20 > 8 { heart(cv, x: sx(pose.facing > 0 ? 40 : 22), y: sx(38) + (f % 20 - 8) / 5) }
        }
    }

    static func heart(_ cv: Canvas, x: Int, y: Int) {
        cv.pattern([" # # ", "#####", "#####", " ### ", "  #  "], x: x, y: y, Palette.heart)
    }

    // MARK: Den

    public static let denW = 80, denH = 52
    /// The spot in the den, in den canvas pixels, where she sleeps.
    public static let denBed = CGPoint(x: 40, y: 1)
    public static let denMailbox = CGRect(x: 64, y: 0, width: 16, height: 26)

    public static func den(flagUp: Bool, lampOn: Bool) -> Sprite { den(DenScene(flagUp: flagUp, lampOn: lampOn)) }

    public static func den(_ s: DenScene) -> Sprite {
        let flagUp = s.flagUp, lampOn = s.lampOn
        let cv = Canvas(w: denW, h: denHeight(s.tier))
        // Upper floors stand behind the mound, so the entrance stays the same.
        if s.tier == .treehouse { drawTree(s, cv) }
        if s.tier.rawValue >= DenTier.cottage.rawValue { drawCottage(s, cv) }
        if s.tier == .treehouse { drawTreehouse(s, cv) }
        // Mound
        cv.ellipse(40, 0, 66, 62, Palette.grass)
        for (x, y) in [(20, 10), (27, 22), (51, 24), (60, 12), (33, 27), (45, 15), (16, 4), (64, 5)] {
            cv.rect(CGFloat(x), CGFloat(y), 2, 1, Palette.grassDark); cv.rect(CGFloat(x + 1), CGFloat(y + 1), 1, 1, Palette.grassDark)
        }
        // Entrance with a warm glow and a rug
        cv.ellipse(40, 0, 24, 38, Palette.earth)
        cv.ellipse(40, 0, 16, 26, Palette.earthWarm)
        cv.ellipse(40, 1.5, 30, 4, Palette.red)
        cv.rect(30, 1, 20, 1, Palette.cream)
        // Round window
        cv.ellipse(57, 18, 8, 8, Palette.wood)
        cv.ellipse(57, 18, 5, 5, lampOn ? Palette.lamp : Palette.earthWarm)
        // Flowers
        for (x, col) in [(14, Palette.blush), (20, Palette.white), (62, Palette.lamp), (25, Palette.lamp)] {
            cv.rect(CGFloat(x), 1, 1, 2, Palette.grassDark); cv.rect(CGFloat(x), 3, 1, 1, col)
        }
        // Lamp post
        cv.rect(6, 0, 2, 26, Palette.dark)
        cv.rect(4, 26, 6, 6, Palette.dark)
        cv.rect(5, 27, 4, 4, lampOn ? Palette.lamp : Palette.earthWarm)
        cv.rect(5, 32, 4, 1, Palette.dark)
        // Mailbox
        cv.rect(71, 0, 2, 12, Palette.wood)
        cv.rect(66, 12, 11, 6, Palette.red)
        cv.ellipse(71.5, 18, 11, 4, Palette.red)
        cv.rect(66, 13, 1, 4, Palette.dark)
        if flagUp {
            cv.rect(77, 14, 1, 10, Palette.dark); cv.rect(78, 20, 2, 4, Palette.lamp)
        } else {
            cv.rect(77, 14, 1, 2, Palette.dark); cv.rect(78, 14, 2, 2, Palette.lamp)
        }
        drawDoorAndYard(s, cv)
        cv.outline()
        if lampOn {
            cv.ellipse(7, 29, 16, 16, Palette.c(0xFFD27A, 0.22))
            cv.ellipse(57, 18, 13, 13, Palette.c(0xFFD27A, 0.18))
        }
        return cv.sprite()
    }

    /// Small fox head for the menu bar.
    public static func headIcon(_ c: Coat = .orange) -> Sprite {
        lock.lock(); defer { lock.unlock() }
        coat = c
        let cv = Canvas(w: 26, h: 22)
        var r = Rig()
        r.head = CGPoint(x: 7.5, y: 6.5)
        cv.ctx.saveGState()
        cv.ctx.scaleBy(x: 1.3, y: 1.3)
        drawHead(r, cv)
        cv.ctx.restoreGState()
        cv.outline()
        return cv.sprite()
    }

    /// The app icon's picture: Kit on a sunny hill, always in her cozy orange coat. Fills its whole square.
    public static func appIcon() -> Sprite {
        lock.lock(); defer { lock.unlock() }
        coat = .orange
        let n = 64
        let cv = Canvas(w: n, h: n)
        cv.rect(0, 0, 64, 64, Palette.c(0xA9DCF5))
        cv.rect(0, 0, 64, 34, Palette.c(0xC9EAF8))
        cv.ellipse(50, 51, 13, 13, Palette.c(0xFFDF7E))
        cv.ellipse(10, 46, 14, 5, Palette.white); cv.ellipse(14, 49, 8, 6, Palette.white)
        cv.ellipse(54, 6, 60, 36, Palette.c(0x9CCB7C))
        cv.ellipse(12, 0, 76, 32, Palette.grass)
        // Kit from the chest up, on her own layer so the outline follows her shape.
        let kit = Canvas(w: n, h: n)
        kit.poly([CGPoint(x: 15, y: 34), CGPoint(x: 38, y: 34), CGPoint(x: 41, y: 12), CGPoint(x: 43, y: -2), CGPoint(x: 7, y: -2), CGPoint(x: 9, y: 14)], L.body)
        kit.poly([CGPoint(x: 26, y: 26), CGPoint(x: 38, y: 26), CGPoint(x: 41, y: 13), CGPoint(x: 37, y: 3), CGPoint(x: 30, y: 9)], L.light)
        var r = Rig()
        r.head = CGPoint(x: 9.8, y: 12.6)
        kit.ctx.saveGState()
        kit.ctx.scaleBy(x: 2.6, y: 2.6)
        drawHead(r, kit)
        kit.ctx.restoreGState()
        kit.rect(35, 37, 2, 2, Palette.white)  // a glint in her eye
        kit.outline()
        cv.ctx.draw(kit.ctx.makeImage()!, in: CGRect(x: 0, y: 0, width: n, height: n))
        return cv.sprite()
    }
}
