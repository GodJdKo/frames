import Foundation
import FramesCore

extension LibraryStore {
    func createProject(template: ProjectTemplate? = nil) {
        let base = template?.rawValue ?? "Untitled Project"
        let names = Set(library.projects.map(\.name))
        var name = base
        var n = 2
        while names.contains(name) { name = "\(base) \(n)"; n += 1 }
        edit { $0.addProject(named: name, template: template) }
    }

    func createProject(from template: UserTemplate) {
        let names = Set(library.projects.map(\.name))
        var name = template.name
        var n = 2
        while names.contains(name) { name = "\(template.name) \(n)"; n += 1 }
        edit { $0.addProject(named: name, from: template) }
    }

    @discardableResult
    func createSection(named name: String = "Moodboard") -> UUID? {
        guard let projectID = library.selectedProjectID else { return nil }
        var id: UUID?
        edit { $0.updateProject(projectID) { id = $0.addMoodboard(named: name) } }
        return id
    }
}

extension LibraryStore {
    /// Puts colours in the project's colour palette, making one if there is none.
    /// Returns the name of the palette they went to.
    @discardableResult
    func addToPalette(_ hexes: [String], in projectID: UUID, category: UUID? = nil) -> String {
        var name = ""
        edit { library in
            library.updateProject(projectID) { project in
                let staying = project.selectedSectionID
                let target = project.addToPalette(hexes, category: category).section
                project.selectedSectionID = staying
                name = project.sections.first { $0.id == target }?.name ?? ""
            }
        }
        return name
    }
}
