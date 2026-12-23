import CoreGraphics
import Foundation

// Everything the bigger goals need drawn: the growing den, guests, postcards, souvenirs, stickers and menu icons.

/// A snapshot of the den to draw.
public struct DenScene: Hashable, Sendable {
    public var tier: DenTier = .burrow
    public var placed: [Spot: Furnishing] = [:]
    public var flagUp = false, lampOn = false
    public init(tier: DenTier = .burrow, placed: [Spot: Furnishing] = [:], flagUp: Bool = false, lampOn: Bool = false) {
        self.tier = tier; self.placed = placed; self.flagUp = flagUp; self.lampOn = lampOn
    }
}

extension FoxArt {
    // MARK: Den

    /// The den grows upwards only, so the bed and the mailbox never move.
    public static func denHeight(_ t: DenTier) -> Int { switch t { case .burrow: denH; case .cottage: 72; case .treehouse: 112 } }

    static func drawCottage(_ s: DenScene, _ cv: Canvas) {
        let wall = Palette.c(0xF3E3C6), glass = s.lampOn ? Palette.lamp : Palette.c(0x8FB8CF)
        // Walls sit on the mound.
        cv.rect(22, 24, 36, 20, wall)
        for x in [22, 39, 56] { cv.rect(CGFloat(x), 24, 2, 20, Palette.wood) }
        cv.rect(22, 24, 36, 2, Palette.wood)
        // Two windows.
        for x in [27, 45] {
            cv.rect(CGFloat(x) - 1, 30, 10, 10, Palette.wood); cv.rect(CGFloat(x), 31, 8, 8, glass)
            cv.rect(CGFloat(x) + 3.5, 31, 1, 8, Palette.wood); cv.rect(CGFloat(x), 34.5, 8, 1, Palette.wood)
        }
        // Roof, with rows of tiles.
        if s.placed[.roof] == .chimney {
            cv.rect(48, 48, 6, 17, Palette.c(0xB5654A)); cv.rect(47, 64, 8, 2, Palette.c(0x8E4A35))
        }
        cv.poly([CGPoint(x: 16, y: 43), CGPoint(x: 40, y: 64), CGPoint(x: 64, y: 43)], Palette.red)
        for (y, inset) in [(47, 6), (52, 12), (57, 18)] { cv.rect(CGFloat(16 + inset), CGFloat(y), CGFloat(48 - inset * 2), 1, Palette.c(0xA63A30)) }
        cv.rect(15, 42, 50, 2, Palette.c(0xA63A30))
        cv.ellipse(40, 51, 6, 6, Palette.wood); cv.ellipse(40, 51, 4, 4, glass)
        if s.placed[.roof] == .weathervane { cv.pixels(["  rr   ", " rrrr y", "rrrrrry", "  s   y", "sssssss", "  s    ", "  s    "], x: 17, y: 47, ink) }
        switch s.placed[.window] {
        case .windChime: cv.pixels(["bbbbb", "s s s", "s s s", "u s u", "  u  "], x: 60, y: 36, ink)
        default: break
        }
    }

    static func drawTree(_ s: DenScene, _ cv: Canvas) {
        // Trunk behind everything, then the crown of leaves.
        cv.poly([CGPoint(x: 28, y: 20), CGPoint(x: 33, y: 80), CGPoint(x: 47, y: 80), CGPoint(x: 52, y: 20)], Palette.wood)
        cv.rect(36, 40, 1, 36, Palette.sock); cv.rect(43, 44, 1, 32, Palette.sock)
        let leaf = Palette.grass, dark = Palette.grassDark
        for (x, y, w, h) in [(18, 74, 28, 22), (62, 74, 28, 22), (26, 88, 30, 24), (54, 88, 30, 24), (40, 94, 36, 24)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            cv.ellipse(x, y - 1.5, w, h, dark); cv.ellipse(x, y + 0.5, w - 1, h - 2, leaf)
        }
        for (x, y) in [(12, 77), (22, 92), (31, 99), (50, 100), (61, 90), (67, 78), (20, 70), (59, 69)] { cv.rect(CGFloat(x), CGFloat(y), 3, 1, dark); cv.rect(CGFloat(x + 1), CGFloat(y + 1), 1, 1, dark) }
    }

    static func drawTreehouse(_ s: DenScene, _ cv: Canvas) {
        let glass = s.lampOn ? Palette.lamp : Palette.c(0x8FB8CF)
        // A cabin up in the leaves.
        cv.rect(24, 72, 32, 2, Palette.sock)
        cv.rect(28, 74, 24, 13, Palette.c(0xC98F5E))
        for y in [77, 80, 83] { cv.rect(28, CGFloat(y), 24, 1, Palette.c(0xA8754A)) }
        cv.poly([CGPoint(x: 24, y: 86), CGPoint(x: 40, y: 98), CGPoint(x: 56, y: 86)], Palette.c(0x3F8FA8)); cv.rect(24, 86, 32, 1, Palette.c(0x2F6F84))
        cv.ellipse(40, 80.5, 9, 9, Palette.wood); cv.ellipse(40, 80.5, 6, 6, glass)
        // Rope ladder to the cottage roof.
        for y in stride(from: 64, to: 72, by: 3) { cv.rect(30, CGFloat(y), 5, 1, Palette.c(0xE8D3B0)) }
        cv.rect(30, 60, 1, 13, Palette.c(0xE8D3B0)); cv.rect(34, 60, 1, 13, Palette.c(0xE8D3B0))
        switch s.placed[.branch] {
        case .fairyLights:
            for i in 0..<12 {
                let x = 9 + i * 6 - i / 2, y = 68 - Int(3 * sin(Double(i) * 1.1))
                cv.rect(CGFloat(x), CGFloat(y), 2, 2, [Palette.lamp, Palette.heart, Palette.c(0x7FC4EE)][i % 3])
            }
        case .swing: cv.pixels(["t   t", "t   t", "t   t", "t   t", "t   t", "t   t", "t   t", "t   t", "t   t", "bbbbb"], x: 67, y: 56, ink)
        default: break
        }
        switch s.placed[.crown] {
        case .telescope: cv.pixels(["       aa", "     aaua", "   aaaa  ", " yyaa    ", "  b b    ", " b   b   "], x: 42, y: 97, ink)
        case .flag: cv.pixels(["brrr  ", "brrrrr", "brwrr ", "brrrrr", "brrr  ", "b     ", "b     ", "b     "], x: 40, y: 98, ink)
        default: break
        }
    }

    static func drawDoorAndYard(_ s: DenScene, _ cv: Canvas) {
        switch s.placed[.door] {
        case .wreath: cv.pixels([" rwrwr ", "wG   Gr", "r     w", "w     r", "rG   Gw", " wryrw ", "  y y  "], x: 37, y: 19, ink)
        case .bunting:
            cv.pixels(["ccccccccccccccccccccc", "rrr yyy uuu rrr yyy u", " r   y   u   r   y   "], x: 30, y: 21, ink)
        default: break
        }
        if s.placed[.window] == .flowerBox {
            for x in [25, 45] { cv.pixels(["p y p r y ", "gGgGgGgGgG", "bbbbbbbbbb", "BBBBBBBBBB"], x: x, y: 28, ink) }
        }
        switch s.placed[.yard] {
        case .gnome: cv.pixels(["   r   ", "  rrr  ", "  rrr  ", " rrrrr ", " ccccc ", " cdcdc ", "  www  ", " awwwa ", " aawaa ", " ddddd "], x: 55, y: 1, ink)
        case .toadstools: cv.pixels(["  rrr    ", " rwrwr   ", "rrrrrrpp ", "  c  ppwp", "  c   c  ", "  c   c  "], x: 54, y: 1, ink)
        default: break
        }
    }

    // MARK: Guests

    static func guestInk(_ g: Guest) -> [Character: CGColor] {
        var k = ink
        switch g {
        case .rabbit: k["1"] = Palette.c(0xC9AE93); k["2"] = Palette.c(0xA98C70)
        case .hedgehog: k["1"] = Palette.c(0x8A6A52); k["2"] = Palette.c(0x62483A)
        case .frog: k["1"] = Palette.c(0x7CC05A); k["2"] = Palette.c(0x559440)
        case .robin: k["1"] = Palette.c(0x8C7360); k["2"] = Palette.c(0x6B5548)
        case .squirrel: k["1"] = Palette.c(0xB5633A); k["2"] = Palette.c(0x8C4828)
        case .owl: k["1"] = Palette.c(0xA98560); k["2"] = Palette.c(0x7D5F43)
        case .badger: k["1"] = Palette.c(0x7C7F8C); k["2"] = Palette.c(0x4A4C58)
        case .moonHare: k["1"] = Palette.c(0xDCE4FA); k["2"] = Palette.c(0xA8B6E4)
        }
        return k
    }

    /// Facing left, towards the beds.
    static func guestRows(_ g: Guest, _ frame: Int) -> [String] {
        let blink = frame % 2 == 1
        let rows: [String]
        switch g {
        case .rabbit, .moonHare:
            rows = ["  1 1       ", "  1p1p      ", "  1p1p      ", "  1111      ", " 111111     ", " 1d1111 111 ", "p11111111111", " wwwww111111", "   111111112", "   1112111ww", "  11w 1112w ", "  ww  1111  "]
        case .hedgehog:
            rows = ["     2 2 2   ", "   212121212 ", "  21212121212", " cc1212121212", " cdc121212121", "dcccc12121212", " cccccc21212 ", "   t t   t t "]
        case .frog:
            rows = [" 11   11   ", "1wd1 1wd1  ", "111111111  ", "1111111111 ", "1dddddd1112", " cccccc1112", " 1ccccc1122", "11 11  1111"]
        case .robin:
            rows = ["   111    ", "  1d111   ", "yy111111  ", "  rr11112 ", "  rrr11122", "  rrrr11 2", "   www    ", "   Y Y    "]
        case .squirrel:
            rows = ["        111 ", "  1  1 1111 ", "  1111 11211", " 1d111 1 211", "111111   211", " 11111  1211", "  ccc11 121 ", " ccc1111121 ", " bcc111112  ", "  cc1111    ", "  11 111    "]
        case .owl:
            rows = ["1       1", "111111111", "1www1www1", "1wdw1wdw1", "1www1www1", "1111y1111", "121ccc121", "221ccc122", "221ccc122", " 211c112 ", "  y   y  "]
        case .badger:
            rows = ["  w2  w2       ", " www22w2w      ", " w22ww22w1111  ", "w2d2w2d2w11111 ", "ww22ww22w111111", " wwwwwww1111112", "  dwwww11111112", "   2221111112  ", "   22 22  22 22"]
        }
        return blink ? rows.map { $0.replacingOccurrences(of: "d", with: "2") } : rows
    }

    public static func icon(_ g: Guest) -> Sprite { icon(guestRows(g, 0), guestInk(g)) }

    // MARK: Icons

    static func icon(_ rows: [String], _ map: [Character: CGColor]) -> Sprite {
        let w = rows.map(\.count).max()!, side = max(w, rows.count) + 2
        let cv = Canvas(w: side, h: side)
        cv.pixels(rows, x: (side - w) / 2, y: (side - rows.count) / 2, map)
        cv.outline()
        return cv.sprite()
    }

    public static func icon(_ f: Furnishing) -> Sprite {
        switch f {
        case .gnome: icon(["   r   ", "  rrr  ", " rrrrr ", " cdcdc ", "  www  ", " awwwa ", " aawaa ", " ddddd "])
        case .toadstools: icon(["  rrr    ", " rwrwr   ", "rrrrrrpp ", "  c  ppwp", "  c   c  ", "  c   c  "])
        case .wreath: icon([" gGgrg ", "rG   Gg", "g     G", "g     r", "gG   Gg", " gryrG ", "  y y  "])
        case .bunting: icon(["ccccccccccc", "rrr yyy uuu", "rrr yyy uuu", " r   y   u "])
        case .flowerBox: icon(["p y p r", "ppyyprr", "gGgGgGg", "bbbbbbb", "BBBBBBB"])
        case .windChime: icon(["   b   ", "bbbbbbb", "s  s  s", "s  s  s", "u  s  u", "   u   "])
        case .weathervane: icon(["  rr   ", " rrrr y", "rrrrrry", "   s   ", "sssssss", "   s   ", "   s   "])
        case .chimney: icon([" s ss  ", "  s    ", "RRRRRRR", " rrrrr ", " rRrrr ", " rrrRr ", " rrrrr "])
        case .fairyLights: icon(["b       b", " b     b ", " ybb bbr ", " y  b  r ", "    u    ", "    u    "])
        case .swing: icon(["bbbbbbb", " t   t ", " t   t ", " t   t ", " t   t ", " rrrrr "])
        case .telescope: icon(["      aa", "    aaua", "  aaaa  ", "yyaa    ", "  bb    ", " b  b   ", "b    b  "])
        case .flag: icon(["brrr  ", "brrrrr", "brwrr ", "brrrrr", "b     ", "b     ", "b     "])
        }
    }

    public static func icon(_ s: Souvenir) -> Sprite {
        switch s {
        case .clover: icon([" gg gg ", "ggggggg", " ggGgg ", "ggGGGgg", " gg gg ", "   G   ", "  G    "])
        case .kite: icon(["   r   ", "  rry  ", " rrryy ", "rrrryyy", " uuupp ", "  uup  ", "   u   ", "  t    ", "   t   "])
        case .acorn: icon(["   B   ", " BBBBB ", "BbBbBbB", " ttttt ", " twttT ", "  ttT  ", "   T   "])
        case .amber: icon(["  yyy  ", " yyoyy ", "ywodooy", "yooddoo", " oodoO ", "  OOO  "])
        case .shell: icon(["   p   ", " pcpcp ", "pcpcpcp", "pcpcpcp", " pcpcp ", "  PPP  "])
        case .bottle: icon(["   b   ", "   u   ", "  uuu  ", " uwccu ", " uwccu ", " uuccu ", "  uuu  "])
        case .ticket: icon(["ccccccccc", "cRRRcRRcc", " ccccccc ", "cRRcRRRcc", "ccccccccc"])
        case .snowGlobe: icon(["  uuu  ", " uwuuu ", "uuugwuu", "uugGguu", "uwwwwwu", " BBBBB ", "bbbbbbb"])
        case .bell: icon(["   b   ", "  yyy  ", " ywyyY ", " yyyyY ", " yyyyY ", "yyyyyYY", "   d   "])
        case .crystal: icon(["   v   ", "  vwv  ", " vwvVv ", " vwvVV ", "vvwvVV ", "vwvVVVV", " eEeEe "])
        case .stardust: icon(["   y   ", "   y   ", " yywyy ", "  yyy  ", " yy yy ", "u  v  u", " v   v "])
        case .moonstone: icon(["  ww   ", " wwu   ", "wwu    ", "wwu   w", "wwuu ww", " wwwwu ", "  wuu  "])
        }
    }

    public static func icon(_ s: Sticker) -> Sprite {
        switch s {
        case .firstHarvest: icon(Good.radish); case .greenThumb: icon(Good.pumpkin); case .scarecrow: icon(Item.scarecrow); case .wellLoved: pawIcon
        case .bestFriends: heartIcon; case .soulmates: icon([" rr   pp ", "rrrr pppp", "rrrrrpppp", " rrrppppp", "  rrpppp ", "   rppp  ", "    pp   "])
        case .firstTrip: packIcon; case .explorer: icon(["   ddd   ", "  dcccd  ", " dccrccd ", " dcrrccd ", " dccuucd ", " dccuccd ", "  dcccd  ", "   ddd   "])
        case .treasures: icon(Souvenir.crystal); case .goodHost: icon(Guest.rabbit); case .keepsakes: icon(Guest.owl)
        case .cottage: denIcon; case .treehouse: icon(["  gGggg  ", " gggggGg ", "gGgbbbggg", "gggbybgGg", " ggbbbgg ", "   BbB   ", "    b    ", "   bbb   "])
        case .decorator: icon(Furnishing.fairyLights); case .focused: focusIcon; case .deepWork: icon(Item.crown)
        }
    }

    public static func icon(_ e: Deed) -> Sprite {
        switch e {
        case .plant: plotIcon; case .water: waterIcon; case .harvest: bagIcon; case .pet: pawIcon; case .feed: icon(Good.strawberry)
        case .play: ballIcon; case .sell: coinIcon; case .greet: icon(Guest.rabbit); case .trip: packIcon; case .focus: focusIcon
        case .crow: icon(Good.feather)
        }
    }

    // Menu icons.
    public static let sunIcon = icon(["y  y  y", " yyyyy ", " ywyyY ", "yyyyyYy", " yyyYY ", " yYYYy ", "y  y  y"])
    public static let gardenIcon = icon([" gg gg  ", "gGgggGg ", " gGGGg  ", "   G    ", "  bGbb  ", " bbbbbb ", "BbBbBbBb"])
    public static let denIcon = icon(["    r    ", "   rrr   ", "  rrrrr  ", " rrrrrrr ", "  ccccc  ", "  cbbyc  ", "  cbbcc  ", "  cbbcc  "])
    public static let packIcon = icon(["  bbb  ", " oooOO ", "oooooOO", "obbbbbO", "oooyoOO", "ocooocO", " ooooO "])
    public static let shopIcon = icon(["rrwwrrwwr", "rrwwrrwwr", "r w r w r", " b     b ", " bgoyrpb ", " bbbbbbb ", " BBBBBBB "])
    public static let bagIcon = icon(["  bbbbb  ", " b     b ", "bgorroogb", "bbbbbbbbb", "bBbBbBbBb", " bBbBbBb ", " BbBbBbB "])
    public static let albumIcon = icon(["aaaaaaaa", "auuuuuac", "auyyuuac", "auygguac", "aggggga ", "aaaaaaac", " ccccccc"])
    public static let foodIcon = icon(["   bG  ", "   b   ", " rrrrr ", "rwrrrrR", "rrrrrrR", "rrrrrRR", " rrRRR "])
    public static let energyIcon = icon(["  vv   ", " vv  ww", "vvv   w", "vvv  w ", "vvvv ww", " vvvvv ", "  vvv  "])
    public static let ballIcon = icon(["  rrr  ", " rrrww ", "rrrwwwu", "rrwwwuu", "wwwwuuu", " wwuuu ", "  uuu  "])
    public static let pawIcon = icon([" oo oo ", " oo oo ", "o     o", "ooooooo", " ooooo ", " ooooo ", "  o o  "])
    public static let waterIcon = icon(["   u   ", "   u   ", "  uuu  ", " uuuuu ", " uwuua ", " uuuaa ", "  aaa  "])
    public static let focusIcon = icon(["bbbbbbb", " cyyyc ", "  yyy  ", "   y   ", "  cyc  ", " cyyyc ", "bbbbbbb"])
    public static let giftIcon = icon([" y y y ", "  yyy  ", "rrryrrr", "rrryrrr", "RRRyRRR", "rrryrrr", "rrryrrr"])
    public static let lockIcon = icon(["  sss  ", " s   s ", " s   s ", "yyyyyyy", "yyydyyy", "yyydyyY", "YYYYYYY"])
    public static let checkIcon = icon(["      g", "     gg", "g   gg ", "gg gg  ", " ggg   ", "  g    "])
    public static let clockIcon = icon(["  ccc  ", " cwdwc ", "cwwdwwc", "cwwddwc", "cwwwwwc", " cwwwc ", "  ccc  "])
    public static let callIcon = icon([" y     ", "yyy  y ", " y  yyy", "   oooo", "  ooooo", " ooooo ", "ooooo  "])
    public static let moonIcon = icon(["  yyy  ", " yyy   ", "yyy    ", "yyy    ", "yyyy  y", " yyyyy ", "  yyy  "])
    public static let mailIcon = icon(["ccccccccc", "cRcccccRc", "ccRcccRcc", "cccRcRccc", "ccccRcccc", "ccccccccc"])

    // MARK: Postcards

    public static let cardW = 96, cardH = 62

    /// A little picture of one of the foxes somewhere nice.
    public static func postcard(_ p: Place, friend: Bool, outfit: Outfit = Outfit()) -> Sprite {
        let W = CGFloat(cardW), H = CGFloat(cardH)
        let cv = Canvas(w: cardW, h: cardH)
        func c(_ v: UInt32) -> CGColor { Palette.c(v) }
        func stars(_ n: Int, _ col: CGColor) { for i in 0..<n { cv.rect(CGFloat((i * 37 + 9) % 94), CGFloat(30 + (i * 23 + 5) % 30), 1, 1, col) } }
        switch p {
        case .meadow:
            cv.rect(0, 0, W, H, c(0xA9DBF5)); cv.ellipse(78, 50, 13, 13, c(0xFFE07A))
            cv.ellipse(18, 50, 18, 6, Palette.white); cv.ellipse(26, 53, 14, 6, Palette.white)
            cv.ellipse(20, 10, 80, 34, c(0x9CCB7A)); cv.ellipse(76, 6, 90, 34, c(0x8BBF69)); cv.rect(0, 0, W, 12, Palette.grass)
            for i in 0..<16 { let x = CGFloat((i * 29 + 5) % 94), y = CGFloat(2 + (i * 7) % 14); cv.rect(x, y, 1, 2, Palette.grassDark); cv.rect(x - 1, y + 2, 3, 1, [c(0xF08FB0), c(0xFFD257), Palette.white][i % 3]) }
        case .forest:
            cv.rect(0, 0, W, H, c(0xCFE6C8))
            for i in 0..<9 { let x = CGFloat(i * 12 + 1); cv.rect(x, 0, 3, 62, c(0x9DB894)) }
            for i in 0..<6 {
                let x = CGFloat(i * 19 - 2)
                cv.rect(x + 5, 0, 5, 30, Palette.wood)
                for (y, w) in [(18, 22), (28, 18), (38, 13)] as [(CGFloat, CGFloat)] { cv.poly([CGPoint(x: x + 7.5 - w / 2, y: y), CGPoint(x: x + 7.5, y: y + 16), CGPoint(x: x + 7.5 + w / 2, y: y)], i % 2 == 0 ? c(0x4F8A56) : c(0x417548)) }
            }
            cv.rect(0, 0, W, 9, c(0x5E8F4E)); cv.pixels([" rrr ", "rwrwr", "  c  ", "  c  "], x: 80, y: 7, ink)
        case .seaside:
            cv.rect(0, 0, W, H, c(0xBDE6F7)); cv.ellipse(16, 48, 12, 12, c(0xFFE07A))
            cv.rect(0, 14, W, 20, c(0x4FA7D1)); for i in 0..<14 { cv.rect(CGFloat((i * 31) % 90), CGFloat(16 + (i * 5) % 16), 5, 1, c(0xA9DBF5)) }
            cv.rect(0, 0, W, 14, c(0xF2DDA8)); cv.rect(0, 13, W, 2, Palette.white)
            cv.pixels(["    w    ", "    ww   ", "    www  ", "    wwww ", "    b    ", "rrrrrrrrr", " rrrrrrr "], x: 72, y: 28, ink)
            cv.pixels(["w   w", " w w ", "  w  "], x: 40, y: 50, ink); cv.pixels([" pcp ", "pcpcp"], x: 84, y: 4, ink)
        case .town:
            cv.rect(0, 0, W, H, c(0x3B3A68)); stars(18, c(0xE9E2FF))
            for (i, (h, col)) in [(26, 0x7A5A72), (36, 0x5E5478), (30, 0x8A6468), (40, 0x5A4E70), (28, 0x7A5A72)].enumerated() {
                let x = CGFloat(i * 20 - 1)
                cv.rect(x, 0, 18, CGFloat(h), c(UInt32(col))); cv.poly([CGPoint(x: x - 2, y: CGFloat(h)), CGPoint(x: x + 9, y: CGFloat(h) + 9), CGPoint(x: x + 20, y: CGFloat(h))], c(0x9C4A3F))
                for wy in stride(from: 14, to: h - 4, by: 8) { cv.rect(x + 3, CGFloat(wy), 4, 4, Palette.lamp); cv.rect(x + 11, CGFloat(wy), 4, 4, (i + wy) % 3 == 0 ? c(0x3B3A68) : Palette.lamp) }
            }
            for i in 0..<8 { cv.rect(CGFloat(i * 12 + 4), CGFloat(48 - (i % 2) * 2), 3, 4, [c(0xF08A2C), Palette.heart, Palette.lamp][i % 3]) }
            cv.rect(0, 0, W, 8, c(0x6E635E))
        case .mountain:
            cv.rect(0, 0, W, H, c(0xC4DCF2))
            for (x, h, w) in [(18, 44, 56), (74, 50, 62), (46, 36, 50)] as [(CGFloat, CGFloat, CGFloat)] {
                cv.poly([CGPoint(x: x - w / 2, y: 0), CGPoint(x: x, y: h), CGPoint(x: x + w / 2, y: 0)], c(0x7F97B0))
                cv.poly([CGPoint(x: x - 7, y: h - 12), CGPoint(x: x, y: h), CGPoint(x: x + 7, y: h - 12), CGPoint(x: x + 2, y: h - 9), CGPoint(x: x - 2, y: h - 13)], Palette.white)
            }
            for (x, y) in [(6, 54), (52, 56), (60, 46)] as [(CGFloat, CGFloat)] { cv.rect(x, y, 14, 1, Palette.white); cv.rect(x + 4, y - 2, 12, 1, Palette.white) }
            cv.rect(0, 0, W, 8, Palette.white); cv.rect(0, 7, W, 1, c(0xD8E6F2))
        case .hollow:
            cv.rect(0, 0, W, H, c(0x242B52)); stars(34, Palette.white)
            cv.ellipse(74, 46, 20, 20, c(0xFFF4CF)); cv.ellipse(71, 48, 4, 4, c(0xE9DBAE)); cv.ellipse(78, 42, 3, 3, c(0xE9DBAE))
            cv.ellipse(48, 6, 120, 22, c(0x3B4A78)); cv.ellipse(76, 6, 34, 6, c(0x8FA6E0)); cv.rect(66, 6, 16, 1, c(0xFFF4CF))
            for x in [8, 18, 58, 90] { cv.pixels(["   v   ", " v v v ", "  vwv  ", "vvwywvv", "  vwv  ", " v V v ", "   G   ", " g G   ", "   G   "], x: x - 3, y: 5, ink) }
        }
        let s = sprite(Pose(kind: .sit, frame: 3, coat: friend ? .yellow : .orange, outfit: outfit))
        cv.ctx.draw(s.image, in: CGRect(x: 34 - Int(feetAnchor.x), y: 5 - Int(feetAnchor.y), width: s.width, height: s.height))
        return cv.sprite()
    }
}
