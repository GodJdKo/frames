import AppKit
import FramesCore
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
        case .browse: "Research"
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
    /// Keeps Research where it is: it can't be dragged, and layouts leave it on its side.
    var locked: Bool?

    var isLocked: Bool { locked == true }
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

/// A saved arrangement of areas, listed in the Layout menu.
struct LayoutPreset: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var root: AreaNode
}

/// The layouts every window can use, in the order of their shortcuts.
struct BasicLayout {
    let name: LocalizedStringResource
    let root: AreaNode

    static var all: [BasicLayout] {
        let board = { AreaNode.leaf(Area(kind: .board)) }
        func split(_ axis: AreaAxis, _ fraction: Double, _ first: AreaNode, _ second: AreaNode) -> AreaNode {
            .split(id: UUID(), axis: axis, fraction: fraction, first: first, second: second)
        }
        return [
            BasicLayout(name: "Single", root: board()),
            BasicLayout(name: "Side by Side", root: split(.horizontal, 0.5, board(), board())),
            BasicLayout(name: "Stacked", root: split(.vertical, 0.5, board(), board())),
            BasicLayout(name: "One Large, Two Small", root: split(.horizontal, 0.62, board(), split(.vertical, 0.5, board(), board()))),
            BasicLayout(name: "Grid of Four", root: split(.vertical, 0.5, split(.horizontal, 0.5, board(), board()), split(.horizontal, 0.5, board(), board()))),
        ]
    }
}

/// The window's areas and saved layouts, kept between launches.
@MainActor @Observable
final class AreaStore {
    static let shared = AreaStore()
    private static let rootKey = "areas"
    private static let savedKey = "layoutPresets"
    private static let currentKey = "layoutPreset"
    private static let oldKey = "areaLayout"

    /// The areas on screen.
    var root: AreaNode { didSet { Self.store(root, Self.rootKey) } }
    var saved: [LayoutPreset] { didSet { Self.store(saved, Self.savedKey) } }
    /// The area filling the whole window for now, if any.
    var maximized: UUID?
    /// The board area clicked last, which the browser adds to and which follows the sidebar.
    var lastBoard: UUID?
    /// The board area under the pointer.
    @ObservationIgnored var hoveredBoard: UUID?
    @ObservationIgnored var clicks: Any?

    private init() {
        let defaults = UserDefaults.standard
        let presets = Self.load([LayoutPreset].self, Self.savedKey) ?? []
        if let root = Self.load(AreaNode.self, Self.rootKey) {
            self.root = root
            saved = presets
        } else if let first = presets.first {
            // From the layout tabs of earlier versions: the one showing stays on screen, and each becomes a saved layout.
            let current = defaults.string(forKey: Self.currentKey).flatMap(UUID.init(uuidString:))
            root = (presets.first { $0.id == current } ?? first).root
            saved = presets.filter { preset in
                if case .leaf(let area) = preset.root { return area.kind != .board || area.sectionID != nil }
                return true
            }
        } else {
            // The single layout from before presets.
            root = Self.load(AreaNode.self, Self.oldKey) ?? .leaf(Area(kind: .board))
            saved = []
        }
        Self.store(root, Self.rootKey)
        Self.store(saved, Self.savedKey)
        watchClicks()
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private static func store<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }

    // MARK: Layouts

    /// Arranges the window as one of the basic layouts, filling new places with sections not on screen.
    func apply(_ layout: BasicLayout, in project: Project) {
        let onScreen = Set(root.leaves.filter { $0.kind == .board }.map { Self.section(of: $0, in: project).id })
        var spare = project.sections.filter { !onScreen.contains($0.id) }.map { Area(kind: .board, sectionID: $0.id) }
        if !root.leaves.contains(where: { $0.kind == .notes }) { spare.append(Area(kind: .notes)) }
        maximized = nil
        root = root.arranged(as: layout.root, keeping: true, spare: spare)
    }

    func apply(_ preset: LayoutPreset) {
        maximized = nil
        root = root.arranged(as: preset.root, keeping: false)
    }

    /// Keeps what is on screen under a name, replacing a saved layout of the same name. False when
    /// there is nothing to keep, because all there is is locked.
    @discardableResult func saveLayout(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let tree = root.unlocked, !trimmed.isEmpty else { return false }
        if let index = saved.firstIndex(where: { $0.name == trimmed }) { saved[index].root = tree.renewed() }
        else { saved.append(LayoutPreset(name: trimmed, root: tree.renewed())) }
        return true
    }

    func deleteLayout(_ id: UUID) { saved.removeAll { $0.id == id } }

    var suggestedLayoutName: String {
        let names = Set(saved.map(\.name))
        var number = saved.count + 1
        var name = String(localized: "Layout \(String(number))")
        while names.contains(name) { number += 1; name = String(localized: "Layout \(String(number))") }
        return name
    }

    /// The section a board area shows: its own, or the one picked in the sidebar.
    static func section(of area: Area, in project: Project) -> BoardSection {
        area.sectionID.flatMap { id in project.sections.first { $0.id == id } } ?? project.selectedSection
    }

// MARK: Areas

    var isSingle: Bool { root.leaves.count == 1 }
    var hasBrowse: Bool { root.leaves.contains { $0.kind == .browse } }

    /// Halves the area: the new half, right or below, shows the same thing.
    func split(_ id: UUID, axis: AreaAxis) {
        guard let area = root.leaves.first(where: { $0.id == id }) else { return }
        var copy = area
        copy.id = UUID()
        copy.locked = nil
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
        root = root.updating(id) { $0.kind = kind; if kind != .board { $0.sectionID = nil }; if kind != .browse { $0.locked = nil } }
    }

    func setSection(_ id: UUID, _ sectionID: UUID?) {
        root = root.updating(id) { $0.kind = .board; $0.sectionID = sectionID; $0.locked = nil }
    }

    func setFraction(_ splitID: UUID, _ fraction: Double) {
        root = root.settingFraction(splitID, to: fraction)
    }

    func toggleMaximized(_ id: UUID) { maximized = maximized == id ? nil : id }

    func swapAreas(_ one: UUID, _ two: UUID) { root = root.swapping(one, two) }

    func toggleLock(_ id: UUID) { root = root.updating(id) { $0.locked = $0.isLocked ? nil : true } }

    /// A board that is clicked becomes the one following the sidebar, so its section is the one
    /// marked there and the next pick there lands in it; the other boards keep what they show.
    func follow(_ id: UUID, in project: Project, store: LibraryStore) {
        guard let area = root.leaves.first(where: { $0.id == id }), area.kind == .board else { return }
        let shown = Self.section(of: area, in: project)
        let others = root.leaves.filter { other in
            other.kind == .board && other.id != id && !project.sections.contains { $0.id == other.sectionID }
        }
        if area.sectionID != nil || !others.isEmpty {
            var tree = root
            for other in others { tree = tree.updating(other.id) { $0.sectionID = Self.section(of: other, in: project).id } }
            root = tree.updating(id) { $0.sectionID = nil }
        }
        if project.selectedSectionID != shown.id {
            store.navigate { $0.updateProject(project.id) { $0.selectSection(shown.id) } }
        }
    }

    /// ⇧⌘A: closes every Browse area, or opens one on the right.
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

    /// Makes sure a section picked in the sidebar is on screen: the areas following the sidebar
    /// show it already; with none, the first board area switches to it.
    func reveal(_ sectionID: UUID) {
        // Picked in the sidebar: what the browser adds goes there now.
        let last = lastBoard
        if lastBoard != nil { lastBoard = nil }
        let leaves = root.leaves
        if leaves.contains(where: { $0.kind == .board && ($0.sectionID == nil || $0.sectionID == sectionID) }) {
            if let maximized, let area = leaves.first(where: { $0.id == maximized }),
               !(area.kind == .board && (area.sectionID == nil || area.sectionID == sectionID)) { self.maximized = nil }
            return
        }
        let target = leaves.first { $0.id == last && $0.kind == .board } ?? leaves.first { $0.kind == .board } ?? leaves.first { $0.kind != .browse } ?? leaves[0]
        root = root.updating(target.id) { $0.kind = .board; $0.sectionID = nil }
        maximized = nil
    }
}

// MARK: Where the browser adds

extension AreaStore {
    /// Called as the pointer enters or leaves a board area.
    func pointer(over id: UUID, _ inside: Bool) {
        if inside { hoveredBoard = id } else if hoveredBoard == id { hoveredBoard = nil }
    }

    /// A click in a board area makes it where the browser adds.
    fileprivate func watchClicks() {
        clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                if let self, let id = self.hoveredBoard, self.lastBoard != id { self.lastBoard = id }
            }
            return event
        }
    }

    /// Where the browser adds a pin, block or video: the board area clicked last, else the
    /// section open in the sidebar.
    func addTarget(in project: Project) -> BoardSection {
        let area = root.leaves.first { $0.id == lastBoard && $0.kind == .board }
        return area?.sectionID.flatMap { id in project.sections.first { $0.id == id } } ?? project.selectedSection
    }
}

extension AreaNode {
    /// The layout without its locked areas, which stay put whatever layout is picked.
    var unlocked: AreaNode? {
        leaves.filter(\.isLocked).reduce(Optional(self)) { node, area in node?.removing(area.id) }
    }

    /// Two areas in each other's place. A locked one stays where it is.
    func swapping(_ one: UUID, _ two: UUID) -> AreaNode {
        guard let a = leaves.first(where: { $0.id == one }), let b = leaves.first(where: { $0.id == two }),
              !a.isLocked, !b.isLocked else { return self }
        func walk(_ node: AreaNode) -> AreaNode {
            switch node {
            case .leaf(let area): .leaf(area.id == one ? b : area.id == two ? a : area)
            case .split(let id, let axis, let fraction, let first, let second):
                .split(id: id, axis: axis, fraction: fraction, first: walk(first), second: walk(second))
            }
        }
        return walk(self)
    }

    /// Where the area is in a window of size one by one.
    func rect(of id: UUID, in frame: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> CGRect? {
        switch self {
        case .leaf(let area):
            return area.id == id ? frame : nil
        case .split(_, let axis, let fraction, let first, let second):
            let (a, b) = frame.divided(atDistance: (axis == .horizontal ? frame.width : frame.height) * fraction,
                                       from: axis == .horizontal ? .minXEdge : .minYEdge)
            return first.rect(of: id, in: a) ?? second.rect(of: id, in: b)
        }
    }

    /// The window rearranged as `layout`. With `keeping`, the layout shows what is on screen now
    /// (Research last, so it lands on the right); without, what was saved in it. An area showing
    /// the same thing keeps its id, and a locked one keeps its side.
    func arranged(as layout: AreaNode, keeping: Bool, spare: [Area] = []) -> AreaNode {
        let locked = leaves.first(where: \.isLocked)
        var unused = leaves.filter { !$0.isLocked }
        let contents = keeping ? unused.filter { $0.kind != .browse } + unused.filter { $0.kind == .browse } : layout.leaves
        var next = 0, extra = 0
        func fill(_ node: AreaNode) -> AreaNode {
            switch node {
            case .split(_, let axis, let fraction, let first, let second):
                let a = fill(first)
                return .split(id: UUID(), axis: axis, fraction: fraction, first: a, second: fill(second))
            case .leaf:
                var want: Area
                if next < contents.count { want = contents[next]; next += 1 }
                else if extra < spare.count { want = spare[extra]; extra += 1 }
                else { want = Area(kind: .board) }
                if let i = unused.firstIndex(where: { $0.kind == want.kind && $0.sectionID == want.sectionID }) {
                    return .leaf(unused.remove(at: i))
                }
                want.id = UUID()
                return .leaf(want)
            }
        }
        let tree = fill(layout)
        guard let locked else { return tree }
        // A locked Research replaces whatever Research the layout has.
        let rest = tree.leaves.filter { $0.kind == .browse }.reduce(Optional(tree)) { node, area in node?.removing(area.id) }
        guard let rest else { return .leaf(locked) }
        let place = rect(of: locked.id) ?? CGRect(x: 0.62, y: 0, width: 0.38, height: 1)
        let axis: AreaAxis = place.width > 0.99 && place.height <= 0.99 ? .vertical : .horizontal
        let before = axis == .vertical ? place.midY < 0.5 : place.midX < 0.5
        let size = Double(axis == .vertical ? place.height : place.width)
        let share = size > 0.99 ? 0.38 : min(max(size, 0.2), 0.6)
        return before ? .split(id: UUID(), axis: axis, fraction: share, first: .leaf(locked), second: rest)
                      : .split(id: UUID(), axis: axis, fraction: 1 - share, first: rest, second: .leaf(locked))
    }

    /// The same layout with new ids, for a copy that changes on its own.
    func renewed() -> AreaNode {
        switch self {
        case .leaf(var area): area.id = UUID(); return .leaf(area)
        case .split(_, let axis, let fraction, let first, let second):
            return .split(id: UUID(), axis: axis, fraction: fraction, first: first.renewed(), second: second.renewed())
        }
    }
}
