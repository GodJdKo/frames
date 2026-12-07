import SwiftUI
import FramesCore

struct SectionBar: View {
    @Environment(LibraryStore.self) private var store
    let project: Project

    @State private var renaming: UUID?
    @State private var hovered: UUID?

    private static let suggestions = ["Graphic Inspiration", "Colour Grading", "Visual References",
                                      "Lighting References", "General Moodboard"]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(Array(project.sections.enumerated()), id: \.element.id) { index, section in
                    tab(section, at: index)
                }
                Menu {
                    ForEach(SectionKind.allCases, id: \.self) { kind in
                        Button { add(kind) } label: { Label(LocalizedStringKey(kind.title), systemImage: kind.symbol) }
                    }
                    Divider()
                    ForEach(Self.suggestions, id: \.self) { name in Button(name) { add(.moodboard, named: name) } }
                } label: {
                    Image(systemName: "plus").frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .tint(Color.secondary)
                .help("New section")
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
        }
    }

    @ViewBuilder private func tab(_ section: BoardSection, at index: Int) -> some View {
        let selected = section.id == project.selectedSectionID
        HStack(spacing: 5) {
            if renaming == section.id {
                RenameField(initial: section.name) { name in
                    renaming = nil
                    if let name { update { $0.renameSection(section.id, to: name) } }
                }
                .frame(width: 140)
            } else {
                Text(section.name).lineLimit(1)
            }
            if hovered == section.id && project.sections.count > 1 {
                Button { update { $0.deleteSection(section.id) } } label: {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).frame(width: 14, height: 14).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Close this section")
            }
        }
        .font(.system(size: 12, weight: selected ? .semibold : .regular))
        .padding(.horizontal, 10)
        .frame(height: 24)
        .accentSelection(selected, hovered: hovered == section.id)
        .contentShape(Capsule())
        .onHover { hovered = $0 ? section.id : nil }
        .onTapGesture {
            endTextEditing()
            store.navigate { $0.updateProject(project.id) { $0.selectedSectionID = section.id } }
        }
        .simultaneousGesture(TapGesture(count: 2).onEnded { renaming = section.id })
        .draggable("section:\(section.id.uuidString)")
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap({ $0.hasPrefix("section:") ? UUID(uuidString: String($0.dropFirst(8))) : nil }),
                  project.sections.contains(where: { $0.id == id }) else { return false }
            withAnimation(.snappy) { update { $0.moveSection(id, to: index) } }
            return true
        }
        .contextMenu {
            Button("Rename") { renaming = section.id }
            Button("Move Left") { update { $0.moveSection(section.id, to: index - 1) } }.disabled(index == 0)
            Button("Move Right") { update { $0.moveSection(section.id, to: index + 1) } }
                .disabled(index == project.sections.count - 1)
            Divider()
            Button("Close Section", role: .destructive) { update { $0.deleteSection(section.id) } }
                .disabled(project.sections.count < 2)
        }
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func update(_ change: (inout Project) -> Void) {
        store.edit { $0.updateProject(project.id, change) }
    }

    private func add(_ kind: SectionKind, named name: String? = nil) {
        var id: UUID?
        update { id = $0.addSection(kind, named: name) }
        if name == nil { renaming = id }
    }
}
