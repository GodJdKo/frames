import SwiftUI
import FramesCore

/// The mark above the sidebar: your own logo if you chose one in Settings, otherwise the Neptun mark
/// in the accent colour, drawn from the artwork in windows/build/logo-mark.svg.
struct LogoMark: View {
    @Environment(\.accent) private var accent
    @AppStorage(AppLogo.fileKey) private var file = ""

    /// The artwork's own size.
    private static let artwork = CGSize(width: 364.32, height: 364.08)

    var body: some View {
        Group {
            if !file.isEmpty, let image = AppLogo.image(named: file) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
            } else {
                Canvas { context, size in
                    let scale = min(size.width / Self.artwork.width, size.height / Self.artwork.height)
                    let offset = CGPoint(x: (size.width - Self.artwork.width * scale) / 2, y: (size.height - Self.artwork.height * scale) / 2)
                    let transform = CGAffineTransform(translationX: offset.x, y: offset.y).scaledBy(x: scale, y: scale)
                    context.fill(Self.shape.applying(transform), with: .color(accent), style: FillStyle(eoFill: true))
                }
                .aspectRatio(Self.artwork.width / Self.artwork.height, contentMode: .fit)
            }
        }
        .accessibilityLabel("Frames")
    }

    private static let shape: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 190.59, y: 0.00))
        p.addCurve(to: CGPoint(x: 194.07, y: 0.48), control1: CGPoint(x: 191.62, y: 0.26), control2: CGPoint(x: 192.99, y: 0.39))
        p.addCurve(to: CGPoint(x: 288.94, y: 34.71), control1: CGPoint(x: 229.44, y: 3.31), control2: CGPoint(x: 260.26, y: 13.81))
        p.addCurve(to: CGPoint(x: 320.28, y: 300.49), control1: CGPoint(x: 374.69, y: 97.18), control2: CGPoint(x: 389.53, y: 219.49))
        p.addCurve(to: CGPoint(x: 189.02, y: 363.84), control1: CGPoint(x: 288.52, y: 337.64), control2: CGPoint(x: 238.43, y: 363.22))
        p.addCurve(to: CGPoint(x: 187.70, y: 364.08), control1: CGPoint(x: 188.61, y: 363.84), control2: CGPoint(x: 187.95, y: 363.69))
        p.addLine(to: CGPoint(x: 176.18, y: 364.08))
        p.addCurve(to: CGPoint(x: 174.86, y: 363.84), control1: CGPoint(x: 175.93, y: 363.68), control2: CGPoint(x: 175.27, y: 363.84))
        p.addCurve(to: CGPoint(x: 133.65, y: 357.54), control1: CGPoint(x: 161.29, y: 363.70), control2: CGPoint(x: 146.71, y: 361.11))
        p.addCurve(to: CGPoint(x: 1.54, y: 205.53), control1: CGPoint(x: 63.85, y: 338.41), control2: CGPoint(x: 10.63, y: 277.55))
        p.addLine(to: CGPoint(x: 0.07, y: 189.84))
        p.addCurve(to: CGPoint(x: 0.07, y: 173.28), control1: CGPoint(x: 0.24, y: 184.34), control2: CGPoint(x: -0.15, y: 178.78))
        p.addCurve(to: CGPoint(x: 172.36, y: 0.00), control1: CGPoint(x: 3.76, y: 81.74), control2: CGPoint(x: 80.71, y: 3.95))
        p.addLine(to: CGPoint(x: 190.60, y: 0.00))
        p.closeSubpath()
        p.move(to: CGPoint(x: 177.83, y: 49.99))
        p.addCurve(to: CGPoint(x: 51.46, y: 201.44), control1: CGPoint(x: 98.89, y: 52.83), control2: CGPoint(x: 40.13, y: 122.92))
        p.addCurve(to: CGPoint(x: 161.24, y: 312.44), control1: CGPoint(x: 59.61, y: 257.91), control2: CGPoint(x: 104.85, y: 303.72))
        p.addCurve(to: CGPoint(x: 312.94, y: 164.79), control1: CGPoint(x: 248.84, y: 325.99), control2: CGPoint(x: 324.10, y: 252.70))
        p.addCurve(to: CGPoint(x: 177.83, y: 49.99), control1: CGPoint(x: 304.45, y: 97.95), control2: CGPoint(x: 245.34, y: 47.56))
        p.closeSubpath()
        p.move(to: CGPoint(x: 262.58, y: 236.16))
        p.addLine(to: CGPoint(x: 209.07, y: 236.16))
        p.addLine(to: CGPoint(x: 209.07, y: 178.19))
        p.addCurve(to: CGPoint(x: 187.32, y: 152.19), control1: CGPoint(x: 208.20, y: 164.01), control2: CGPoint(x: 202.35, y: 153.82))
        p.addCurve(to: CGPoint(x: 155.31, y: 180.59), control1: CGPoint(x: 167.79, y: 150.08), control2: CGPoint(x: 156.24, y: 161.52))
        p.addLine(to: CGPoint(x: 155.31, y: 236.16))
        p.addCurve(to: CGPoint(x: 102.05, y: 236.16), control1: CGPoint(x: 155.31, y: 236.16), control2: CGPoint(x: 102.05, y: 236.16))
        p.addLine(to: CGPoint(x: 102.05, y: 125.52))
        p.addLine(to: CGPoint(x: 155.32, y: 125.52))
        p.addLine(to: CGPoint(x: 155.32, y: 137.04))
        p.addCurve(to: CGPoint(x: 156.01, y: 136.65), control1: CGPoint(x: 155.72, y: 137.12), control2: CGPoint(x: 155.81, y: 136.93))
        p.addCurve(to: CGPoint(x: 158.40, y: 131.60), control1: CGPoint(x: 156.78, y: 135.53), control2: CGPoint(x: 157.61, y: 133.01))
        p.addCurve(to: CGPoint(x: 215.64, y: 107.56), control1: CGPoint(x: 169.61, y: 111.65), control2: CGPoint(x: 194.02, y: 104.88))
        p.addCurve(to: CGPoint(x: 262.59, y: 167.16), control1: CGPoint(x: 248.63, y: 111.64), control2: CGPoint(x: 261.52, y: 136.23))
        p.addLine(to: CGPoint(x: 262.59, y: 236.17))
        p.closeSubpath()
        return p
    }()
}
