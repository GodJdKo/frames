import Foundation
@testable import FramesCore

extension Library {
    /// A project whose first section is a storyboard, as many tests need.
    @discardableResult
    mutating func addBoardProject(named name: String) -> UUID {
        let id = addProject(named: name)
        updateProject(id) { $0.setSections([TemplateSection(name: "Storyboard", kind: .storyboard)]) }
        return id
    }
}

extension LibraryStore {
    /// The selected project's storyboard, added if it has none.
    @MainActor func storyboardID() -> UUID {
        if let existing = library.selectedProject?.sections.first(where: \.isStoryboard) { return existing.id }
        var id = UUID()
        edit { library in library.updateProject(library.selectedProjectID!) { id = $0.addSection(.storyboard) } }
        return id
    }
}
