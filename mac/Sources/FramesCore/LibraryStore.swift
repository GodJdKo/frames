import Foundation
import Observation

/// The single source of truth for the app: holds the library, records undo
/// history and saves changes.
@MainActor @Observable
public final class LibraryStore {
    public private(set) var library: Library
    public var warning: String?
    /// Interface requests that cross views; never saved.
    public var showsSearch = false
    public var reveal: UUID?
    public var showsRecovery = false
    public var showsDeckExport = false
    public var showsTemplates = false
    /// A passing message that needs no answer.
    public private(set) var notice: String?

    public func announce(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(for: .seconds(2.8))
            if notice == text { notice = nil }
        }
    }
    /// The project being saved as a template.
    public var templateSource: UUID?
    /// Describes a long task in progress.
    public var activity: String?

    @ObservationIgnored public let assets: AssetStore
    @ObservationIgnored public let thumbnails: ThumbnailCache
    @ObservationIgnored private let repository: LibraryRepository
    @ObservationIgnored private var undoStack: [Library] = []
    @ObservationIgnored private var redoStack: [Library] = []
    @ObservationIgnored private var coalescingKey: String?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var isDirty = false
    private let historyLimit = 100

    public init(root: URL = LibraryRepository.defaultRoot,
                compressesImages: @escaping @Sendable () -> Bool = { false }) {
        repository = LibraryRepository(root: root)
        assets = AssetStore(root: root, compressesImages: compressesImages)
        thumbnails = ThumbnailCache(store: assets)
        let result = repository.load()
        library = result.library
        warning = result.warning
        // Safe only at launch (no undo history yet) and only for a library we could read.
        if result.warning == nil, FileManager.default.fileExists(atPath: repository.fileURL.path) {
            repository.snapshot()
            assets.prune(keeping: library.referencedAssetNames.union(repository.snapshotAssetNames))
        }
        if library.projects.isEmpty && result.warning == nil {
            library.addProject(named: "Untitled Project")
            scheduleSave()
        }
        if library.selectedProject == nil { library.selectedProjectID = library.projects.first?.id }
    }

    // MARK: Changes

    /// An undoable change. Consecutive changes with the same `coalescing` key
    /// (typing into one field) become a single undo step.
    public func edit(coalescing key: String? = nil, _ change: (inout Library) -> Void) {
        var next = library
        change(&next)
        guard next != library else { return }
        if key == nil || key != coalescingKey {
            undoStack.append(library)
            if undoStack.count > historyLimit { undoStack.removeFirst() }
        }
        coalescingKey = key
        redoStack.removeAll()
        library = next
        scheduleSave()
    }

    /// A change to view state (selection, pan, zoom): saved but not undoable.
    public func navigate(_ change: (inout Library) -> Void) {
        var next = library
        change(&next)
        guard next != library else { return }
        coalescingKey = nil
        library = next
        scheduleSave()
    }

    /// Closes the current typing run, so the next keystroke starts a new undo step.
    public func endCoalescing() { coalescingKey = nil }

    public func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(library)
        restore(previous)
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(library)
        restore(next)
    }

    private func restore(_ snapshot: Library) {
        var result = snapshot
        // Stay where the user is looking, when that place still exists.
        for current in library.projects {
            result.updateProject(current.id) { project in
                if project.sections.contains(where: { $0.id == current.selectedSectionID }) {
                    project.selectedSectionID = current.selectedSectionID
                }
                for section in current.sections {
                    guard case .moodboard(let now) = section.content else { continue }
                    project.updateSection(section.id) {
                        if case .moodboard(var board) = $0.content {
                            board.viewport = now.viewport
                            $0.content = .moodboard(board)
                        }
                    }
                }
            }
        }
        if result.projects.contains(where: { $0.id == library.selectedProjectID }) {
            result.selectedProjectID = library.selectedProjectID
        }
        coalescingKey = nil
        library = result
        scheduleSave()
    }

    // MARK: Convenience

    public func section(_ sectionID: UUID, in projectID: UUID) -> BoardSection? {
        library.projects.first { $0.id == projectID }?.sections.first { $0.id == sectionID }
    }

    public func editStoryboard(_ sectionID: UUID, in projectID: UUID, coalescing key: String? = nil,
                               _ change: (inout Storyboard) -> Void) {
        edit(coalescing: key) { library in
            library.updateProject(projectID) { project in
                project.updateSection(sectionID) {
                    guard case .storyboard(var board) = $0.content else { return }
                    change(&board)
                    $0.content = .storyboard(board)
                }
            }
        }
    }

    public func editMoodboard(_ sectionID: UUID, in projectID: UUID, coalescing key: String? = nil,
                              _ change: (inout Moodboard) -> Void) {
        edit(coalescing: key) { Self.apply(&$0, sectionID, projectID, change) }
    }

    public func setViewport(_ viewport: Viewport, section sectionID: UUID, in projectID: UUID) {
        navigate { Self.apply(&$0, sectionID, projectID) { $0.viewport = viewport } }
    }

    private static func apply(_ library: inout Library, _ sectionID: UUID, _ projectID: UUID,
                              _ change: (inout Moodboard) -> Void) {
        library.updateProject(projectID) { project in
            project.updateSection(sectionID) {
                guard case .moodboard(var board) = $0.content else { return }
                change(&board)
                $0.content = .moodboard(board)
            }
        }
    }

    // MARK: Automatic backups

    public var snapshots: [(url: URL, library: Library)] {
        repository.snapshots().compactMap { url in repository.read(url).map { (url, $0) } }
    }

    /// Brings a project back from a snapshot as a separate copy.
    public func recover(_ project: Project, from old: Library, label: String) {
        var copy = project
        copy.renewIdentifiers()
        copy.name += " (\(label))"
        edit { library in
            library.projects.append(copy)
            library.selectedProjectID = copy.id
            let names = Set(copy.sections.flatMap(\.fileNames))
            for (name, info) in old.info ?? [:] where names.contains(name) && library.info?[name] == nil {
                library.setInfo(info, for: name)
            }
        }
    }

    // MARK: Compression

    /// Converts every stored picture to JPEG XL, including those that only the
    /// automatic backups still use, then deletes the originals. Clears undo
    /// history, which refers to the old files. Returns the bytes saved.
    public func compressLibrary() async -> Int {
        flush()
        let names = library.referencedAssetNames.union(repository.snapshotAssetNames)
        let assets = self.assets
        let results = await Task.detached(priority: .utility) {
            names.sorted().compactMap { name in assets.compressStoredImage(named: name).map { (name, $0) } }
        }.value
        guard !results.isEmpty else { return 0 }
        let renamed = Dictionary(uniqueKeysWithValues: results.map { ($0.0, $0.1.name) })
        guard let next = Library.renamingAssets(in: library, renamed) else { return 0 }
        library = next
        undoStack.removeAll()
        redoStack.removeAll()
        coalescingKey = nil
        isDirty = true
        flush()
        // Keep the originals unless the library now points at the new files on disk.
        guard !isDirty else { return 0 }
        repository.renameAssetsInSnapshots(renamed)
        assets.prune(keeping: library.referencedAssetNames.union(repository.snapshotAssetNames))
        return results.reduce(0) { $0 + $1.1.saved }
    }

    // MARK: Saving

    private func scheduleSave() {
        isDirty = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    public func flush() {
        guard isDirty else { return }
        do {
            try repository.save(library)
            isDirty = false
        } catch {
            warning = String(localized: "Changes could not be saved: \(error.localizedDescription)")
        }
    }
}

extension LibraryStore {
    public func editPalette(_ sectionID: UUID, in projectID: UUID, coalescing key: String? = nil,
                            _ change: (inout ColourPalette) -> Void) {
        edit(coalescing: key) { library in
            library.updateProject(projectID) { project in
                project.updateSection(sectionID) {
                    guard case .palette(var palette) = $0.content else { return }
                    change(&palette)
                    $0.content = .palette(palette)
                }
            }
        }
    }
}
