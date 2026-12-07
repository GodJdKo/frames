import Foundation

/// An sRGB colour stored as "#RRGGBB".
public struct HexColor: Equatable, Sendable {
    public let red, green, blue: Double

    public init(red: Double, green: Double, blue: Double) {
        func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
        self.red = clamp(red)
        self.green = clamp(green)
        self.blue = clamp(blue)
    }

    public init?(_ string: String) {
        let digits = string.hasPrefix("#") ? string.dropFirst() : Substring(string)
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = Int(digits, radix: 16) else { return nil }
        self.init(red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    public var string: String {
        String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()),
               Int((blue * 255).rounded()))
    }
}
