import SwiftUI
import FramesCore

/// User preferences for how the app looks, kept in UserDefaults.
enum Preference {
    static let theme = "theme"
    /// "#RRGGBB", or empty to follow the macOS accent colour.
    static let accent = "accent"
}

enum AppTheme: String, CaseIterable {
    case system, light, dark

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension Color {
    init(_ hex: HexColor) { self.init(.sRGB, red: hex.red, green: hex.green, blue: hex.blue) }

    static func accent(from stored: String) -> Color {
        HexColor(stored).map { Color($0) } ?? Color(nsColor: .controlAccentColor)
    }

    var hexString: String? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return HexColor(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent).string
    }
}

private struct AccentKey: EnvironmentKey {
    static let defaultValue = Color.accentColor
}

extension EnvironmentValues {
    var accent: Color {
        get { self[AccentKey.self] }
        set { self[AccentKey.self] = newValue }
    }
}

/// Applies the chosen theme and accent to a window.
struct Themed: ViewModifier {
    @AppStorage(Preference.theme) private var theme = AppTheme.system
    @AppStorage(Preference.accent) private var accent = ""

    func body(content: Content) -> some View {
        content
            // Accent colour is only used on a background of its own; plain text and controls stay neutral.
            .tint(.primary)
            .environment(\.accent, .accent(from: accent))
            .onAppear { NSApp.appearance = theme.nsAppearance }
            .onChange(of: theme) { _, new in NSApp.appearance = new.nsAppearance }
    }
}
