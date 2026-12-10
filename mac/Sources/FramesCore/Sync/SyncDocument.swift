import Foundation
import Automerge

/// The Automerge document that holds the synced library, next to library.json. library.json stays the
/// file both apps read; this document is what devices exchange and merge. docs/sync.md describes it.
public final class SyncDocument {
    public private(set) var document: Document

    public init(_ document: Document = Document()) { self.document = document }

    public convenience init(data: Data) throws { self.init(try Document(data)) }

    public func save() -> Data { document.save() }

    /// Another device's document folded into this one.
    public func merge(_ other: SyncDocument) throws { try document.merge(other: other.document) }

    public func fork() -> SyncDocument { SyncDocument(document.fork()) }

    /// This device joins another device's library: `theirs` is that library's document. What this device
    /// had is added to it, never taken away from it: projects, templates and file details the other library
    /// lacks are added, and where both have the same project this device's version is written over theirs.
    public static func join(_ theirs: SyncDocument, mine: Library) throws -> SyncDocument {
        var combined = try SyncTree.library(theirs.tree())
        func merged<T: Identifiable>(_ list: [T], _ extra: [T]) -> [T] {
            var out = list
            for item in extra {
                if let i = out.firstIndex(where: { $0.id == item.id }) { out[i] = item } else { out.append(item) }
            }
            return out
        }
        combined.projects = merged(combined.projects, mine.projects)
        let templates = merged(combined.templates ?? [], mine.templates ?? [])
        if !templates.isEmpty { combined.templates = templates }
        let info = (combined.info ?? [:]).merging(mine.info ?? [:]) { _, own in own }
        if !info.isEmpty { combined.info = info }
        try theirs.absorb(combined)
        return theirs
    }

    // MARK: Writing

    /// Applies operations made on this device. A place whose parent another device deleted is skipped.
    public func apply(_ ops: [SyncOp]) throws {
        for op in ops {
            guard let last = op.path.last, let parent = try map(at: op.path.dropLast()) else { continue }
            switch op {
            case .delete:
                if try document.get(obj: parent, key: last) != nil { try document.delete(obj: parent, key: last) }
            case .text(let path, let words):
                if case .Object(let id, .Text)? = try document.get(obj: parent, key: last) {
                    try document.updateText(obj: id, value: words)
                } else {
                    try write(.string(words), in: parent, key: last, path: path)
                }
            case .put(let path, let value):
                try write(value, in: parent, key: last, path: path)
            }
        }
    }

    /// Brings the document in line with a library read from library.json, as edits made on this device.
    public func absorb(_ library: Library) throws {
        let current = try tree()
        try apply(SyncTree.diff(current, try SyncTree.tree(library, base: current)))
    }

    private func map(at path: ArraySlice<String>) throws -> ObjId? {
        var id = ObjId.ROOT
        for key in path {
            guard case .Object(let child, .Map)? = try document.get(obj: id, key: key) else { return nil }
            id = child
        }
        return id
    }

    private func write(_ value: Json, in parent: ObjId, key: String, path: [String]) throws {
        switch value {
        case .object(let fields):
            let id = try document.putObject(obj: parent, key: key, ty: .Map)
            for (k, v) in fields.sorted(by: { $0.key < $1.key }) { try write(v, in: id, key: k, path: path + [k]) }
        case .array(let items):
            let id = try document.putObject(obj: parent, key: key, ty: .List)
            for (i, item) in items.enumerated() { try insert(item, in: id, at: UInt64(i)) }
        case .string(let words) where SyncTree.isText(path):
            let id = try document.putObject(obj: parent, key: key, ty: .Text)
            try document.updateText(obj: id, value: words)
        default:
            try document.put(obj: parent, key: key, value: Self.scalar(value))
        }
    }

    private func insert(_ value: Json, in list: ObjId, at index: UInt64) throws {
        switch value {
        case .object(let fields):
            let id = try document.insertObject(obj: list, index: index, ty: .Map)
            for (k, v) in fields.sorted(by: { $0.key < $1.key }) { try write(v, in: id, key: k, path: [k]) }
        case .array(let items):
            let id = try document.insertObject(obj: list, index: index, ty: .List)
            for (i, item) in items.enumerated() { try insert(item, in: id, at: UInt64(i)) }
        default:
            try document.insert(obj: list, index: index, value: Self.scalar(value))
        }
    }

    /// Whole numbers are stored as integers, as the Windows app does.
    private static func scalar(_ value: Json) -> ScalarValue {
        switch value {
        case .bool(let b): .Boolean(b)
        case .number(let n) where n.rounded() == n && abs(n) < 9e15: .Int(Int64(n))
        case .number(let n): .F64(n)
        case .string(let s): .String(s)
        default: .Null
        }
    }

    // MARK: Reading

    /// The document as a plain tree.
    public func tree() throws -> Json { try read(.ROOT) }

    private func read(_ id: ObjId) throws -> Json {
        switch document.objectType(obj: id) {
        case .Map:
            var out: [String: Json] = [:]
            for (key, value) in try document.mapEntries(obj: id) { out[key] = try read(value) }
            return .object(out)
        case .List:
            return .array(try document.values(obj: id).map(read))
        case .Text:
            return .string(try document.text(obj: id))
        }
    }

    private func read(_ value: Value) throws -> Json {
        switch value {
        case .Object(let id, _): return try read(id)
        case .Scalar(let scalar):
            switch scalar {
            case .String(let s): return .string(s)
            case .Int(let i): return .number(Double(i))
            case .Uint(let i): return .number(Double(i))
            case .F64(let d): return .number(d)
            case .Counter(let i): return .number(Double(i))
            case .Boolean(let b): return .bool(b)
            case .Timestamp(let date): return .number(date.timeIntervalSince1970 * 1000)
            default: return .null
            }
        }
    }
}

/// Reads and writes Sync/library.automerge and device.json in the data folder.
public struct SyncFiles {
    public let root: URL
    public var documentURL: URL { root.appendingPathComponent("Sync/library.automerge") }
    public var deviceURL: URL { root.appendingPathComponent("device.json") }

    public init(root: URL) { self.root = root }

    public func loadDocument() throws -> SyncDocument? {
        guard FileManager.default.fileExists(atPath: documentURL.path) else { return nil }
        return try SyncDocument(data: Data(contentsOf: documentURL))
    }

    public func save(_ document: SyncDocument) throws {
        try FileManager.default.createDirectory(at: documentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try document.save().write(to: documentURL, options: .atomic)
    }

    public func loadDevice() -> DeviceState {
        (try? Data(contentsOf: deviceURL)).flatMap { try? JSONDecoder().decode(DeviceState.self, from: $0) } ?? DeviceState()
    }

    public func save(_ device: DeviceState) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(device).write(to: deviceURL, options: .atomic)
    }
}
