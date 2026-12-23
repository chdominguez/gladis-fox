import CoreGraphics
import Foundation

// Everything the garden needs drawn: beds, crops, clothes, tools, weather and visitors.

/// A snapshot of the garden to draw. Hashable so the app can skip redrawing when nothing changed.
public struct GardenScene: Hashable, Sendable {
    public struct Bed: Hashable, Sendable {
        public var crop: Crop?, stage = 0, wet = false
        public init(crop: Crop? = nil, stage: Int = 0, wet: Bool = false) { self.crop = crop; self.stage = stage; self.wet = wet }
    }
    public var beds: [Bed]
    public var decor: Set<Item> = []
    public var season: Season = .spring
    public var sky: Sky = .clear
    public var night = false
    public var pantry = 0
    /// Canvas pixels, plus the wing frame.
    public var crow: Flyer?, butterfly: Flyer?
    /// Someone visiting: x in canvas pixels, and which of two frames.
    public var guest: Guest?, guestX = 0, guestFrame = 0, guestHappy = false
    public var frame = 0
    public struct Flyer: Hashable, Sendable {
        public var x: Int, y: Int, wing: Int, facing: Int, perched: Bool
        public init(x: Int, y: Int, wing: Int, facing: Int, perched: Bool) { self.x = x; self.y = y; self.wing = wing; self.facing = facing; self.perched = perched }
    }
    public init(beds: [Bed]) { self.beds = beds }
}

extension Canvas {
    /// Multicolor pixel pattern, rows top to bottom, each letter looked up in `map`.
    func pixels(_ rows: [String], x: Int, y: Int, _ map: [Character: CGColor]) {
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() { if let col = map[ch] { rect(CGFloat(x + c), CGFloat(y + rows.count - 1 - r), 1, 1, col) } }
        }
    }
}

extension FoxArt {
    // MARK: Garden

    public static let gardenH = 52, bedW = 20, gardenLeft = 20, gardenRight = 78, bedTop = 7
    public static func gardenW(plots n: Int) -> Int { gardenLeft + n * bedW + gardenRight }
    /// Middle of a bed, in canvas pixels.
    public static func bedX(_ i: Int) -> CGFloat { CGFloat(gardenLeft + i * bedW + bedW / 2) }

    /// Where a guest sits: on the grass, just before the lantern.
    public static func guestX(plots n: Int) -> Int { gardenW(plots: n) - 31 }

    /// The color letters shared by the crops and icons.
    static let ink: [Character: CGColor] = [
        "g": Palette.grass, "G": Palette.grassDark, "r": Palette.c(0xE5484D), "R": Palette.c(0xB5303C), "o": Palette.c(0xF08A2C), "O": Palette.c(0xC9661B),
        "y": Palette.c(0xFFD257), "Y": Palette.c(0xE0A52E), "w": Palette.white, "p": Palette.c(0xF08FB0), "P": Palette.c(0xC95C86),
        "b": Palette.wood, "B": Palette.sock, "d": Palette.dark, "v": Palette.c(0xB9A6F2), "V": Palette.c(0x8672CF), "s": Palette.c(0xAFC3D6), "S": Palette.c(0x7F97B0),
        "c": Palette.cream, "u": Palette.c(0x7FC4EE),
        "a": Palette.c(0x3F8FA8), "e": Palette.c(0x9A8F88), "E": Palette.c(0x6E635E), "t": Palette.c(0xD2A06D), "T": Palette.c(0xA8754A), "n": Palette.c(0x3B4A78),
    ]

    static func cropRows(_ c: Crop, _ stage: Int) -> [String] {
        switch stage {
        case 0: return ["w  w  w"]
        case 1: return ["g   g", " g g ", "  G  ", "  G  "]
        case 2:
            switch c {
            case .radish, .carrot: return ["g  g  g", " g G g ", " gGGg  ", "  GG   "]
            case .strawberry: return ["  ggg  ", " gGgGg ", "gGwgGgg", " gGgGw "]
            case .tomato: return ["  g  ", " gGg ", "ggGg ", " gGgg", "ggGg ", "  G  ", "  G  ", "  G  "]
            case .pumpkin: return ["  gg  ggg ", " gGGggGGgg", "gGGgyyGgG ", " gg yy  g "]
            case .sunflower: return ["  gg ", " gGGg", "  GG ", "  G  ", "ggG  ", "  Ggg", "  G  ", "  G  ", "  G  ", "  G  "]
            case .moonflower: return ["  v  ", " gVg ", "  G  ", " gG  ", "  Gg ", "  G  ", "  G  "]
            }
        default:
            switch c {
            case .radish: return [" g  g  g ", " gg G gg ", "  gGGGg  ", "   GGG   ", "  ppppp  ", " ppwpppP ", " pppppPP ", "  pppPP  "]
            case .carrot: return ["g  g  g", " ggGgg ", "  gGg  ", "  GGG  ", " ooooo ", " oyooO ", " ooooO ", "  ooO  "]
            case .strawberry: return ["   gggg   ", "  gGGGGg  ", " gGggggGg ", "rGgrrggGrr", "rr ryrr ry", "rR rrrR rR", "    rR    "]
            case .tomato: return ["   gg   ", "  gGGg  ", " rrGgg  ", "rwrrgrr ", "rrrRgrwr", " RRGrrrR", " ggGgRR ", "  gGgg  ", "   G    ", "   G    "]
            case .pumpkin: return ["      GG      ", "  g   G   gg ", " gGoooGoooGg ", " ooyoooooOoo ", "ooyooOooOooOo", "ooyooOooOooOO", "oooooOooOooOO", " ooooOooOooO "]
            case .sunflower: return ["  y y y  ", " yyyyyyy ", "yyyBBByyy", " yBBbBBy ", "yyBbBBByy", " yyBBByy ", "yyyyyyyyy", "  yYyYy  ", "    G    ", " gg G    ", "  gGG gg ", "    GGg  ", "    G    ", "    G    ", "    G    "]
            case .moonflower: return ["   v   ", " v v v ", "  vwv  ", "vvwywvv", "  vwv  ", " v V v ", "   G   ", " g G   ", "  gG g ", "   Gg  ", "   G   ", "   G   "]
            }
        }
    }

    public static func garden(_ s: GardenScene) -> Sprite {
        let n = s.beds.count, W = gardenW(plots: n), bedsEnd = CGFloat(gardenLeft + n * bedW)
        let cv = Canvas(w: W, h: gardenH)
        let snowy = s.season == .winter

        if s.decor.contains(.fence) {
            // Behind the beds.
            cv.rect(CGFloat(gardenLeft), 10, bedsEnd - CGFloat(gardenLeft), 1, Palette.c(0xE8D3B0)); cv.rect(CGFloat(gardenLeft), 15, bedsEnd - CGFloat(gardenLeft), 1, Palette.c(0xE8D3B0))
            for i in 0...n {
                let x = CGFloat(gardenLeft + i * bedW) - 1
                cv.rect(x, 0, 3, 18, Palette.c(0xF3E3C6)); cv.rect(x + 1, 18, 1, 1, Palette.c(0xF3E3C6))
                if snowy { cv.rect(x, 18, 3, 1, Palette.white) }
            }
        }
        // Grass strip, and the beds.
        cv.rect(2, 0, CGFloat(W - 4), 2, Palette.grass)
        for x in stride(from: 4, to: W - 6, by: 7) { cv.rect(CGFloat(x), 2, 1, 1 + CGFloat(x % 3 == 0 ? 1 : 0), Palette.grassDark) }
        for (i, b) in s.beds.enumerated() {
            let x = CGFloat(gardenLeft + i * bedW) + 1
            cv.rect(x, 0, 18, 5, Palette.wood); cv.rect(x, 2, 18, 1, Palette.sock)
            cv.ellipse(x + 9, 5, 16, 4, b.wet ? Palette.earth : Palette.c(0x7A4D31))
            cv.rect(x + 1, 5, 16, 1, b.wet ? Palette.earth : Palette.c(0x7A4D31))
            if let c = b.crop {
                let rows = cropRows(c, b.stage), w = rows.map(\.count).max()!
                cv.pixels(rows, x: Int(x) + 9 - w / 2, y: bedTop - (b.stage == 0 ? 1 : 0), ink)
            }
            if b.wet { cv.rect(x + 3, 6, 1, 1, ink["u"]!); cv.rect(x + 14, 6, 1, 1, ink["u"]!) }
        }
        // The harvest basket (opens the garden panel).
        cv.pixels(["  bbbbbbb  ", " b       b ", " b       b ", "bbbbbbbbbbb", "bBbBbBbBbBb", " bBbBbBbBb ", " BbBbBbBbB ", " bBbBbBbBb "], x: 4, y: 0, ink)
        if s.pantry > 0 { cv.pixels([" g ", "ooo"], x: 5, y: 5, ink); cv.pixels(["g", "p"], x: 9, y: 5, ink) }
        if s.pantry > 4 { cv.pixels([" g ", "rrr", "rrr"], x: 11, y: 5, ink) }

        // Decorations on the right.
        if s.decor.contains(.scarecrow) {
            let x = Int(bedsEnd) + 2
            cv.pixels(["    yyy    ", "   yyyyy   ", " YYYYYYYYY ", "   cccccc  ", "   cdccdc  ", "   cccccc  ", "    rrrr   ", "ySSSuuuuSSSy", "y  SuuuuS  y", "    uuuu   ", "    uuuu   ", "    YyYy   ",
                       "     bb    ", "     bb    ", "     bb    ", "     bb    ", "     bb    "], x: x, y: 1, ink)
        }
        if s.decor.contains(.lantern) {
            let x = CGFloat(W - 9)
            cv.rect(x + 2, 0, 1, 24, Palette.wood); cv.rect(x - 3, 24, 6, 1, Palette.wood)
            cv.rect(x - 4, 21, 3, 1, Palette.red); cv.rect(x - 5, 16, 5, 5, s.night ? Palette.lamp : Palette.c(0xF2D9B0)); cv.rect(x - 4, 15, 3, 1, Palette.red)
        }
        let yard = Int(bedsEnd)
        if s.decor.contains(.compost) { cv.pixels(["  gGg g  ", " BgBBGgB ", "bbbbbbbbb", "BBBBBBBBB", "bbbbbbbbb", "BBBBBBBBB", "bbbbbbbbb"], x: yard + 16, y: 0, ink) }
        if s.decor.contains(.birdBath) { cv.pixels(["suuuuus", "SsssssS", "  SsS  ", "   s   ", "   s   ", "  sss  "], x: yard + 28, y: 1, ink) }
        if s.decor.contains(.beehive) { cv.pixels(["   yyy   ", "  yYyYy  ", " YYYYYYY ", " yyyyyyy ", "YYYYdYYYY", "yyydddyyy", "YYYYYYYYY", " b     b ", " b     b "], x: yard + 37, y: 0, ink) }
        if s.decor.contains(.sprinkler) {
            cv.pixels([" SsS ", "  s  ", "  s  ", "  s  ", "  s  ", "  s  "], x: gardenLeft - 3, y: 2, ink)
        }
        if let g = s.guest { cv.pixels(guestRows(g, s.guestFrame), x: s.guestX, y: 1, guestInk(g)); if s.guestHappy { heart(cv, x: s.guestX + 4, y: 17 + s.guestFrame % 2) } }
        if snowy {
            for i in 0..<n { cv.rect(CGFloat(gardenLeft + i * bedW) + 1, 4, 5, 1, Palette.white) }
            cv.rect(2, 2, 3, 1, Palette.white); cv.rect(bedsEnd + 1, 2, CGFloat(gardenRight - 6), 1, Palette.white)
        }
        if let b = s.butterfly {
            cv.pixels(b.wing % 2 == 0 ? ["pp pp", "ppdpp", " pdp "] : [" p p ", " pdp ", "  d  "], x: b.x, y: b.y, ink)
        }
        if let c = s.crow { drawCrow(c, cv) }
        cv.outline()

        // Clicks and outlines ignore light and weather.
        let solid = cv.sprite()
        if s.decor.contains(.lantern), s.night { cv.ellipse(CGFloat(W - 11), 18, 17, 17, Palette.c(0xFFD27A, 0.22)) }
        if s.sky != .clear {
            for i in 0..<(W / 4) {
                let speed = s.sky == .rain ? 5 : 1
                let x = (i * 61 + 11) % W, y = gardenH - 1 - (i * i * 7 + i * 13 + s.frame * speed) % gardenH
                if s.sky == .rain { cv.rect(CGFloat(x), CGFloat(y), 1, 3, Palette.c(0x6FB4E8, 0.85)) }
                else { cv.rect(CGFloat((x + (s.frame / 6 + i) % 3) % W), CGFloat(y), 1, 1, Palette.white) }
            }
        }
        return Sprite(image: cv.sprite().image, width: W, height: gardenH, alpha: solid.alpha)
    }

    /// The visitors on their own (for sprite sheets).
    public static func crow(wing: Int, perched: Bool) -> Sprite {
        let cv = Canvas(w: 16, h: 10)
        drawCrow(.init(x: 1, y: 1, wing: wing, facing: 1, perched: perched), cv)
        cv.outline()
        return cv.sprite()
    }
    public static func butterfly(wing: Int) -> Sprite {
        icon(wing % 2 == 0 ? ["pp pp", "ppdpp", " pdp "] : [" p p ", " pdp ", "  d  "])
    }

    static func drawCrow(_ c: GardenScene.Flyer, _ cv: Canvas) {
        let k: [Character: CGColor] = ["k": Palette.c(0x3E4257), "K": Palette.c(0x5C627D), "w": Palette.white, "y": Palette.c(0xF0A83A)]
        var rows: [String]
        if c.perched { rows = c.wing % 8 < 6 ? ["      kkk  ", "     kkwkyy", "   KKkkkk  ", " KKKKkkk   ", "kkkKkkk    ", "    y y    "] : ["           ", "      kkk  ", "   KKkkwkyy", " KKKKkkkk  ", "kkkKkkk    ", "    y y    "] }
        else if c.wing % 2 == 0 { rows = ["  KK       ", "  KKK  kkk ", "   KKKkkwkyy", "kkkkkkkkk  ", "   kkkk    "] }
        else { rows = ["       kkk ", "kkkkkkkkwkyy", "   KKKkkk  ", "  KKK      ", "  KK       "] }
        if c.facing < 0 { let w = rows.map(\.count).max()!; rows = rows.map { String($0.padding(toLength: w, withPad: " ", startingAt: 0).reversed()) } }
        cv.pixels(rows, x: c.x, y: c.y, k)
    }

    // MARK: Clothes and tools (in rig units, on the fox)

    static func drawScarf(from front: CGPoint, to head: CGPoint, _ cv: Canvas) {
        let m = CGPoint(x: front.x * 0.45 + (head.x - 1) * 0.55, y: front.y * 0.45 + (head.y - 1) * 0.55)
        var dx = head.x - 1 - front.x, dy = head.y - 1 - front.y
        let l = max(0.01, hypot(dx, dy)); dx /= l; dy /= l
        let red = Palette.c(0x3F8FA8), light = Palette.c(0x8FD0DD)
        // Across the neck, with one end hanging down.
        cv.line(CGPoint(x: m.x - dy * 3.4, y: m.y + dx * 3.4), CGPoint(x: m.x + dy * 3.4, y: m.y - dx * 3.4), 3, red)
        cv.line(CGPoint(x: m.x + 0.5, y: m.y - 2), CGPoint(x: m.x - 0.5, y: m.y - 7), 2.4, red)
        cv.rect(m.x - 1.8, m.y - 6.4, 2.6, 0.9, light)
    }

    /// Runs inside the head's own coordinates, so it follows every pose.
    static func drawHeadwear(_ r: Rig, _ cv: Canvas) {
        switch r.outfit.head {
        case .strawHat:
            cv.ellipse(0.2, 4.6, 14, 3, Palette.c(0xD9A441)); cv.ellipse(0.2, 5, 13, 2.4, Palette.c(0xF2CC6B))
            cv.ellipse(0, 7, 7.5, 6, Palette.c(0xF2CC6B)); cv.rect(-3.6, 5.2, 7.4, 1.4, Palette.red)
        case .flower:
            let c = CGPoint(x: -1.6, y: 4.6)
            for (dx, dy) in [(1.5, 0.0), (-1.5, 0.0), (0.0, 1.5), (0.0, -1.5)] { cv.ellipse(c.x + dx, c.y + dy, 2.2, 2.2, Palette.c(0xF08FB0)) }
            cv.ellipse(c.x, c.y, 1.7, 1.7, Palette.lamp)
        case .beanie:
            cv.ellipse(0, 5.6, 10, 8, ink["a"]!); cv.rect(-5, 3.6, 10, 1.8, Palette.white); cv.ellipse(0, 10, 3, 3, Palette.white)
        case .crown:
            cv.poly([CGPoint(x: -4, y: 4), CGPoint(x: -4.6, y: 9.5), CGPoint(x: -2, y: 7), CGPoint(x: 0, y: 10.5), CGPoint(x: 2, y: 7), CGPoint(x: 4.6, y: 9.5), CGPoint(x: 4, y: 4)], ink["y"]!)
            cv.rect(-4, 4, 8, 1.2, ink["Y"]!); cv.rect(-0.8, 5.4, 1.6, 1.6, Palette.heart)
        default: break
        }
    }

    static func drawBowTie(from front: CGPoint, to head: CGPoint, _ cv: Canvas) {
        let m = CGPoint(x: front.x * 0.5 + (head.x - 1) * 0.5 + 1, y: front.y * 0.5 + (head.y - 1) * 0.5 - 1)
        cv.poly([m, CGPoint(x: m.x - 3.6, y: m.y + 2.4), CGPoint(x: m.x - 3.6, y: m.y - 2.4)], Palette.heart)
        cv.poly([m, CGPoint(x: m.x + 3.6, y: m.y + 2.4), CGPoint(x: m.x + 3.6, y: m.y - 2.4)], Palette.heart)
        cv.ellipse(m.x, m.y, 1.8, 1.8, ink["R"]!)
    }

    static func drawProp(_ r: Rig, _ cv: Canvas) {
        // Hanging from her mouth.
        let a = r.headTilt
        let m = CGPoint(x: r.head.x + cos(a) * 9 + sin(a) * 3.5, y: r.head.y + sin(a) * 9 - cos(a) * 3.5)
        switch r.prop {
        case .none: break
        case .can:
            let col = Palette.c(0x7F97B0), light = Palette.c(0xAFC3D6)
            cv.rect(m.x - 2.6, m.y - 0.8, 5, 0.9, col)
            if let f = r.pour {
                cv.poly([CGPoint(x: m.x - 3, y: m.y - 1), CGPoint(x: m.x + 2.6, y: m.y - 2.6), CGPoint(x: m.x + 1, y: m.y - 7), CGPoint(x: m.x - 4.4, y: m.y - 5.4)], light)
                cv.line(CGPoint(x: m.x + 1.4, y: m.y - 5.6), CGPoint(x: m.x + 5, y: m.y - 5.4), 1.2, col)
                for i in 0..<3 {
                    let d = CGFloat((f + i * 3) % 8)
                    cv.rect(m.x + 4.6 + CGFloat(i) * 0.9, max(3, m.y - 7 - d), 0.8, 1.2, Palette.c(0x6FB4E8))
                }
            } else {
                cv.rect(m.x - 3, m.y - 6, 5.6, 5, light); cv.rect(m.x - 3, m.y - 6, 5.6, 0.9, col)
                cv.line(CGPoint(x: m.x + 2.4, y: m.y - 4.6), CGPoint(x: m.x + 5, y: m.y - 1.8), 1.2, col)
            }
        case .good(let g):
            // Icons are in whole pixels: draw them in canvas space.
            let ctx = cv.ctx, p = m.applying(ctx.ctm)
            ctx.saveGState()
            ctx.concatenate(ctx.ctm.inverted())
            let rows = iconRows(g), w = rows.map(\.count).max()!
            cv.pixels(rows, x: Int(p.x) - w / 2, y: Int(p.y) - rows.count + 2, ink)
            ctx.restoreGState()
        }
    }

    // MARK: Icons

    static func iconRows(_ g: Good) -> [String] {
        switch g {
        case .radish: return [" g g ", "  G  ", " ppp ", "pwppP", "pppPP", " wPP ", "  w  "]
        case .carrot: return ["g g g", " gGg ", " ooo ", " oyO ", " ooO ", "  o  ", "  o  "]
        case .strawberry: return [" gGg ", "ggGgg", "ryrrr", "rrryR", " rrR ", "  R  "]
        case .tomato: return ["  G  ", " gGg ", "rrgrr", "rwrrR", "rrrRR", " RRR "]
        case .pumpkin: return ["   G   ", " ooGoo ", "oyoOooO", "oyoOooO", "oooOooO", " ooOoO "]
        case .sunflower: return [" y y y ", "yyyyyyy", " yBBBy ", "yyBbByy", " yBBBy ", "yyyyyyy", " y y y "]
        case .moonflower: return ["  v v  ", " vvwvv ", "vvwywvv", " vvwvv ", "  v v  ", "   G   ", "  gG   "]
        case .mushroom: return ["  rrr  ", " rwrrr ", "rrrrwrR", "RrrrrRR", "  ccc  ", "  ccc  "]
        case .honey: return [" bbbbb ", " ccccc ", "yyyyyyY", "ywwwwyY", "ywoowyY", "yyyyyyY", " yyyyY "]
        case .feather: return ["     SS", "   sSs ", "  sSs  ", " sSss  ", " Sss   ", "S      "]
        }
    }

    static func icon(_ rows: [String]) -> Sprite {
        let w = rows.map(\.count).max()!, side = max(w, rows.count) + 2
        let cv = Canvas(w: side, h: side)
        cv.pixels(rows, x: (side - w) / 2, y: (side - rows.count) / 2, ink)
        cv.outline()
        return cv.sprite()
    }
    public static func icon(_ g: Good) -> Sprite { icon(iconRows(g)) }
    public static func icon(_ i: Item) -> Sprite {
        switch i {
        case .flower: icon(["  p  ", " pyp ", "pyYyp", " pyp ", "  p  "])
        case .scarf: icon([" uuuuu ", "uSSSSSu", " uuuuu ", "   Su  ", "   uu  ", "   wu  ", "   uu  "])
        case .strawHat: icon(["   yyy   ", "  yyyyy  ", "  rrrrr  ", "yyyyyyyyy", " YYYYYYY "])
        case .fence: icon([" c   c ", "ccc ccc", "ccccccc", "ccc ccc", "ccccccc", "ccc ccc"])
        case .lantern: icon(["  d  ", " ddd ", " yyy ", " ywy ", " yyy ", " ddd "])
        case .birdBath: icon(["suuuuus", "SsssssS", "  SsS  ", "   s   ", "   s   ", "  sss  "])
        case .compost: icon(["  gGg g  ", " BgBBGgB ", "bbbbbbbbb", "BBBBBBBBB", "bbbbbbbbb", "BBBBBBBBB", "bbbbbbbbb"])
        case .sprinkler: icon(["u u u u", " u   u ", "u SsS u", "   s   ", "   s   ", "   s   ", "  sss  "])
        case .beehive: icon(["   yyy   ", "  yYyYy  ", " YYYYYYY ", " yyyyyyy ", "YYYYdYYYY", "yyydddyyy", "YYYYYYYYY"])
        case .bowTie: icon(["rr   rr", "rrrRrrr", "rrRRRrr", "rrrRrrr", "rr   rr"])
        case .beanie: icon(["   ww   ", "   ww   ", "  aaaa  ", " auauau ", " aaaaaa ", "wwwwwwww"])
        case .crown: icon(["y  y  y", "yy y yy", "yyyyyyy", "yryuryy", "YYYYYYY"])
        case .scarecrow: icon(["  yyy  ", " YYYYY ", "  ccc  ", "yuuuuuy", "  uuu  ", "   b   ", "   b   "])
        }
    }
    public static let coinIcon = icon([" yyy ", "ywyYy", "yyyYy", "yyyYy", " YYY "])
    public static let heartIcon = icon([" r r ", "rwrrr", "rrrrR", " rrR ", "  R  "])
    public static let plotIcon = icon(["   g   ", "  gGg  ", "BBBGBBB", "bbbbbbb", "BBBBBBB", "bbbbbbb"])
}
