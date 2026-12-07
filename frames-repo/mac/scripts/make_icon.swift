// Renders the "f." app icon from Resources/logo.json into Resources/AppIcon.icns.
// Usage: swift scripts/make_icon.swift
import AppKit

/// The editable design, read from Resources/logo.json (the format the logo editor sends).
/// Distances are in points at a 600pt font on the 1024pt canvas; sizes are percentages.
struct Logo: Decodable {
    struct Letter: Decodable {
        let c, color: String
        let gap, rise, size, height, width, rotate: CGFloat
        let square: Bool
    }
    let background, weight: String
    let size, tracking, offsetX, offsetY, corner: CGFloat
    let letters: [Letter]
}

let logo = try JSONDecoder().decode(Logo.self, from: Data(contentsOf: URL(fileURLWithPath: "Resources/logo.json")))

func color(_ hex: String) -> CGColor {
    let v = Int(hex.dropFirst(), radix: 16)!
    return CGColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255,
                   blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

guard let font = NSFont(name: "SFProDisplay-\(logo.weight)", size: 600) else {
    fatalError("SF Pro Display \(logo.weight) is not available (developer.apple.com/fonts).")
}

func line(_ string: String) -> CTLine {
    CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font]))
}

/// The outline of one character, using a fallback font if SF Pro lacks it.
func outline(_ character: String) -> CGPath {
    let path = CGMutablePath()
    for run in CTLineGetGlyphRuns(line(character)) as! [CTRun] {
        let used = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
        let count = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: count)
        var positions = [CGPoint](repeating: .zero, count: count)
        CTRunGetGlyphs(run, CFRange(), &glyphs)
        CTRunGetPositions(run, CFRange(), &positions)
        for i in 0..<count {
            if let glyph = CTFontCreatePathForGlyph(used, glyphs[i], nil) {
                path.addPath(glyph, transform: CGAffineTransform(translationX: positions[i].x, y: positions[i].y))
            }
        }
    }
    return path
}

/// Where each character starts when the whole word is typeset, pair kerning included.
var starts: [Int: CGFloat] = [:]
for run in CTLineGetGlyphRuns(line(logo.letters.map(\.c).joined())) as! [CTRun] {
    let count = CTRunGetGlyphCount(run)
    var indices = [CFIndex](repeating: 0, count: count)
    var positions = [CGPoint](repeating: .zero, count: count)
    CTRunGetStringIndices(run, CFRange(), &indices)
    CTRunGetPositions(run, CFRange(), &positions)
    for i in 0..<count { starts[indices[i]] = positions[i].x }
}

// Place every letter, then find the box around all of them.
var shapes: [(path: CGPath, color: CGColor)] = []
var bounds = CGRect.null
var index = 0
var extra: CGFloat = 0
for (i, letter) in logo.letters.enumerated() {
    extra += letter.gap
    let pen = (starts[index] ?? 0) + CGFloat(i) * (logo.tracking - 6) + extra
    index += letter.c.utf16.count
    var path = outline(letter.c)
    if path.isEmpty { continue }
    if letter.c == "." && letter.square { path = CGPath(rect: path.boundingBoxOfPath, transform: nil) }
    let sx = letter.size * letter.width / 10_000, sy = letter.size * letter.height / 10_000
    let ink = path.boundingBoxOfPath.applying(CGAffineTransform(scaleX: sx, y: sy))
    // Scale, rotate about the letter's own centre (positive is clockwise), then place.
    let turn = CGAffineTransform(translationX: -ink.midX, y: -ink.midY)
        .concatenating(CGAffineTransform(rotationAngle: -letter.rotate * .pi / 180))
        .concatenating(CGAffineTransform(translationX: ink.midX + pen, y: ink.midY + letter.rise))
    var transform = CGAffineTransform(scaleX: sx, y: sy).concatenating(turn)
    shapes.append((path.copy(using: &transform)!, color(letter.color)))
    bounds = bounds.union(ink.applying(turn))
}

func render(_ pixels: Int) -> Data {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    // The standard macOS icon area: an 824pt rounded square on a 1024pt canvas.
    context.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                           cornerWidth: logo.corner, cornerHeight: logo.corner, transform: nil))
    context.setFillColor(color(logo.background))
    context.fillPath()

    if !bounds.isNull {
        let k = logo.size / 100
        // Offsets are positive to the right and downwards.
        context.translateBy(x: 512 - k * bounds.midX + logo.offsetX, y: 512 - k * bounds.midY - logo.offsetY)
        context.scaleBy(x: k, y: k)
        for shape in shapes {
            context.addPath(shape.path)
            context.setFillColor(shape.color)
            context.fillPath()
        }
    }
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try render(size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
try render(1024).write(to: URL(fileURLWithPath: "Resources/logo.png"))
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print(tool.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
