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
    @ObservationIgnored private var undoStack: [Step] = []
    @ObservationIgnored private var redoStack: [Step] = []
    @ObservationIgnored private let syncFiles: SyncFiles
    /// The synced copy of the library (docs/sync.md). Nil when it could not be opened: the app then
    /// works as before, on library.json alone.
    @ObservationIgnored public private(set) var syncDocument: SyncDocument?
    /// Pairing and syncing with the person's other devices. Nil until `startSync`, and in tests.
    public private(set) var sync: SyncService?
    /// How many times each file arrived from another device, so that views showing it load it again.
    public private(set) var arrivals: [String: Int] = [:]
    @ObservationIgnored private var listingFiles = false
    /// The library as the document last received it.
    @ObservationIgnored private var syncedTree: Json = .object([:])

    /// One undoable change: the library just before and just after it.
    private struct Step {
        var before: Library
        var after: Library
    }
    @ObservationIgnored private var coalescingKey: String?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var isDirty = false
    private let historyLimit = 100

    public init(root: URL = LibraryRepository.defaultRoot) {
        repository = LibraryRepository(root: root)
        assets = AssetStore(root: root)
        thumbnails = ThumbnailCache(store: assets)
        syncFiles = SyncFiles(root: root)
        let result = repository.load()
        library = result.library
        warning = result.warning
        if result.warning == nil { openSyncDocument(hasLibraryFile: FileManager.default.fileExists(atPath: repository.fileURL.path)) }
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
        if key != nil, key == coalescingKey, !undoStack.isEmpty {
            undoStack[undoStack.count - 1].after = next
        } else {
            undoStack.append(Step(before: library, after: next))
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
        guard let step = undoStack.popLast() else { return }
        redoStack.append(step)
        replay(from: step.after, to: step.before)
    }

    public func redo() {
        guard let step = redoStack.popLast() else { return }
        undoStack.append(step)
        replay(from: step.before, to: step.after)
    }

    /// Replays a step backwards or forwards on the library as it is now. Only what that step changed is
    /// touched, so a change that arrived from another device since stays. Where the user is looking stays too.
    private func replay(from: Library, to: Library) {
        do {
            let current = try SyncTree.tree(library, base: syncedTree)
            let result = SyncTree.rebase(current, from: try SyncTree.tree(from, base: current),
                                         to: try SyncTree.tree(to, base: current)) ?? current
            coalescingKey = nil
            library = try SyncTree.library(result, device: DeviceState(library: library))
            scheduleSave()
        } catch {
            warning = String(localized: "Changes could not be saved: \(error.localizedDescription)")
        }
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
            let shared = try saveSyncDocument()
            try repository.save(library)
            isDirty = false
            if shared {
                sync?.localChange()
                listFiles()
            }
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

// MARK: Sync document

extension LibraryStore {
    /// First launch with sync: the document is made from library.json. Later, anything library.json has
    /// that the document lacks (written by an older version of the app) is taken in as a local edit.
    fileprivate func openSyncDocument(hasLibraryFile: Bool) {
        do {
            let document = try syncFiles.loadDocument() ?? SyncDocument()
            if hasLibraryFile { try document.absorb(library) }
            try syncFiles.save(document)
            let device = DeviceState(library: library, previous: syncFiles.loadDevice())
            syncedTree = try document.tree()
            if hasLibraryFile { library = try SyncTree.library(syncedTree, device: device) }
            syncDocument = document
        } catch {
            syncDocument = nil
            warning = String(localized: "Sync is off: \(error.localizedDescription)")
        }
    }

    /// Returns whether the document changed.
    fileprivate func saveSyncDocument() throws -> Bool {
        syncFiles.save(DeviceState(library: library, previous: syncFiles.loadDevice()))
        guard let syncDocument else { return false }
        let tree = try SyncTree.tree(library, base: syncedTree)
        let ops = SyncTree.diff(syncedTree, tree)
        guard !ops.isEmpty else { return false }
        try syncDocument.apply(ops)
        try syncFiles.save(syncDocument)
        syncedTree = tree
        return true
    }
}

extension LibraryStore: SyncLibrary {
    /// Starts looking for the person's other devices on the network. The app calls it once at launch.
    public func startSync(deviceName: String) {
        guard sync == nil, syncDocument != nil else { return }
        let service = SyncService(folder: syncFiles.root.appendingPathComponent("Sync"), deviceName: deviceName, library: self)
        service.files = SyncAssetFiles(assets: assets.directory, incoming: syncFiles.root.appendingPathComponent("Sync/incoming"),
                                       tree: { [weak self] in (try? self?.syncDocument?.tree()) ?? .object([:]) },
                                       selectedProject: { [weak self] in self?.library.selectedProjectID?.uuidString })
        sync = service
        service.start()
        listFiles()
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.listFiles()
                self?.sync?.fetchFiles()
            }
        }
    }

    /// Adds this device's files to the document's file list, so that other devices can fetch them.
    /// Hashing reads the files, so it runs off the main thread.
    func listFiles() {
        guard !listingFiles, let syncDocument, let tree = try? syncDocument.tree() else { return }
        listingFiles = true
        let directory = assets.directory
        Task {
            let ops = await Task.detached(priority: .utility) { SyncAssets.listOwnFiles(tree, assets: directory) }.value
            listingFiles = false
            guard !ops.isEmpty, let document = self.syncDocument else { return }
            do {
                try document.apply(ops)
                try syncFiles.save(document)
                syncedTree = SyncTree.apply(syncedTree, ops)
                sync?.localChange()
            } catch {}
        }
    }

    public func fileArrived(_ name: String) {
        arrivals[name, default: 0] += 1
    }

    /// Another device changed the document. Changes made here and not yet saved are replayed on top, so
    /// nothing typed in the last moment is lost; undo only ever touches its own changes.
    public func remoteChanged() {
        guard let syncDocument else { return }
        do {
            let remote = try syncDocument.tree()
            let pending = SyncTree.diff(syncedTree, try SyncTree.tree(library, base: syncedTree))
            syncedTree = remote
            library = try SyncTree.library(SyncTree.apply(remote, pending), device: DeviceState(library: library))
            try syncFiles.save(syncDocument)
            isDirty = true
            if pending.isEmpty {
                try repository.save(library)
                isDirty = false
            } else {
                scheduleSave()
            }
        } catch {
            warning = String(localized: "Changes could not be saved: \(error.localizedDescription)")
        }
    }

    public func join(_ theirs: SyncDocument) {
        do {
            flush()
            // Saved first, so nothing is left pending: the joined library then simply replaces this one.
            syncDocument = try SyncDocument.join(theirs, mine: library)
            remoteChanged()
        } catch {
            warning = String(localized: "Changes could not be saved: \(error.localizedDescription)")
        }
    }
}
