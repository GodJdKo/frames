import XCTest
@testable import FramesCore

/// docs/sync-fixtures.json is written by the Windows tests. Both apps must build the same trees,
/// operations and order keys from the same library, or two devices would disagree.
private let fixtures: Json = {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../docs/sync-fixtures.json").standardized
    return Json(any: try! JSONSerialization.jsonObject(with: Data(contentsOf: url)))
}()

private func list(_ value: Json?) -> [Json] {
    if case .array(let a)? = value { return a }
    return []
}

private func op(_ json: Json) -> SyncOp {
    let path = list(json["path"]).compactMap(\.text)
    switch json["op"]?.text {
    case "del": return .delete(path)
    case "text": return .text(path, json["value"]?.text ?? "")
    default: return .put(path, json["value"] ?? .null)
    }
}

private func library(_ json: Json) throws -> Library { try json.decode(Library.self) }

final class SyncTests: XCTestCase {
    func testOrderKeysMatchWindows() {
        for c in list(fixtures["orderKeys"]) {
            XCTAssertEqual(OrderKey.between(c["a"]!.text!, c["b"]?.text), c["key"]?.text)
        }
        for c in list(fixtures["spreads"]) {
            guard case .number(let count)? = c["count"] else { return XCTFail() }
            XCTAssertEqual(OrderKey.spread(c["a"]!.text!, c["b"]?.text, count: Int(count)), list(c["keys"]).compactMap(\.text))
        }
        for c in list(fixtures["assignments"]) {
            let previous = (c["previous"]?.dict ?? [:]).compactMapValues(\.text)
            XCTAssertEqual(OrderKey.assign(list(c["ids"]).compactMap(\.text), previous: previous), list(c["keys"]).compactMap(\.text))
        }
    }

    func testAppendingStaysShort() {
        var last = ""
        for _ in 0..<1000 { last = OrderKey.between(last, nil) }
        XCTAssertLessThan(last.count, 40)
    }

    func testTreesAndOperationsMatchWindows() throws {
        for c in list(fixtures["cases"]) {
            let name = c["name"]?.text ?? ""
            let before: Json = c["before"] == .null ? .object([:]) : try SyncTree.tree(library(c["before"]!))
            XCTAssertEqual(before, c["beforeTree"], name)
            let afterLibrary = try library(c["after"]!)
            let after = try SyncTree.tree(afterLibrary, base: before)
            XCTAssertEqual(after, c["afterTree"], name)
            XCTAssertEqual(SyncTree.diff(before, after), list(c["ops"]).map(op), name)
            XCTAssertEqual(SyncTree.apply(before, SyncTree.diff(before, after)), after, name)
            XCTAssertEqual(try Json(encoding: DeviceState(library: afterLibrary)), c["device"], name)
            XCTAssertEqual(try SyncTree.library(after, device: DeviceState(library: afterLibrary)), afterLibrary, name)
        }
    }

    func testDocumentMergesTwoDevices() throws {
        let lib = try library(list(fixtures["cases"]).first!["after"]!)
        let shared = SyncDocument()
        try shared.absorb(lib)
        let base = try shared.tree()
        XCTAssertEqual(try SyncTree.library(base, device: DeviceState(library: lib)), lib)

        let original = lib.projects[0].name
        var a = lib, b = lib
        a.projects[0].name = original + " one"
        b.updateProject(b.projects[0].id) { $0.name = "The " + original }
        b.deleteProject(b.projects[1].id)
        let docA = shared.fork(), docB = shared.fork()
        try docA.apply(SyncTree.diff(base, try SyncTree.tree(a, base: base)))
        try docB.apply(SyncTree.diff(base, try SyncTree.tree(b, base: base)))
        try docA.merge(docB)
        let merged = try SyncTree.library(try docA.tree(), device: DeviceState(library: lib))
        XCTAssertEqual(merged.projects[0].name, "The \(original) one")
        XCTAssertEqual(merged.projects.count, lib.projects.count - 1)

        // Saved and read back, it is the same document.
        XCTAssertEqual(try SyncDocument(data: docA.save()).tree(), try docA.tree())
    }

    @MainActor func testUndoKeepsAChangeFromElsewhere() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("frames-sync-\(UUID().uuidString)")
        let store = LibraryStore(root: root)
        let first = store.library.projects[0].id
        store.edit { $0.updateProject(first) { $0.name = "Mine" } }
        var second = UUID()
        store.edit { second = $0.addProject(named: "Other") }
        store.undo()
        XCTAssertNil(store.library.projects.first { $0.id == second })
        XCTAssertEqual(store.library.projects.first { $0.id == first }?.name, "Mine")
        store.undo()
        XCTAssertNotEqual(store.library.projects.first { $0.id == first }?.name, "Mine")
        store.redo()
        XCTAssertEqual(store.library.projects.first { $0.id == first }?.name, "Mine")
        store.flush()
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Sync/library.automerge").path))
        let reopened = LibraryStore(root: root)
        XCTAssertEqual(reopened.library.projects.map(\.name), store.library.projects.map(\.name))
    }
}
