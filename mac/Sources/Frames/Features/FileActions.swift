import AppKit
import UniformTypeIdentifiers
import FramesCore

/// Menu actions that read or write files the user chooses.
@MainActor
enum FileActions {
    static func exportSection(store: LibraryStore) {
        guard let project = store.library.selectedProject else { return }
        endTextEditing()
        let section = project.selectedSection
        let pdf = section.kind == .storyboard
        let name = "\(project.name) - \(section.name).\(pdf ? "pdf" : "png")"
        guard let url = save(name, type: pdf ? .pdf : .png) else { return }
        let (library, thumbnails) = (store.library, store.thumbnails)
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        run(store, reveal: url) {
            let data = switch section.content {
            case .storyboard(let board):
                try BoardExporter.storyboardPDF(board, title: project.name, library: library, thumbnails: thumbnails)
            case .moodboard(let board):
                try BoardExporter.moodboardPNG(board, dark: dark, thumbnails: thumbnails)
            case .palette(let palette):
                try BoardExporter.palettePNG(palette, dark: dark)
            }
            try data.write(to: url, options: .atomic)
        }
    }

    static func backUp(_ projectID: UUID? = nil, store: LibraryStore) {
        endTextEditing()
        guard let project = store.library.projects.first(where: { $0.id == projectID ?? store.library.selectedProjectID }),
              let url = save("\(project.name).\(ProjectBackup.fileExtension)",
                             type: UTType(filenameExtension: ProjectBackup.fileExtension) ?? .zip) else { return }
        let (library, assets) = (store.library, store.assets)
        run(store, reveal: url) { try ProjectBackup.write(project, from: library, assets: assets, to: url) }
    }

    static func restore(store: LibraryStore) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: ProjectBackup.fileExtension) ?? .zip]
        panel.message = String(localized: "Choose a Frames project backup. It's added as a new project.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url, store: store)
    }

    static func exportVideo(_ board: Storyboard, name: String, store: LibraryStore) {
        guard store.activity == nil, let url = save("\(name).mp4", type: .mpeg4Movie) else { return }
        let (assets, thumbnails) = (store.assets, store.thumbnails)
        store.activity = String(localized: "Exporting video…")
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try await VideoExporter.export(board, to: url, assets: assets, thumbnails: thumbnails)
                }.value
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch { store.warning = String(localized: "The video couldn't be exported: \(error.localizedDescription)") }
            store.activity = nil
        }
    }

    static func exportShotList(_ board: Storyboard, name: String, store: LibraryStore) {
        guard let url = save("\(name) - shot list.csv", type: .commaSeparatedText) else { return }
        // The byte order mark makes spreadsheet apps read accents correctly.
        let text = "\u{FEFF}" + ShotList.csv(board, library: store.library)
        run(store, reveal: url) { try Data(text.utf8).write(to: url, options: .atomic) }
    }

    static func exportDeck(_ project: Project, sections: Set<UUID>, subtitle: String, dark: Bool, store: LibraryStore) {
        guard let url = save("\(project.name) - deck.pdf", type: .pdf) else { return }
        let (library, thumbnails) = (store.library, store.thumbnails)
        run(store, reveal: url) {
            try BoardExporter.pitchDeck(project, sections: sections, subtitle: subtitle, dark: dark,
                                        library: library, thumbnails: thumbnails).write(to: url, options: .atomic)
        }
    }

    /// Packs a project into one file and hands it to AirDrop.
    static func airDrop(_ projectID: UUID? = nil, store: LibraryStore) {
        endTextEditing()
        guard store.activity == nil,
              let project = store.library.projects.first(where: { $0.id == projectID ?? store.library.selectedProjectID })
        else { return }
        let (library, assets) = (store.library, store.assets)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("frames-send-\(UUID().uuidString)")
        let safe = project.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let url = folder.appendingPathComponent("\(safe.isEmpty ? "Project" : safe).\(ProjectBackup.fileExtension)")
        store.activity = String(localized: "Preparing project…")
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try ProjectBackup.write(project, from: library, assets: assets, to: url)
                }.value
                store.activity = nil
                guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: [url]) else {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                    store.warning = String(localized: "AirDrop isn't available. The project file is shown in the Finder so you can send it another way.")
                    return
                }
                service.perform(withItems: [url])
            } catch {
                store.activity = nil
                store.warning = error.localizedDescription
            }
        }
    }

    /// Adds a project file, whether chosen here or opened from the Finder.
    static func open(_ url: URL, store: LibraryStore) {
        let assets = store.assets
        Task {
            do {
                let result = try await Task.detached { try ProjectBackup.read(url, assets: assets) }.value
                store.edit { library in
                    library.projects.append(result.project)
                    library.selectedProjectID = result.project.id
                    // What you've since written about a file wins over the backup.
                    for (name, info) in result.info where library.info?[name] == nil { library.setInfo(info, for: name) }
                }
            } catch { store.warning = error.localizedDescription }
        }
    }

    static func addBlankFrame(section: UUID, project: UUID, aspect: FrameAspect, store: LibraryStore) -> UUID? {
        do {
            let asset = try store.assets.blankFrame(aspect: aspect)
            var added: UUID?
            store.editStoryboard(section, in: project) {
                $0.insert([asset])
                added = $0.frames.last?.id
            }
            return added
        } catch {
            store.warning = String(localized: "A blank frame couldn't be made.")
            return nil
        }
    }

    static func chooseSoundtrack(for section: UUID, in project: UUID, store: LibraryStore) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let assets = store.assets
        Task {
            do {
                let track = try await assets.importSoundtrack(at: url)
                store.editStoryboard(section, in: project) { $0.soundtrack = track }
            } catch { store.warning = String(localized: "That audio file couldn't be used. Try MP3, M4A, WAV or AIFF.") }
        }
    }

    private static func save(_ name: String, type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-")
        panel.allowedContentTypes = [type]
        return panel.runModal() == .OK ? panel.url : nil
    }

    private static func run(_ store: LibraryStore, reveal url: URL, _ work: @escaping @Sendable () throws -> Void) {
        Task {
            do {
                try await Task.detached(priority: .userInitiated, operation: work).value
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch { store.warning = error.localizedDescription }
        }
    }
}
