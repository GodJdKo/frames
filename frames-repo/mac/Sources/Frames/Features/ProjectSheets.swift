import SwiftUI
import FramesCore

/// Chooses what goes into a pitch deck.
struct DeckSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<UUID> = []
    @State private var subtitle = ""
    @State private var dark = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pitch Deck").font(.headline)
            if let project = store.library.selectedProject {
                TextField("Subtitle on the cover", text: $subtitle)
                ForEach(project.sections) { section in
                    Toggle(section.name, isOn: Binding(
                        get: { chosen.contains(section.id) },
                        set: { if $0 { chosen.insert(section.id) } else { chosen.remove(section.id) } }))
                }
                Toggle("Dark moodboard pages", isOn: $dark)
                Text("Pages follow the order of your section tabs. Empty sections are left out.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Export PDF…") {
                        dismiss()
                        FileActions.exportDeck(project, sections: chosen, subtitle: subtitle, dark: dark, store: store)
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty)
                }
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear { chosen = Set(store.library.selectedProject?.sections.filter { !$0.assets.isEmpty }.map(\.id) ?? []) }
    }
}

/// Brings projects back from the daily automatic backups.
struct RecoverySheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let snapshots = store.snapshots
        VStack(alignment: .leading, spacing: 12) {
            Text("Automatic Backups").font(.headline)
            Text("Each is your library as it was before that day's first change. Recovering adds a copy; nothing is replaced.")
                .font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(snapshots, id: \.url) { snapshot in
                    let date = snapshot.url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "library-", with: "")
                    Section(date) {
                        ForEach(snapshot.library.projects) { project in
                            HStack {
                                Text(project.name)
                                Spacer()
                                Button("Recover") {
                                    store.recover(project, from: snapshot.library, label: date)
                                    dismiss()
                                }
                            }
                        }
                    }
                }
                if snapshots.isEmpty { Text("The first backup is made at your next change.").foregroundStyle(.secondary) }
            }
            .frame(height: 280)
            HStack { Spacer(); Button("Close") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20)
        .frame(width: 420)
    }
}
