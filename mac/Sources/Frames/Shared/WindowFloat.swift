import SwiftUI

/// Keeping the main window above other apps, see-through, so the board can sit over the app
/// being worked in.
enum WindowFloat {
    static let floatsKey = "floatsAboveApps"
    static let opacityKey = "floatingOpacity"
    static let minimumOpacity = 0.2
}

/// Applies the floating preference to the window this view is in.
struct WindowFloatApplier: NSViewRepresentable {
    let floats: Bool
    let opacity: Double

    func makeNSView(context: Context) -> NSView { Probe() }

    func updateNSView(_ view: NSView, context: Context) {
        let probe = view as! Probe
        probe.floats = floats
        probe.opacity = opacity
        probe.apply()
    }

    final class Probe: NSView {
        var floats = false
        var opacity = 1.0

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        func apply() {
            guard let window else { return }
            window.level = floats ? .floating : .normal
            // Still floats when another app has a full-screen window in front.
            if floats { window.collectionBehavior.insert(.fullScreenAuxiliary) }
            else { window.collectionBehavior.remove(.fullScreenAuxiliary) }
            window.alphaValue = floats ? max(WindowFloat.minimumOpacity, min(1, opacity)) : 1
        }
    }
}

/// The pin in the top bar, and the opacity slider shown beside it while the window floats.
struct WindowFloatControl: View {
    @AppStorage(WindowFloat.floatsKey) private var floats = false
    @AppStorage(WindowFloat.opacityKey) private var opacity = 1.0

    var body: some View {
        HStack(spacing: 6) {
            if floats {
                Slider(value: $opacity, in: WindowFloat.minimumOpacity...1)
                    .controlSize(.mini)
                    .frame(width: 80)
                    .help("Window opacity")
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
            Button { withAnimation(.snappy) { floats.toggle() } } label: {
                Image(systemName: floats ? "pin.fill" : "pin")
                    .font(.system(size: 11, weight: .medium))
                    .rotationEffect(.degrees(45))
                    .frame(width: 28, height: 24)
                    .accentSelection(floats)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(floats ? .primary : .secondary)
            .help(floats ? LocalizedStringKey("Stop keeping Frames above other apps (⌥⌘P)") : LocalizedStringKey("Keep Frames above other apps (⌥⌘P)"))
        }
    }
}
