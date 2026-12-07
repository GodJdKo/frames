import SwiftUI
import FramesCore

struct SearchView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        let results = store.library.search(query)
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search tags, descriptions, text, sources…", text: $query)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit { if let first = results.first { open(first) } }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(results) { result in
                        Button { open(result) } label: { row(result) }.buttonStyle(.plain)
                    }
                    if results.isEmpty {
                        Text(query.isEmpty ? "Find a reference in any project." : "No matches")
                            .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(30)
                    }
                }
                .padding(8)
            }
        }
        .frame(width: 520, height: 440)
        .onAppear { focused = true }
    }

    private func row(_ result: SearchResult) -> some View {
        HStack(spacing: 10) {
            if let asset = result.asset {
                AssetImage(asset: asset, size: CGSize(width: 64, height: 40), fill: true)
            } else {
                Image(systemName: "textformat").frame(width: 64, height: 40).background(Theme.placeholder)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title.isEmpty ? String(localized: "Untitled") : result.title).lineLimit(1)
                Text(result.location).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
        }
        .padding(6)
        .contentShape(Rectangle())
    }

    private func open(_ result: SearchResult) {
        store.reveal = result.itemID
        store.navigate {
            $0.selectedProjectID = result.address.project
            $0.updateProject(result.address.project) { $0.selectedSectionID = result.address.section }
        }
        dismiss()
    }
}
