import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @AppStorage(Preference.theme) private var theme = AppTheme.system
    @AppStorage(Preference.accent) private var accent = ""
    @AppStorage("showsTabs") private var showsTabs = true
    @AppStorage(AppBackground.fileKey) private var background = ""
    @AppStorage(AppBackground.dimKey) private var dim = 0.35
    @State private var problem: String?

    private static let palette: [(name: String, hex: String)] = [
        ("Yellow", "#EDFF00"), ("Blue", "#0A84FF"), ("Purple", "#8E5CD9"), ("Pink", "#E8508B"),
        ("Red", "#D64541"), ("Orange", "#E8862E"), ("Green", "#3FA66A"), ("Graphite", "#8C8C8C"),
    ]

    var body: some View {
        Form {
            Picker("Theme", selection: $theme) {
                ForEach(AppTheme.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            .pickerStyle(.segmented)

            LabeledContent("Accent") {
                HStack(spacing: 6) {
                    swatch("Match macOS", hex: "")
                    ForEach(Self.palette, id: \.hex) { swatch($0.name, hex: $0.hex) }
                }
            }

            ColorPicker("Custom accent", selection: custom, supportsOpacity: false)

            Section("Workspace") {
                Toggle("Show section tabs above the board", isOn: $showsTabs)
                Text("Sections are always listed under the open project in the sidebar.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Background picture") {
                HStack {
                    Button(background.isEmpty ? "Choose Picture…" : "Change Picture…", action: choosePicture)
                    if !background.isEmpty { Button("Remove") { AppBackground.clear() } }
                }
                if !background.isEmpty {
                    LabeledContent("Dimming") { Slider(value: $dim, in: 0...0.9).frame(width: 180) }
                }
                Text(problem ?? "Shown behind the sidebar and around the workspace, never inside it.")
                    .font(.caption).foregroundStyle(problem == nil ? Color.secondary : Color.red)
            }

            ArenaSettings()
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try AppBackground.choose(url); problem = nil }
        catch { problem = "That file couldn't be used as a picture." }
    }

    private var custom: Binding<Color> {
        Binding(get: { .accent(from: accent) }, set: { if let hex = $0.hexString { accent = hex } })
    }

    private func swatch(_ name: String, hex: String) -> some View {
        let selected = accent.caseInsensitiveCompare(hex) == .orderedSame
        return Button { accent = hex } label: {
            Circle()
                .fill(hex.isEmpty
                      ? AnyShapeStyle(AngularGradient(colors: [.red, .yellow, .green, .blue, .purple, .red], center: .center))
                      : AnyShapeStyle(Color.accent(from: hex)))
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.15)))
                .frame(width: 18, height: 18)
                .padding(3)
                .overlay(Circle().strokeBorder(Color.primary.opacity(selected ? 0.7 : 0), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
