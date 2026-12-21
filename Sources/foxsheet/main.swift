import CoreGraphics
import Foundation
import FoxCore
import ImageIO
import UniformTypeIdentifiers

// foxsheet [out.png] [all|compare]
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
