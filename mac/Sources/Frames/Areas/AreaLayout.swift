import SwiftUI

/// What an area of the window shows. Like Blender's editors: any area can become any kind.
enum AreaKind: String, Codable, CaseIterable {
    /// A section of the project: the one picked in the tab bar, or one chosen for this area.
    case board
    /// Websites and Are.na, to collect references.
    case browse
    /// The project's notes.
    case notes

    var title: LocalizedStringKey {
        switch self {
        case .board: "Board"
        case .browse: "Browse"
        case .notes: "Notes"
        }
    }

    var symbol: String {
        switch self {
        case .board: "square.grid.2x2"
        case .browse: "globe"
        case .notes: "note.text"
        }
    }
}

struct Area: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: AreaKind
    /// For a board: the section it keeps showing, or nil to follow the tab bar.
    var sectionID: UUID?
}

enum AreaAxis: String, Codable {
    /// Side by side.
    case horizontal
    /// One above the other.
    case vertical
}

/// The window's areas: one area, or a split into two smaller layouts.
indirect enum AreaNode: Codable, Equatable {
    case leaf(Area)
    /// `fraction` is the share of the first part, left or top.
    case split(id: UUID, axis: AreaAxis, fraction: Double, first: AreaNode, second: AreaNode)

    var leaves: [Area] {
        switch self {
        case .leaf(let area): [area]
        case .split(_, _, _, let first, let second): first.leaves + second.leaves
        }
    }

    /// Replaces the area `id` with `node`.
    func replacing(_ id: UUID, with node: AreaNode) -> AreaNode {
        switch self {
        case .leaf(let area): area.id == id ? node : self
        case .split(let sid, let axis, let fraction, let first, let second):
            .split(id: sid, axis: axis, fraction: fraction,
                   first: first.replacing(id, with: node), second: second.replacing(id, with: node))
        }
    }

    /// Without the area `id`: its neighbour takes its room. Nil when this is that area.
    func removing(_ id: UUID) -> AreaNode? {
        switch self {
        case .leaf(let area): return area.id == id ? nil : self
        case .split(let sid, let axis, let fraction, let first, let second):
            guard let a = first.removing(id) else { return second }
            guard let b = second.removing(id) else { return first }
            return .split(id: sid, axis: axis, fraction: fraction, first: a, second: b)
        }
    }

    func settingFraction(_ id: UUID, to value: Double) -> AreaNode {
        switch self {
        case .leaf: self
        case .split(let sid, let axis, let fraction, let first, let second):
            .split(id: sid, axis: axis, fraction: sid == id ? value : fraction,
                   first: first.settingFraction(id, to: value), second: second.settingFraction(id, to: value))
        }
    }

    func updating(_ id: UUID, _ change: (inout Area) -> Void) -> AreaNode {
        switch self {
        case .leaf(var area):
            if area.id == id { change(&area) }
            return .leaf(area)
        case .split(let sid, let axis, let fraction, let first, let second):
            return .split(id: sid, axis: axis, fraction: fraction,
                          first: first.updating(id, change), second: second.updating(id, change))
        }
    }
}

/// The window's layout of areas, kept between launches.
@MainActor @Observable
final class AreaStore {
    static let shared = AreaStore()
    private static let key = "areaLayout"

    var root: AreaNode { didSet { save() } }
    /// The area filling the whole window for now, if any.
    var maximized: UUID?

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode(AreaNode.self, from: data) {
            root = saved
        } else {
            // The layout before areas existed: the board, and the Browse panel if it was open.
            let board = AreaNode.leaf(Area(kind: .board))
            root = defaults.bool(forKey: "showsArena")
                ? .split(id: UUID(), axis: .horizontal, fraction: 0.62, first: board, second: .leaf(Area(kind: .browse)))
                : board
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(root) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    var isSingle: Bool { root.leaves.count == 1 }
    var hasBrowse: Bool { root.leaves.contains { $0.kind == .browse } }

    /// Halves the area: the new half, right or below, shows the same thing.
    func split(_ id: UUID, axis: AreaAxis) {
        guard let area = root.leaves.first(where: { $0.id == id }) else { return }
        var copy = area
        copy.id = UUID()
        maximized = nil
        root = root.replacing(id, with: .split(id: UUID(), axis: axis, fraction: 0.5, first: .leaf(area), second: .leaf(copy)))
    }

    /// Joins the area into its neighbour. The last area stays.
    func close(_ id: UUID) {
        guard let rest = root.removing(id) else { return }
        if maximized == id { maximized = nil }
        root = rest
    }

    func setKind(_ id: UUID, _ kind: AreaKind) {
        root = root.updating(id) { $0.kind = kind; if kind != .board { $0.sectionID = nil } }
    }

    func setSection(_ id: UUID, _ sectionID: UUID?) {
        root = root.updating(id) { $0.sectionID = sectionID }
    }

    func setFraction(_ splitID: UUID, _ fraction: Double) {
        root = root.settingFraction(splitID, to: fraction)
    }

    func toggleMaximized(_ id: UUID) { maximized = maximized == id ? nil : id }

    /// The Browse button and ⇧⌘A: closes every Browse area, or opens one on the right.
    func toggleBrowse() {
        maximized = nil
        if hasBrowse {
            for area in root.leaves where area.kind == .browse {
                if let rest = root.removing(area.id) { root = rest } else { setKind(area.id, .board) }
            }
        } else {
            root = .split(id: UUID(), axis: .horizontal, fraction: 0.62, first: root, second: .leaf(Area(kind: .browse)))
        }
    }
}
