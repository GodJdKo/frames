import SwiftUI

enum Theme {
    static let canvas = Color(nsColor: NSColor(name: nil) {
        $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 0.105, alpha: 1) : NSColor(white: 0.985, alpha: 1)
    })
    static let placeholder = Color.primary.opacity(0.05)
    static let hairline = Color.primary.opacity(0.10)
}

/// The floating control strip in the corner of a workspace.
struct FloatingBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 14) { content }
            .buttonStyle(.plain)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .tint(Color.secondary)
            .fixedSize()
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.hairline))
            .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
            .padding(16)
    }
}

struct BarButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 18, height: 22).contentShape(Rectangle())
        }
        .help(LocalizedStringKey(help))
        .accessibilityLabel(LocalizedStringKey(help))
    }
}

/// The look of a selected tab, row or button, shared everywhere. In light mode it
/// is the accent colour with black text; in dark mode the reverse: black with accent text.
struct AccentSelection: ViewModifier {
    @Environment(\.accent) private var accent
    @Environment(\.colorScheme) private var scheme
    let selected: Bool
    var hovered = false
    var radius: CGFloat = 12

    func body(content: Content) -> some View {
        let fill = scheme == .light ? accent : Color.black
        let ink = scheme == .light ? Color.black : accent
        content
            .foregroundStyle(selected ? ink : Color.secondary)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(selected ? fill : Color.primary.opacity(hovered ? 0.06 : 0)))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(accent.opacity(selected && scheme == .dark ? 0.5 : 0), lineWidth: 1))
    }
}

extension View {
    func accentSelection(_ selected: Bool, hovered: Bool = false, radius: CGFloat = 12) -> some View {
        modifier(AccentSelection(selected: selected, hovered: hovered, radius: radius))
    }
}

/// A call-to-action: accent background and black text.
struct AccentButtonStyle: ButtonStyle {
    @Environment(\.accent) private var accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 18)
            .frame(minHeight: 38)
            .background(accent.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
            .contentShape(Rectangle())
    }
}
