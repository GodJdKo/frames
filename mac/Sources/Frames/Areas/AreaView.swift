import SwiftUI
import FramesCore

/// Where an area sits in the window, for the parts that touch its edges.
struct AreaPlacement {
    /// Touches the top of the window: its bar moves the window and clears the title bar.
    var atTop = true
    /// Touches the left of the window: the window buttons sit over it when the sidebar is hidden.
    var atLeading = true
}

/// The project's window content, cut into areas that can be split, resized and changed.
struct AreasView: View {
    let project: Project
    var sidebarHidden = false
    var showSidebar: () -> Void = {}
    private let areas = AreaStore.shared

    var body: some View {
        Group {
            if let id = areas.maximized, let area = areas.root.leaves.first(where: { $0.id == id }) {
                AreaLeafView(area: area, project: project, placement: AreaPlacement(),
                             sidebarHidden: sidebarHidden, showSidebar: showSidebar)
            } else {
                AreaNodeView(node: areas.root, project: project, placement: AreaPlacement(),
                             sidebarHidden: sidebarHidden, showSidebar: showSidebar)
            }
        }
        .animation(.snappy(duration: 0.22), value: areas.root)
        .animation(.snappy(duration: 0.22), value: areas.maximized)
        .toolbar(.hidden, for: .windowToolbar)
    }
}

private struct AreaNodeView: View {
    let node: AreaNode
    let project: Project
    let placement: AreaPlacement
    let sidebarHidden: Bool
    let showSidebar: () -> Void

    var body: some View {
        switch node {
        case .leaf(let area):
            AreaLeafView(area: area, project: project, placement: placement,
                         sidebarHidden: sidebarHidden, showSidebar: showSidebar)
        case .split(let id, let axis, let fraction, let first, let second):
            AreaSplitView(id: id, axis: axis, fraction: fraction, first: first, second: second,
                          project: project, placement: placement, sidebarHidden: sidebarHidden, showSidebar: showSidebar)
        }
    }
}

/// Two layouts with a draggable seam between them.
private struct AreaSplitView: View {
    let id: UUID
    let axis: AreaAxis
    let fraction: Double
    let first: AreaNode
    let second: AreaNode
    let project: Project
    let placement: AreaPlacement
    let sidebarHidden: Bool
    let showSidebar: () -> Void
    @State private var dragStart: Double?

    private static let seam: CGFloat = 8
    /// The smallest an area gets, so its controls stay usable.
    private var minimum: Double { axis == .horizontal ? 240 : 160 }

    var body: some View {
        GeometryReader { geo in
            let total = Double(axis == .horizontal ? geo.size.width : geo.size.height) - Self.seam
            let low = min(minimum, total / 2), high = max(total - minimum, total / 2)
            let size = min(max(fraction * total, low), high)
            let firstPlacement = AreaPlacement(atTop: placement.atTop, atLeading: placement.atLeading)
            let secondPlacement = axis == .horizontal
                ? AreaPlacement(atTop: placement.atTop, atLeading: false)
                : AreaPlacement(atTop: false, atLeading: placement.atLeading)
            let layout = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                AreaNodeView(node: first, project: project, placement: firstPlacement,
                             sidebarHidden: sidebarHidden, showSidebar: showSidebar)
                    .frame(width: axis == .horizontal ? size : nil, height: axis == .vertical ? size : nil)
                seamHandle(size: size, total: total, low: low, high: high)
                AreaNodeView(node: second, project: project, placement: secondPlacement,
                             sidebarHidden: sidebarHidden, showSidebar: showSidebar)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func seamHandle(size: Double, total: Double, low: Double, high: Double) -> some View {
        let horizontal = axis == .horizontal
        return Color.clear
            .frame(width: horizontal ? Self.seam : nil, height: horizontal ? nil : Self.seam)
            .overlay {
                Capsule().fill(Color.primary.opacity(dragStart == nil ? 0.12 : 0.35))
                    .frame(width: horizontal ? 4 : 40, height: horizontal ? 40 : 4)
            }
            .contentShape(Rectangle())
            .background(WindowDragBlocker())
            .onHover { inside in
                if inside { (horizontal ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).push() } else { NSCursor.pop() }
            }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let start = dragStart ?? size
                    dragStart = start
                    let moved = start + Double(horizontal ? value.translation.width : value.translation.height)
                    AreaStore.shared.setFraction(id, min(max(moved, low), high) / max(total, 1))
                }
                .onEnded { _ in dragStart = nil })
            .help("Drag to resize")
    }
}

/// One area, drawn as its kind.
private struct AreaLeafView: View {
    let area: Area
    let project: Project
    let placement: AreaPlacement
    let sidebarHidden: Bool
    let showSidebar: () -> Void
    private let areas = AreaStore.shared

    private var underWindowButtons: Bool { sidebarHidden && placement.atTop && placement.atLeading }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
    }

    @ViewBuilder private var content: some View {
        switch area.kind {
        case .board:
            if let id = area.sectionID, let section = project.sections.first(where: { $0.id == id }) {
                VStack(spacing: 0) {
                    header { Text(section.name).font(.system(size: 12, weight: .semibold)) }
                    SectionBoardView(project: project, section: section)
                }
                .ignoresSafeArea(.container, edges: placement.atTop ? .top : [])
            } else {
                WorkspaceView(project: project, sidebarHidden: underWindowButtons, showSidebar: showSidebar,
                              areaMenu: AnyView(AreaMenu(area: area, project: project)))
            }
        case .browse:
            BrowsePanel(project: project,
                        expanded: Binding(get: { areas.maximized == area.id }, set: { _ in areas.toggleMaximized(area.id) }),
                        close: { if areas.isSingle { areas.setKind(area.id, .board) } else { areas.close(area.id) } },
                        areaMenu: AnyView(AreaMenu(area: area, project: project)))
                .padding(.vertical, 8)
                .padding(.horizontal, 8)
                .padding(.leading, underWindowButtons ? 76 : 0)
                .ignoresSafeArea(.container, edges: placement.atTop ? .top : [])
        case .notes:
            VStack(spacing: 0) {
                header { Text("Notes").font(.system(size: 12, weight: .semibold)) }
                NotesArea(project: project)
            }
            .ignoresSafeArea(.container, edges: placement.atTop ? .top : [])
        }
    }

    /// The bar of an area that has none of its own: its menu, then a title.
    private func header<Title: View>(@ViewBuilder title: () -> Title) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if underWindowButtons {
                    Button(action: showSidebar) { Image(systemName: "sidebar.left").frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 72)
                        .help("Show the sidebar (⌃⌘S)")
                }
                title()
                Spacer(minLength: 0)
                AreaMenu(area: area, project: project)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .padding(.top, placement.atTop ? 8 : 0)
            .background { if placement.atTop { WindowDragHandle() } }
            Divider().opacity(0.6)
        }
    }
}

/// An area's menu: what it shows, and splitting, enlarging or closing it.
struct AreaMenu: View {
    let area: Area
    let project: Project
    private let areas = AreaStore.shared

    var body: some View {
        Menu {
            Picker("Area Type", selection: Binding(get: { area.kind }, set: { areas.setKind(area.id, $0) })) {
                ForEach(AreaKind.allCases, id: \.self) { kind in
                    Label(kind.title, systemImage: kind.symbol).tag(kind)
                }
            }
            .pickerStyle(.inline)
            if area.kind == .board {
                Picker("Section", selection: Binding(get: { area.sectionID }, set: { areas.setSection(area.id, $0) })) {
                    Text("Selected Tab").tag(UUID?.none)
                    ForEach(project.sections) { section in Text(section.name).tag(Optional(section.id)) }
                }
            }
            Divider()
            Button { areas.split(area.id, axis: .horizontal) } label: { Label("Split Right", systemImage: "rectangle.split.2x1") }
            Button { areas.split(area.id, axis: .vertical) } label: { Label("Split Down", systemImage: "rectangle.split.1x2") }
            if !areas.isSingle {
                Button { areas.toggleMaximized(area.id) } label: {
                    areas.maximized == area.id
                        ? Label("Restore Area", systemImage: "arrow.down.right.and.arrow.up.left")
                        : Label("Maximize Area", systemImage: "arrow.up.left.and.arrow.down.right")
                }
                Divider()
                Button(role: .destructive) { areas.close(area.id) } label: { Label("Close Area", systemImage: "xmark") }
            }
        } label: {
            Image(systemName: area.kind.symbol)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(.secondary)
        .help("Area: change what it shows, split or close it")
    }
}

/// A section's board. The only place that maps a section type to its view.
struct SectionBoardView: View {
    let project: Project
    let section: BoardSection

    var body: some View {
        Group {
            switch section.content {
            case .storyboard(let board):
                StoryboardView(projectID: project.id, sectionID: section.id, board: board)
            case .moodboard(let board):
                MoodboardView(projectID: project.id, sectionID: section.id, board: board)
            case .palette(let palette):
                PaletteView(projectID: project.id, sectionID: section.id, palette: palette)
            }
        }
        .id(section.id)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas)
    }
}
