import CoreGraphics

public enum PaletteExtractor {
    /// The dominant colours of an image, most common first, skipping near-duplicates.
    public static func colors(in image: CGImage, count: Int = 6) -> [HexColor] {
        let side = 96
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }
        var buckets: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 127 {
            let (r, g, b) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
            let key = (r >> 4) << 8 | (g >> 4) << 4 | (b >> 4)
            let old = buckets[key] ?? (0, 0, 0, 0)
            buckets[key] = (old.n + 1, old.r + r, old.g + g, old.b + b)
        }
        var picked: [HexColor] = []
        for (_, v) in buckets.sorted(by: { $0.value.n != $1.value.n ? $0.value.n > $1.value.n : $0.key < $1.key }) {
            let color = HexColor(red: Double(v.r) / Double(v.n) / 255, green: Double(v.g) / Double(v.n) / 255,
                                 blue: Double(v.b) / Double(v.n) / 255)
            let distinct = picked.allSatisfy {
                let (dr, dg, db) = ($0.red - color.red, $0.green - color.green, $0.blue - color.blue)
                return (dr * dr + dg * dg + db * db).squareRoot() > 0.16
            }
            if distinct { picked.append(color) }
            if picked.count == count { break }
        }
        return picked
    }
}
