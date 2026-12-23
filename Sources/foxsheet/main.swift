import CoreGraphics
import Foundation
import FoxCore
import ImageIO
import UniformTypeIdentifiers

// foxsheet [out.png] [all|compare|friends|farm|game|sprites|icon]
// compare: one row per style, the same poses side by side, on a desktop-ish background.
let args = CommandLine.arguments
let out = args.count > 1 ? args[1] : "foxsheet.png"
let mode = args.count > 2 ? args[2] : "all"
let scale = 4
let cellW = 136, cellH = 100  // points per fox cell, independent of pixel size

func save(_ ctx: CGContext) {
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(out)")
}
func makeCtx(_ W: Int, _ H: Int) -> CGContext {
    let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .none
    return c
}

if mode == "compare" {
    let poses: [(PoseKind, Int, Eyes, Emote)] = [(.idle, 1, .open, .none), (.walk, 2, .open, .none), (.run, 1, .open, .none), (.jump, 0, .open, .none),
                                                 (.sit, 3, .open, .none), (.happy, 12, .open, .none), (.read, 3, .open, .none), (.hang, 4, .open, .none), (.sleep, 5, .open, .zzz)]
    // Rows: every style at every requested pixel size (env FOX_PIXELS, default "2,3,4").
    let sizes = (ProcessInfo.processInfo.environment["FOX_PIXELS"] ?? "2,3,4").split(separator: ",").compactMap { Int($0) }
    var rowsList: [(FoxStyle, Int)] = []
    for st in FoxStyle.allCases { for z in sizes { rowsList.append((st, z)) } }
    let k = 2  // output pixels per point
    let W = poses.count * cellW * k, H = rowsList.count * cellH * k
    let ctx = makeCtx(W, H)
    for (row, (st, z)) in rowsList.enumerated() {
        let y = H - (row + 1) * cellH * k
        ctx.setFillColor(row % 2 == 0 ? CGColor(red: 0.86, green: 0.89, blue: 0.93, alpha: 1) : CGColor(red: 0.80, green: 0.84, blue: 0.90, alpha: 1))
        ctx.fill(CGRect(x: 0, y: y, width: W, height: cellH * k))
        FoxArt.style = st
        FoxArt.pixelSize = z
        for (col, p) in poses.enumerated() {
            let s = FoxArt.sprite(Pose(kind: p.0, frame: p.1, facing: 1, eyes: p.2, emote: p.3))
            ctx.draw(s.image, in: CGRect(x: col * cellW * k, y: y, width: s.width * z * k, height: s.height * z * k))
        }
    }
    save(ctx)
    exit(0)
}

if mode == "friends" {
    // Kit and her yellow friend doing things together, one scene per cell.
    if let st = ProcessInfo.processInfo.environment["FOX_STYLE"], let s = FoxStyle(rawValue: st) { FoxArt.style = s }
    let z = FoxArt.pixelSize, k = 2
    let sceneW = 230, sceneH = 140
    // (pose, x offset in points, facing) for Kit (orange) then her friend (yellow).
    typealias Fx = (PoseKind, Int, Int, Emote, Int)  // kind, x, facing, emote, y
    let scenes: [(Fx, Fx)] = [
        ((.happy, 50, 1, .none, 0), (.happy, 112, -1, .none, 0)),       // nose boop
        ((.bow, 40, 1, .none, 0), (.bow, 130, -1, .none, 0)),            // let's play!
        ((.crouch, 70, 1, .none, 0), (.jump, 70, -1, .none, 38)),        // leapfrog
        ((.run, 110, 1, .exclaim, 0), (.run, 20, 1, .none, 0)),          // tag
        ((.sit, 50, 1, .music, 0), (.sit, 112, -1, .heart, 0)),          // chat
        ((.sleep, 112, -1, .zzz, 0), (.sleep, 44, 1, .none, 0)),         // nap together
    ]
    let cols = 3
    let W = cols * sceneW * k, H = (scenes.count + cols - 1) / cols * sceneH * k
    let ctx = makeCtx(W, H)
    for (i, sc) in scenes.enumerated() {
        let ox = (i % cols) * sceneW * k, oy = H - (i / cols + 1) * sceneH * k
        ctx.setFillColor(i % 2 == 0 ? CGColor(red: 0.86, green: 0.89, blue: 0.93, alpha: 1) : CGColor(red: 0.80, green: 0.84, blue: 0.90, alpha: 1))
        ctx.fill(CGRect(x: ox, y: oy, width: sceneW * k, height: sceneH * k))
        for (f, coat) in [(sc.0, Coat.orange), (sc.1, Coat.yellow)] {
            let s = FoxArt.sprite(Pose(kind: f.0, frame: f.0 == .happy ? 14 : 3, facing: f.2, emote: f.3, coat: coat))
            let feet = FoxArt.feetAnchor
            let x = ox + (f.1 + 40) * k - Int(feet.x) * z * k, y = oy + (6 + f.4) * k - Int(feet.y) * z * k
            ctx.draw(s.image, in: CGRect(x: x, y: y, width: s.width * z * k, height: s.height * z * k))
        }
    }
    save(ctx)
    exit(0)
}

if mode == "sprites" {
    // Every sprite at 1:1 with transparency, as atlases in the folder `out` (for videos and the like).
    // Atlas rows are poses (in PoseKind order), columns 12 frames; all facing right.
    func write(_ img: CGImage, _ name: String) {
        let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out).appendingPathComponent(name + ".png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d)
    }
    try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    let looks: [(String, Coat, Outfit, Prop)] = [
        ("kit", .orange, Outfit(), .none), ("sunny", .yellow, Outfit(), .none),
        ("kit-can", .orange, Outfit(), .can), ("sunny-can", .yellow, Outfit(), .can),
        ("kit-strawberry", .orange, Outfit(), .good(.strawberry)), ("kit-mushroom", .orange, Outfit(), .good(.mushroom)),
        ("sunny-carrot", .yellow, Outfit(), .good(.carrot)),
        ("kit-flower", .orange, Outfit(head: .flower), .none), ("kit-scarf", .orange, Outfit(neck: .scarf), .none),
        ("kit-hat", .orange, Outfit(head: .strawHat), .none), ("kit-dressed", .orange, Outfit(head: .strawHat, neck: .scarf), .none),
        ("sunny-dressed", .yellow, Outfit(head: .flower), .none),
    ]
    let kinds = PoseKind.allCases, w = FoxArt.canvasW, h = FoxArt.canvasH
    for (name, coat, outfit, prop) in looks {
        let c = makeCtx(w * 12, h * kinds.count)
        for (r, k) in kinds.enumerated() {
            for f in 0..<12 {
                let slow: Bool = [.idle, .sit, .sleep, .read, .hang].contains(k)
                let s = FoxArt.sprite(Pose(kind: k, frame: slow ? f * 3 + 1 : f, coat: coat, outfit: outfit, prop: prop))
                c.draw(s.image, in: CGRect(x: f * w, y: (kinds.count - 1 - r) * h, width: w, height: h))
            }
        }
        write(c.makeImage()!, name)
    }
    let crops = Array(Crop.allCases.prefix(6))
    for season in [Season.spring, .winter] {
        for fancy in [false, true] {
            let tag = (season == .winter ? "-winter" : "") + (fancy ? "-fancy" : "")
            for stage in -1...3 {
                for wet in [false, true] {
                    var g = GardenScene(beds: crops.map { .init(crop: stage < 0 ? nil : $0, stage: max(0, stage), wet: wet) })
                    g.season = season; g.pantry = 9
                    if fancy { g.decor = [.fence, .lantern, .scarecrow] }
                    write(FoxArt.garden(g).image, "garden\(tag)-\(stage < 0 ? "empty" : "\(stage)")\(wet ? "-wet" : "")")
                }
            }
        }
    }
    write(FoxArt.garden(GardenScene(beds: Array(repeating: .init(crop: .moonflower, stage: 3, wet: true), count: 6))).image, "garden-moon")
    write(FoxArt.den(flagUp: false, lampOn: true).image, "den-night"); write(FoxArt.den(flagUp: false, lampOn: false).image, "den")
    for i in 0..<2 { write(FoxArt.crow(wing: i, perched: false).image, "crow-fly\(i)"); write(FoxArt.crow(wing: i * 7, perched: true).image, "crow-sit\(i)"); write(FoxArt.butterfly(wing: i).image, "butterfly\(i)") }
    for g in Good.allCases { write(FoxArt.icon(g).image, "icon-\(g.rawValue)") }
    for i in Item.allCases { write(FoxArt.icon(i).image, "icon-\(i.rawValue)") }
    write(FoxArt.coinIcon.image, "icon-coin"); write(FoxArt.heartIcon.image, "icon-heart")
    print(kinds.map(\.rawValue).joined(separator: ","))
    exit(0)
}

if mode == "icon" {
    // The app icon as an .iconset folder: `iconutil -c icns` turns it into Resources/AppIcon.icns.
    let art = FoxArt.appIcon(), side = 1024, tile = art.width * 13, edge = (side - tile) / 2
    let big = makeCtx(side, side)
    let box = CGRect(x: edge, y: edge, width: tile, height: tile)
    big.addPath(CGPath(roundedRect: box, cornerWidth: 187, cornerHeight: 187, transform: nil)); big.clip()
    big.draw(art.image, in: box)
    let master = big.makeImage()!
    try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    for pt in [16, 32, 128, 256, 512] {
        for x in [1, 2] {
            let n = pt * x, c = makeCtx(n, n)
            c.interpolationQuality = .high
            c.draw(master, in: CGRect(x: 0, y: 0, width: n, height: n))
            let url = URL(fileURLWithPath: out).appendingPathComponent("icon_\(pt)x\(pt)\(x == 2 ? "@2x" : "").png")
            let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d)
        }
    }
    print("wrote \(out)")
    exit(0)
}

if mode == "game" {
    // The den's three sizes, postcards, a busy garden, guests, new clothes and every icon.
    let k = 3, W = 420 * k, H = 420 * k
    let ctx = makeCtx(W, H)
    ctx.setFillColor(CGColor(red: 0.78, green: 0.84, blue: 0.9, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    func put(_ s: Sprite, _ x: Int, _ y: Int, _ z: Int = 1) { ctx.draw(s.image, in: CGRect(x: x * k, y: y * k, width: s.width * k * z, height: s.height * k * z)) }
    put(FoxArt.den(DenScene(tier: .burrow, placed: [.door: .bunting, .yard: .gnome])), 0, 304)
    put(FoxArt.den(DenScene(tier: .cottage, placed: [.door: .wreath, .yard: .toadstools, .window: .flowerBox, .roof: .chimney], flagUp: true)), 84, 304)
    put(FoxArt.den(DenScene(tier: .treehouse, placed: [.door: .bunting, .yard: .gnome, .window: .windChime, .roof: .weathervane, .branch: .fairyLights, .crown: .telescope], lampOn: true)), 168, 304)
    put(FoxArt.den(DenScene(tier: .treehouse, placed: [.door: .wreath, .window: .flowerBox, .roof: .chimney, .branch: .swing, .crown: .flag])), 252, 304)
    for (i, p) in Place.allCases.enumerated() { put(FoxArt.postcard(p, friend: i % 2 == 1), (i % 4) * 100 + 4, 236 - (i / 4) * 66) }
    var g = GardenScene(beds: Crop.allCases.prefix(6).map { .init(crop: $0, stage: 3, wet: true) })
    g.decor = Set(Item.allCases.filter { !$0.wearable }); g.pantry = 9; g.guest = .badger; g.guestX = FoxArt.guestX(plots: 6)
    put(FoxArt.garden(g), 4, 114)
    for (i, o) in [Outfit(head: .beanie, neck: .bowTie), Outfit(head: .crown, neck: .scarf)].enumerated() { put(FoxArt.sprite(Pose(kind: .sit, frame: 3, facing: 1, outfit: o)), 250 + i * 70, 112) }
    let icons: [[Sprite]] = [
        Guest.allCases.map { FoxArt.icon($0) } + Souvenir.allCases.map { FoxArt.icon($0) },
        Furnishing.allCases.map { FoxArt.icon($0) } + Item.allCases.map { FoxArt.icon($0) },
        Sticker.allCases.map { FoxArt.icon($0) } + Good.allCases.map { FoxArt.icon($0) },
        [FoxArt.sunIcon, FoxArt.gardenIcon, FoxArt.denIcon, FoxArt.packIcon, FoxArt.shopIcon, FoxArt.bagIcon, FoxArt.albumIcon, FoxArt.foodIcon, FoxArt.energyIcon,
         FoxArt.ballIcon, FoxArt.heartIcon, FoxArt.pawIcon, FoxArt.waterIcon, FoxArt.focusIcon, FoxArt.giftIcon, FoxArt.lockIcon, FoxArt.checkIcon, FoxArt.clockIcon,
         FoxArt.callIcon, FoxArt.moonIcon, FoxArt.mailIcon, FoxArt.coinIcon, FoxArt.plotIcon],
    ]
    for (r, row) in icons.enumerated() { for (c, s) in row.enumerated() { put(s, 2 + c * 16, 72 - r * 20) } }
    save(ctx)
    exit(0)
}

if mode == "farm" {
    // Gardens on top, then the clothes and tools on every pose, then the icons.
    let k = 3
    var scenes: [GardenScene] = []
    for stage in 0...3 { scenes.append(GardenScene(beds: Crop.allCases.prefix(6).map { .init(crop: $0, stage: stage, wet: stage % 2 == 1) })) }
    scenes[1].sky = .rain; scenes[1].season = .autumn
    scenes[2].decor = [.fence, .lantern, .scarecrow]; scenes[2].night = true; scenes[2].pantry = 3
    scenes[3].decor = [.fence, .lantern, .scarecrow]; scenes[3].pantry = 9; scenes[3].season = .winter; scenes[3].sky = .snow
    var last = GardenScene(beds: [.init(crop: .moonflower, stage: 3), .init(crop: .tomato, stage: 3, wet: true), .init()])
    last.crow = .init(x: 45, y: 16, wing: 0, facing: -1, perched: true); last.butterfly = .init(x: 70, y: 32, wing: 0, facing: 1, perched: false)
    scenes.append(last)
    last.crow = .init(x: 45, y: 26, wing: 0, facing: 1, perched: false)
    scenes.append(last)
    let looks: [(Outfit, Prop)] = [(Outfit(head: .strawHat, neck: .scarf), .none), (Outfit(head: .flower), .can), (Outfit(neck: .scarf), .good(.carrot))]
    let kinds = PoseKind.allCases, cols = 7
    let foxRows = (kinds.count + cols - 1) / cols * looks.count
    let W = cols * FoxArt.canvasW * k, gardens = 3 * 56 * k
    let H = gardens + foxRows * FoxArt.canvasH * k + 14 * k
    let ctx = makeCtx(W, H)
    ctx.setFillColor(CGColor(red: 0.78, green: 0.84, blue: 0.9, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    for (i, sc) in scenes.enumerated() {
        let s = FoxArt.garden(sc)
        ctx.draw(s.image, in: CGRect(x: (i % 2) * 220 * k, y: H - (i / 2 + 1) * 56 * k, width: s.width * k, height: s.height * k))
    }
    for (li, l) in looks.enumerated() {
        for (i, kd) in kinds.enumerated() {
            let s = FoxArt.sprite(Pose(kind: kd, frame: 3, coat: li == 1 ? .yellow : .orange, outfit: l.0, prop: l.1))
            let row = li * (foxRows / looks.count) + i / cols
            ctx.draw(s.image, in: CGRect(x: (i % cols) * s.width * k, y: H - gardens - (row + 1) * s.height * k, width: s.width * k, height: s.height * k))
        }
    }
    for (i, s) in (Good.allCases.map { FoxArt.icon($0) } + Item.allCases.map { FoxArt.icon($0) } + [FoxArt.coinIcon, FoxArt.heartIcon, FoxArt.plotIcon]).enumerated() {
        ctx.draw(s.image, in: CGRect(x: i * 14 * k, y: 0, width: s.width * k, height: s.height * k))
    }
    save(ctx)
    exit(0)
}

let kinds = PoseKind.allCases
let cols = 6
let cw = FoxArt.canvasW, ch = FoxArt.canvasH
let rows = kinds.count + 2
let W = cols * cw * scale, H = rows * ch * scale + FoxArt.denH * scale
let ctx = makeCtx(W, H)
ctx.setFillColor(CGColor(red: 0.78, green: 0.84, blue: 0.9, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
func put(_ s: Sprite, col: Int, row: Int) {
    ctx.draw(s.image, in: CGRect(x: col * cw * scale, y: H - (row + 1) * ch * scale, width: s.width * scale, height: s.height * scale))
}
if let st = ProcessInfo.processInfo.environment["FOX_STYLE"], let s = FoxStyle(rawValue: st) { FoxArt.style = s }
for (row, k) in kinds.enumerated() {
    for c in 0..<cols { put(FoxArt.sprite(Pose(kind: k, frame: [0, 1, 2, 3, 5, 7][c], facing: c == 5 ? -1 : 1)), col: c, row: row) }
}
for (i, e) in Emote.allCases.filter({ $0 != .none }).enumerated() where i < cols { put(FoxArt.sprite(Pose(kind: .sit, frame: 12, emote: e)), col: i, row: kinds.count) }
for (i, e) in [Eyes.open, .closed, .happy, .wide].enumerated() { put(FoxArt.sprite(Pose(kind: .idle, frame: 1, eyes: e)), col: i, row: kinds.count + 1) }
let den = FoxArt.den(flagUp: true, lampOn: true)
ctx.draw(den.image, in: CGRect(x: 0, y: 0, width: den.width * scale, height: den.height * scale))
save(ctx)
