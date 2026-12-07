import SwiftUI
import FramesCore

struct SaveTemplateSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let projectID: UUID
    @State private var name = ""
    @State private var includesContent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Save as Template").font(.headline)
            TextField("Template name", text: $name)
            Toggle("Include images, text, sketches and soundtrack", isOn: $includesContent)
            Text(includesContent ? "New projects start as a copy of everything here."
                                 : "New projects get the same sections and board settings, empty.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    store.edit { $0.saveTemplate(from: projectID, name: trimmed, includingContent: includesContent) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(trimmed.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear { name = store.library.projects.first { $0.id == projectID }?.name ?? "" }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Lists saved templates and edits their sections.
struct TemplatesSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Draft?

    private struct Draft {
        var template: UUID?
        var name: String
        var rows: [Row]
    }

    private struct Row: Identifiable {
        let id = UUID()
        var section: UUID?
        var name: String
        var kind: SectionKind = .moodboard
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if draft != nil { editor } else { list }
        }
        .padding(20)
        .frame(width: 420)
    }

    @ViewBuilder private var list: some View {
        Text("My Templates").font(.headline)
        List {
            ForEach(store.library.templates ?? []) { template in
                HStack {
                    VStack(alignment: .leading) {
                        Text(template.name)
                        Text(template.project.sections.map(\.name).joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button("Edit") { edit(template) }
                    Button("Delete", role: .destructive) { store.edit { $0.deleteTemplate(template.id) } }
                }
            }
            if (store.library.templates ?? []).isEmpty {
                Text("None yet. Make one here, or right-click a project and choose Save as Template.")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 260)
        HStack {
            Button("New Template") { draft = Draft(template: nil, name: "", rows: [Row(name: "Moodboard")]) }
            Spacer()
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }
    }

    @ViewBuilder private var editor: some View {
        Text(draft?.template == nil ? "New Template" : "Edit Template").font(.headline)
        TextField("Template name", text: Binding(get: { draft?.name ?? "" }, set: { draft?.name = $0 }))
        Text("Choose the sections a new project starts with, and drag to reorder them.")
            .font(.caption).foregroundStyle(.secondary)
        List {
            ForEach(draft?.rows ?? []) { row in
                HStack {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                    Menu {
                        ForEach(SectionKind.allCases, id: \.self) { kind in
                            Button { if let i = draft?.rows.firstIndex(where: { $0.id == row.id }) { draft?.rows[i].kind = kind } } label: {
                                Label(LocalizedStringKey(kind.title), systemImage: kind.symbol)
                            }
                        }
                    } label: { Image(systemName: row.kind.symbol).frame(width: 22) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .disabled(row.section != nil)
                    TextField("Section name", text: Binding(
                        get: { row.name },
                        set: { name in if let i = draft?.rows.firstIndex(where: { $0.id == row.id }) { draft?.rows[i].name = name } }))
                    Button { draft?.rows.removeAll { $0.id == row.id } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove section")
                }
            }
            .onMove { draft?.rows.move(fromOffsets: $0, toOffset: $1) }
        }
        .frame(height: 220)
        HStack {
            Button("Add Section") { draft?.rows.append(Row(name: "")) }
            Spacer()
            Button("Cancel") { draft = nil }.keyboardShortcut(.cancelAction)
            Button("Save", action: save)
                .keyboardShortcut(.defaultAction)
                .disabled((draft?.name ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func edit(_ template: UserTemplate) {
        draft = Draft(template: template.id, name: template.name,
                      rows: template.project.sections.map { Row(section: $0.id, name: $0.name, kind: $0.kind) })
    }

    private func save() {
        guard let draft else { return }
        store.edit {
            $0.setTemplate(draft.template, name: draft.name.trimmingCharacters(in: .whitespaces),
                           sections: draft.rows.map { TemplateSection(id: $0.section, name: $0.name, kind: $0.kind) })
        }
        self.draft = nil
    }
}
