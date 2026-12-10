import Foundation

/// A JSON value, as the sync layer handles the library.
public enum Json: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([Json])
    case object([String: Json])

    public subscript(key: String) -> Json? {
        if case .object(let o) = self { return o[key] }
        return nil
    }

    var dict: [String: Json]? {
        if case .object(let o) = self { return o }
        return nil
    }

    var text: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    init(any value: Any) {
        switch value {
        case let n as NSNumber where CFGetTypeID(n) == CFBooleanGetTypeID(): self = .bool(n.boolValue)
        case let n as NSNumber: self = .number(n.doubleValue)
        case let s as String: self = .string(s)
        case let a as [Any]: self = .array(a.map(Json.init(any:)))
        case let o as [String: Any]: self = .object(o.mapValues(Json.init(any:)))
        default: self = .null
        }
    }

    var any: Any {
        switch self {
        case .null: NSNull()
        case .bool(let b): b
        case .number(let n): n.rounded() == n && abs(n) < 1e15 ? Int(n) as Any : n
        case .string(let s): s
        case .array(let a): a.map(\.any)
        case .object(let o): o.mapValues(\.any)
        }
    }

    public init<T: Encodable>(encoding value: T) throws {
        let data = try JSONEncoder().encode(value)
        self.init(any: try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
    }

    public func decode<T: Decodable>(_ type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: any, options: [.fragmentsAllowed]))
    }
}

/// What only matters to one device: never synced, kept in device.json.
public struct DeviceState: Codable, Equatable, Sendable {
    public var selectedProjectID: String?
    /// Section open in each project.
    public var sections: [String: String] = [:]
    /// Where each moodboard is scrolled and zoomed, by section.
    public var viewports: [String: Viewport] = [:]

    public init() {}

    /// Device state as the library holds it now, on top of what was known before.
    public init(library: Library, previous: DeviceState = DeviceState()) {
        self = previous
        if let id = library.selectedProjectID { selectedProjectID = id.uuidString }
        for project in library.projects {
            sections[project.id.uuidString] = project.selectedSectionID.uuidString
            for section in project.sections {
                if case .moodboard(let board) = section.content { viewports[section.id.uuidString] = board.viewport }
            }
        }
    }
}

/// One change to a place in the tree. `text` changes words that already exist there.
public enum SyncOp: Equatable, Sendable {
    case put([String], Json)
    case delete([String])
    case text([String], String)

    public var path: [String] {
        switch self {
        case .put(let p, _), .delete(let p), .text(let p, _): p
        }
    }
}

/// The library as the sync layer sees it. docs/sync.md describes this shape; the Windows app (tree.ts)
/// builds exactly the same tree, operations and order keys.
///
/// - Lists of things with an `id` become maps keyed by that id, each element carrying its place in `~order`.
/// - What only matters to one device (the selected project and section, where each moodboard is scrolled)
///   is left out and kept in a DeviceState instead.
/// - Everything else keeps the JSON shape that library.json has.
public enum SyncTree {
    public static let order = "~order"
    /// Fields that hold a list of elements with ids. They become maps keyed by id.
    public static let keyed: Set<String> = ["projects", "sections", "frames", "items", "templates", "categories", "colors", "strokes"]
    /// Words people type. Two devices editing one of these at once are merged letter by letter.
    public static let textFields: Set<String> = ["name", "note", "title", "author", "sample", "scene"]
    /// Parts of the document the library itself doesn't hold. They are carried over untouched.
    public static let documentOnly = ["assets"]

    public static func isText(_ path: [String]) -> Bool {
        guard let last = path.last else { return false }
        return textFields.contains(last) || (last == "_0" && path.dropLast().last == "text")
    }

    // MARK: Library <-> tree

    /// The library as a tree, reusing the order keys of `base` (the tree as it was) wherever the order still holds.
    public static func tree(_ library: Library, base: Json? = nil) throws -> Json {
        guard case .object(var lib) = try Json(encoding: library) else { return .object([:]) }
        lib["selectedProjectID"] = nil
        if case .array(let projects)? = lib["projects"] {
            lib["projects"] = .array(projects.map { project in
                guard case .object(var p) = project else { return project }
                p["selectedSectionID"] = nil
                if case .array(let sections)? = p["sections"] {
                    p["sections"] = .array(sections.map(withoutViewport))
                }
                return .object(p)
            })
        }
        guard case .object(var tree) = keyLists(.object(lib), base: base) else { return .object([:]) }
        for key in documentOnly { if let kept = base?[key] { tree[key] = kept } }
        return .object(tree)
    }

    private static func withoutViewport(_ section: Json) -> Json {
        guard case .object(var s) = section, case .object(var content)? = s["content"],
              case .object(var mood)? = content["moodboard"], case .object(var board)? = mood["_0"] else { return section }
        board["viewport"] = nil
        mood["_0"] = .object(board)
        content["moodboard"] = .object(mood)
        s["content"] = .object(content)
        return .object(s)
    }

    private static func keyLists(_ value: Json, base: Json?) -> Json {
        switch value {
        case .array(let a): return .array(a.map { keyLists($0, base: nil) })
        case .object(let o):
            let old = base?.dict ?? [:]
            var out: [String: Json] = [:]
            for (key, v) in o {
                if keyed.contains(key), case .array(let list) = v { out[key] = keyedMap(list, base: old[key]) }
                else { out[key] = keyLists(v, base: old[key]) }
            }
            return .object(out)
        default: return value
        }
    }

    private static func keyedMap(_ list: [Json], base: Json?) -> Json {
        let old = base?.dict ?? [:]
        var previous: [String: String] = [:]
        for (id, element) in old { if let key = element[order]?.text { previous[id] = key } }
        var seen: Set<String> = []
        let elements: [(String, [String: Json])] = list.compactMap { element in
            guard case .object(let o) = element, let id = o["id"]?.text, seen.insert(id).inserted else { return nil }
            return (id, o)
        }
        let keys = OrderKey.assign(elements.map(\.0), previous: previous)
        var out: [String: Json] = [:]
        for (i, (id, element)) in elements.enumerated() {
            var rest = element
            rest["id"] = nil
            guard case .object(var keyedRest) = keyLists(.object(rest), base: old[id]) else { continue }
            keyedRest[order] = .string(keys[i])
            out[id] = .object(keyedRest)
        }
        return .object(out)
    }

    /// Back to a library, with this device's own view state put back in.
    public static func library(_ tree: Json, device: DeviceState = DeviceState()) throws -> Library {
        guard case .object(var lib) = unkeyLists(tree) else { return Library() }
        for key in documentOnly { lib[key] = nil }
        var projects: [Json] = []
        if case .array(let list)? = lib["projects"] {
            projects = list.map { project in
                guard case .object(var p) = project else { return project }
                var sections: [Json] = []
                if case .array(let s)? = p["sections"] { sections = s }
                let ids = sections.compactMap { $0["id"]?.text }
                let id = p["id"]?.text ?? ""
                if let wanted = device.sections[id], ids.contains(wanted) { p["selectedSectionID"] = .string(wanted) }
                else if let first = ids.first { p["selectedSectionID"] = .string(first) }
                p["sections"] = .array(sections.map { withViewport($0, device: device) })
                return .object(p)
            }
        }
        lib["projects"] = .array(projects)
        if lib["version"] == nil { lib["version"] = .number(1) }
        let ids = projects.compactMap { $0["id"]?.text }
        if let wanted = device.selectedProjectID, ids.contains(wanted) { lib["selectedProjectID"] = .string(wanted) }
        else if let first = ids.first { lib["selectedProjectID"] = .string(first) }
        return try Json.object(lib).decode(Library.self)
    }

    private static func withViewport(_ section: Json, device: DeviceState) -> Json {
        guard case .object(var s) = section, case .object(var content)? = s["content"],
              case .object(var mood)? = content["moodboard"], case .object(var board)? = mood["_0"] else { return section }
        let viewport = s["id"]?.text.flatMap { device.viewports[$0] } ?? Viewport()
        board["viewport"] = (try? Json(encoding: viewport)) ?? .null
        mood["_0"] = .object(board)
        content["moodboard"] = .object(mood)
        s["content"] = .object(content)
        return .object(s)
    }

    private static func unkeyLists(_ value: Json) -> Json {
        switch value {
        case .array(let a): return .array(a.map(unkeyLists))
        case .object(let o):
            var out: [String: Json] = [:]
            for (key, v) in o {
                if keyed.contains(key), case .object(let elements) = v {
                    let sorted = elements.compactMap { id, el in el.dict.map { (id, $0) } }.sorted { a, b in
                        let ka = a.1[order]?.text ?? "", kb = b.1[order]?.text ?? ""
                        return ka != kb ? ka < kb : a.0 < b.0
                    }
                    out[key] = .array(sorted.map { id, el in
                        var rest = el
                        rest[order] = nil
                        guard case .object(var plain) = unkeyLists(.object(rest)) else { return .null }
                        plain["id"] = .string(id)
                        return .object(plain)
                    })
                } else {
                    out[key] = unkeyLists(v)
                }
            }
            return .object(out)
        default: return value
        }
    }

    // MARK: Operations

    /// The operations that turn `from` into `to`, in a stable order (keys sorted).
    public static func diff(_ from: Json?, _ to: Json?, path: [String] = []) -> [SyncOp] {
        if case .object(let a)? = from, case .object(let b)? = to {
            var ops: [SyncOp] = []
            for key in Set(a.keys).union(b.keys).sorted() {
                if b[key] == nil { ops.append(.delete(path + [key])) }
                else if a[key] == nil { ops.append(.put(path + [key], b[key]!)) }
                else { ops += diff(a[key], b[key], path: path + [key]) }
            }
            return ops
        }
        if from == to { return [] }
        guard let to else { return [.delete(path)] }
        if case .string? = from, case .string(let words) = to, isText(path) { return [.text(path, words)] }
        return [.put(path, to)]
    }

    /// Applies operations to a plain tree. A place whose parent is gone (deleted elsewhere) is skipped.
    public static func apply(_ tree: Json, _ ops: [SyncOp]) -> Json {
        var tree = tree
        for op in ops {
            let value: Json?
            switch op {
            case .put(_, let v): value = v
            case .text(_, let s): value = .string(s)
            case .delete: value = nil
            }
            tree = setting(tree, op.path[...], to: value) ?? tree
        }
        return tree
    }

    private static func setting(_ node: Json, _ path: ArraySlice<String>, to value: Json?) -> Json? {
        guard case .object(var o) = node, let key = path.first else { return nil }
        if path.count == 1 {
            o[key] = value
            return .object(o)
        }
        guard let child = o[key], let changed = setting(child, path.dropFirst(), to: value) else { return nil }
        o[key] = changed
        return .object(o)
    }

    /// `current` with the change from `from` to `to` replayed on it, but only where `current` still holds
    /// what `from` had. Undo uses it so that undoing a step never takes back what another device changed since.
    public static func rebase(_ current: Json?, from: Json?, to: Json?) -> Json? {
        if from == to { return current }
        if current == from { return to }
        if case .object(var out)? = current, case .object(let a)? = from, case .object(let b)? = to {
            for key in Set(a.keys).union(b.keys) {
                out[key] = rebase(out[key], from: a[key], to: b[key])
            }
            return .object(out)
        }
        return current
    }
}
