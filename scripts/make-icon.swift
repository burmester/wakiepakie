// Gör assets/AppIcon.icns av assets/icon-source.webp: hittar ikonformen, maskar hörnen
// transparenta och lägger den i macOS-mallen (824 px form på 1024 px duk).
// Kör: swift scripts/make-icon.swift
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let src = root.appendingPathComponent("assets/icon-source.webp")
guard let img = NSImage(contentsOf: src),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { fatalError("kan inte läsa \(src.path)") }

// Rendera till RGBA för att hitta formens ytterkant (allt som inte är nästan vitt/genomskinligt).
let w = cg.width, h = cg.height
var px = [UInt8](repeating: 0, count: w * h * 4)
let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
// Bakgrund = nästan vita pixlar som hänger ihop med bildens kant (flood fill från kanten).
func isLight(_ i: Int) -> Bool { px[i + 3] < 200 || (px[i] > 215 && px[i + 1] > 215 && px[i + 2] > 215) }
var bg = [Bool](repeating: false, count: w * h)
var stack: [Int] = []
func seed(_ x: Int, _ y: Int) { let k = y * w + x; if !bg[k], isLight(k * 4) { bg[k] = true; stack.append(k) } }
for x in 0..<w { seed(x, 0); seed(x, h - 1) }
for y in 0..<h { seed(0, y); seed(w - 1, y) }
while let k = stack.popLast() {
    let x = k % w, y = k / w
    if x > 0 { seed(x - 1, y) }; if x < w - 1 { seed(x + 1, y) }
    if y > 0 { seed(x, y - 1) }; if y < h - 1 { seed(x, y + 1) }
}
// Ät in kanten 3 px så ljusa antialias-pixlar försvinner.
for _ in 0..<3 {
    var next = bg
    for y in 1..<(h - 1) { for x in 1..<(w - 1) where !bg[y * w + x] {
        if bg[y * w + x - 1] || bg[y * w + x + 1] || bg[(y - 1) * w + x] || bg[(y + 1) * w + x] { next[y * w + x] = true }
    } }
    bg = next
}
var minX = w, maxX = 0, minY = h, maxY = 0
for y in 0..<h { for x in 0..<w {
    let k = y * w + x
    if bg[k] { px[k * 4] = 0; px[k * 4 + 1] = 0; px[k * 4 + 2] = 0; px[k * 4 + 3] = 0 }
    else { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
} }
guard let masked = ctx.makeImage(),
      let shape = masked.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
else { fatalError("crop") }
print("form: \(minX),\(minY) – \(maxX),\(maxY)")

// Hel-bleed-ikon: macOS 26 lägger ikoner med genomskinlig marginal på en grå platta,
// så bakgrunden fylls ut till hela duken och systemet gör själv den rundade formen.
func pixel(_ x: Int, _ y: Int) -> NSColor {
    let i = (y * w + x) * 4   // px är bottom-up i CGContext, men vi samplar symmetriskt nära kanten
    return NSColor(deviceRed: CGFloat(px[i]) / 255, green: CGFloat(px[i + 1]) / 255, blue: CGFloat(px[i + 2]) / 255, alpha: 1)
}
// Rad nära formens övre/undre kant, mitt i bredd (CGContext-rader räknas uppifrån i detta minne).
let midX = (minX + maxX) / 2
let shapeH = maxY - minY + 1
let sideFrac: CGFloat = 0.86, topFrac = (1 - sideFrac) / 2
// Färgprofil uppifrån och ned längs en kolumn i formens vänstra marginal (ingen grafik där),
// så bakgrunden utanför formen får exakt samma toning och ingen söm syns.
var stops: [(CGFloat, NSColor)] = []
for k in 0...12 {
    let row = minY + 120 + (shapeH - 240) * k / 12
    let t = topFrac + CGFloat(row - minY) / CGFloat(shapeH) * sideFrac
    stops.append((t, pixel(minX + 110, row)))
}
stops.insert((0, stops[0].1), at: 0)
stops.append((1, stops.last!.1))
let gradient = NSGradient(colors: stops.map { $0.1 }, atLocations: stops.map { $0.0 }, colorSpace: .deviceRGB)!

func render(_ size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let s = CGFloat(size)
    gradient.draw(in: CGRect(x: 0, y: 0, width: s, height: s), angle: -90)
    let side = s * sideFrac
    let rect = CGRect(x: (s - side) / 2, y: (s - side) / 2, width: side, height: side)
    NSImage(cgImage: shape, size: .zero).draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = root.appendingPathComponent("assets/AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: set.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: set.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try! render(1024).write(to: root.appendingPathComponent("assets/icon-1024.png"))
