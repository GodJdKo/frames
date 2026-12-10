import Foundation
import CryptoKit

/// Picture, video, sound and font files between devices (docs/sync.md, "Files"). The document lists each
/// file the library uses with its SHA-256 and size; a device that lacks one fetches it from any paired
/// device that has it, a piece at a time, and keeps it only if it matches. Windows: files.ts.
public enum SyncAssets {
    /// Each request asks for this much of a file.
    public static let part = 512 * 1024

    public struct Entry: Equatable, Sendable {
        public var sha256: String
        public var bytes: Int
    }

    /// The file list in a document tree.
    public static func list(_ tree: Json) -> [String: Entry] {
        guard case .object(let list)? = tree["assets"] else { return [:] }
        var out: [String: Entry] = [:]
        for (name, entry) in list {
            if let sha = entry["sha256"]?.text, case .number(let bytes)? = entry["bytes"] { out[name] = Entry(sha256: sha, bytes: Int(bytes)) }
        }
        return out
    }

    /// Every file the library refers to, those of `first` (a project id) first.
    public static func referenced(_ tree: Json, first: String? = nil) -> [String] {
        var names: [String] = []
        func walk(_ value: Json?) {
            switch value {
            case .array(let a)?: a.forEach(walk)
            case .object(let o)?:
                for key in o.keys.sorted() {
                    if key == "fileName", let name = o[key]?.text { names.append(name) } else { walk(o[key]) }
                }
            case .string(let text)? where text.contains(NoteMarkup.imageScheme):
                // Pictures shown in notes.
                names += NoteMarkup.images(in: text).map(\.fileName)
            default: break
            }
        }
        if let first, let project = tree["projects"]?[first] { walk(project) }
        walk(tree["projects"])
        walk(tree["templates"])
        var seen: Set<String> = []
        return names.filter { seen.insert($0).inserted }
    }

    static func plain(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.contains("\\") && !name.hasPrefix(".")
    }

    public static func hash(_ url: URL) throws -> Entry {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var bytes = 0
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
            bytes += chunk.count
        }
        return Entry(sha256: hasher.finalize().map { String(format: "%02x", $0) }.joined(), bytes: bytes)
    }

    /// Operations adding files this device has and the list lacks. Reads files: call it off the main thread.
    public static func listOwnFiles(_ tree: Json, assets: URL) -> [SyncOp] {
        let known = list(tree)
        var ops: [SyncOp] = []
        if tree["assets"] == nil { ops.append(.put(["assets"], .object([:]))) }
        for name in referenced(tree) where known[name] == nil && plain(name) {
            let url = assets.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path), let entry = try? hash(url) else { continue }
            ops.append(.put(["assets", name], .object(["sha256": .string(entry.sha256), "bytes": .number(Double(entry.bytes))])))
        }
        return ops
    }
}

/// What the sync service needs to read and store files.
@MainActor
public protocol SyncFileStore: AnyObject {
    /// Files the library refers to and this device lacks, the most wanted first.
    func wanted() -> [String]
    func read(_ name: String, offset: Int, length: Int) -> (data: Data, total: Int)?
    /// How much of a file has already arrived.
    func received(_ name: String) -> Int
    /// Stores a piece: .done once the whole file is in and matches its hash, .bad when it doesn't (it is thrown away).
    func write(_ name: String, offset: Int, total: Int, data: Data) -> SyncPieceResult
}

public enum SyncPieceResult { case more, done, bad }

/// Files in Assets/, pieces still arriving in Sync/incoming/.
@MainActor
public final class SyncAssetFiles: SyncFileStore {
    let assets: URL
    let incoming: URL
    let tree: () -> Json
    let selectedProject: () -> String?

    public init(assets: URL, incoming: URL, tree: @escaping () -> Json, selectedProject: @escaping () -> String?) {
        self.assets = assets
        self.incoming = incoming
        self.tree = tree
        self.selectedProject = selectedProject
    }

    private func has(_ name: String) -> Bool {
        SyncAssets.plain(name) && FileManager.default.fileExists(atPath: assets.appendingPathComponent(name).path)
    }

    public func wanted() -> [String] {
        let tree = tree()
        let list = SyncAssets.list(tree)
        return SyncAssets.referenced(tree, first: selectedProject()).filter { list[$0] != nil && SyncAssets.plain($0) && !has($0) }
    }

    public func read(_ name: String, offset: Int, length: Int) -> (data: Data, total: Int)? {
        guard has(name), let handle = try? FileHandle(forReadingFrom: assets.appendingPathComponent(name)) else { return nil }
        defer { try? handle.close() }
        guard let total = try? handle.seekToEnd(), offset >= 0, offset <= Int(total) else { return nil }
        try? handle.seek(toOffset: UInt64(offset))
        let data = (try? handle.read(upToCount: min(length, Int(total) - offset))) ?? Data()
        return (data, Int(total))
    }

    public func received(_ name: String) -> Int {
        let url = incoming.appendingPathComponent(name)
        guard SyncAssets.plain(name), let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int else { return 0 }
        return size
    }

    public func write(_ name: String, offset: Int, total: Int, data: Data) -> SyncPieceResult {
        guard let entry = SyncAssets.list(tree())[name], SyncAssets.plain(name), entry.bytes == total else { return .bad }
        let url = incoming.appendingPathComponent(name)
        let manager = FileManager.default
        guard offset == received(name) else {
            try? manager.removeItem(at: url)
            return .bad
        }
        do {
            try manager.createDirectory(at: incoming, withIntermediateDirectories: true)
            if !manager.fileExists(atPath: url.path) { manager.createFile(atPath: url.path, contents: nil) }
            let handle = try FileHandle(forWritingTo: url)
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
            try handle.close()
            let size = offset + data.count
            if size < total { return .more }
            guard size == total, try SyncAssets.hash(url) == entry else {
                try? manager.removeItem(at: url)
                return .bad
            }
            try manager.createDirectory(at: assets, withIntermediateDirectories: true)
            try manager.moveItem(at: url, to: assets.appendingPathComponent(name))
            return .done
        } catch {
            try? manager.removeItem(at: url)
            return .bad
        }
    }
}
