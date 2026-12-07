import SwiftUI

/// The Neptun mark: a ring around a lowercase "n", drawn from the artwork in Resources/logo-mark.svg.
struct LogoMark: View {
    @Environment(\.accent) private var accent

    var body: some View {
        // The artwork's own outline: a circle in a 364 by 364 square.
        Canvas { context, size in
            let scale = min(size.width, size.height) / 364.32
            let transform = CGAffineTransform(scaleX: scale, y: scale)
            context.fill(Shape.ring.applying(transform), with: .color(accent), style: FillStyle(eoFill: true))
            context.fill(Shape.letter.applying(transform), with: .color(accent))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Neptun")
    }

    private enum Shape {
    static var ring: Path {
        var p = Path()
        p.move(to: CGPoint(x: 190.590, y: 0.000))
        p.addCurve(to: CGPoint(x: 194.070, y: 0.480), control1: CGPoint(x: 191.620, y: 0.260), control2: CGPoint(x: 192.990, y: 0.390))
        p.addCurve(to: CGPoint(x: 288.940, y: 34.710), control1: CGPoint(x: 229.440, y: 3.310), control2: CGPoint(x: 260.260, y: 13.810))
        p.addCurve(to: CGPoint(x: 320.280, y: 300.490), control1: CGPoint(x: 374.690, y: 97.180), control2: CGPoint(x: 389.530, y: 219.490))
        p.addCurve(to: CGPoint(x: 189.020, y: 363.840), control1: CGPoint(x: 288.520, y: 337.640), control2: CGPoint(x: 238.430, y: 363.220))
        p.addCurve(to: CGPoint(x: 187.700, y: 364.080), control1: CGPoint(x: 188.610, y: 363.840), control2: CGPoint(x: 187.950, y: 363.690))
        p.addLine(to: CGPoint(x: 176.180, y: 364.080))
        p.addCurve(to: CGPoint(x: 174.860, y: 363.840), control1: CGPoint(x: 175.930, y: 363.680), control2: CGPoint(x: 175.270, y: 363.840))
        p.addCurve(to: CGPoint(x: 133.650, y: 357.540), control1: CGPoint(x: 161.290, y: 363.700), control2: CGPoint(x: 146.710, y: 361.110))
        p.addCurve(to: CGPoint(x: 1.540, y: 205.530), control1: CGPoint(x: 63.850, y: 338.410), control2: CGPoint(x: 10.630, y: 277.550))
        p.addLine(to: CGPoint(x: 0.070, y: 189.840))
        p.addCurve(to: CGPoint(x: 0.070, y: 173.280), control1: CGPoint(x: 0.240, y: 184.340), control2: CGPoint(x: -0.150, y: 178.780))
        p.addCurve(to: CGPoint(x: 172.360, y: 0.000), control1: CGPoint(x: 3.760, y: 81.740), control2: CGPoint(x: 80.710, y: 3.950))
        p.addLine(to: CGPoint(x: 190.600, y: 0.000))
        p.closeSubpath()
        p.move(to: CGPoint(x: 177.830, y: 49.990))
        p.addCurve(to: CGPoint(x: 51.460, y: 201.440), control1: CGPoint(x: 98.890, y: 52.830), control2: CGPoint(x: 40.130, y: 122.920))
        p.addCurve(to: CGPoint(x: 161.240, y: 312.440), control1: CGPoint(x: 59.610, y: 257.910), control2: CGPoint(x: 104.850, y: 303.720))
        p.addCurve(to: CGPoint(x: 312.940, y: 164.790), control1: CGPoint(x: 248.840, y: 325.990), control2: CGPoint(x: 324.100, y: 252.700))
        p.addCurve(to: CGPoint(x: 177.830, y: 49.990), control1: CGPoint(x: 304.450, y: 97.950), control2: CGPoint(x: 245.340, y: 47.560))
        p.closeSubpath()
        return p
    }
    static var letter: Path {
        var p = Path()
        p.move(to: CGPoint(x: 262.580, y: 236.160))
        p.addLine(to: CGPoint(x: 209.070, y: 236.160))
        p.addLine(to: CGPoint(x: 209.070, y: 178.190))
        p.addCurve(to: CGPoint(x: 187.320, y: 152.190), control1: CGPoint(x: 208.200, y: 164.010), control2: CGPoint(x: 202.350, y: 153.820))
        p.addCurve(to: CGPoint(x: 155.310, y: 180.590), control1: CGPoint(x: 167.790, y: 150.080), control2: CGPoint(x: 156.240, y: 161.520))
        p.addLine(to: CGPoint(x: 155.310, y: 236.160))
        p.addCurve(to: CGPoint(x: 102.050, y: 236.160), control1: CGPoint(x: 155.310, y: 236.160), control2: CGPoint(x: 102.050, y: 236.160))
        p.addLine(to: CGPoint(x: 102.050, y: 125.520))
        p.addLine(to: CGPoint(x: 155.320, y: 125.520))
        p.addLine(to: CGPoint(x: 155.320, y: 137.040))
        p.addCurve(to: CGPoint(x: 156.010, y: 136.650), control1: CGPoint(x: 155.720, y: 137.120), control2: CGPoint(x: 155.810, y: 136.930))
        p.addCurve(to: CGPoint(x: 158.400, y: 131.600), control1: CGPoint(x: 156.780, y: 135.530), control2: CGPoint(x: 157.610, y: 133.010))
        p.addCurve(to: CGPoint(x: 215.640, y: 107.560), control1: CGPoint(x: 169.610, y: 111.650), control2: CGPoint(x: 194.020, y: 104.880))
        p.addCurve(to: CGPoint(x: 262.590, y: 167.160), control1: CGPoint(x: 248.630, y: 111.640), control2: CGPoint(x: 261.520, y: 136.230))
        p.addLine(to: CGPoint(x: 262.590, y: 236.170))
        p.closeSubpath()
        return p
    }
    }
}
