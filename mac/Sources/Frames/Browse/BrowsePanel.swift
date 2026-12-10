import SwiftUI
import FramesCore

/// Chooses the website to show. Favourites carry a star. Accent text on black,
/// like the other selected controls. As a "+", it opens a site in a new tab.
struct SiteMenu: View {
    let siteID: String
    var newTab = false
    let choose: (String) -> Void
    var removed: (String) -> Void = { _ in }
    @Environment(\.accent) private var accent
    @State private var open = false
    /// What is being typed under "Add a website…", or nil while it is a button.
    @State private var typed: String?
    @State private var refused = false
    @FocusState private var typing: Bool
    private let favourites = Favourites.shared

    var body: some View {
        let isWeb = siteID == SiteRef.web.id && !newTab
        Button { open.toggle() } label: {
            if newTab {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 26)
                    .contentShape(Rectangle())
            } else {
            HStack(spacing: 6) {
                Image(systemName: isWeb ? "globe" : "star.fill").font(.system(size: 10))
                Text(isWeb ? String(localized: "Web") : favourites.site(siteID).name)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(accent)
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(accent.opacity(0.35)))
            .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(favourites.all) { site in
                    row(site.name, "star.fill", selected: !newTab && siteID == site.id) { choose(site.id) }
                        .contextMenu {
                            if !site.isBuiltIn {
                                Button("Remove from favourites") {
                                    favourites.toggle(site.home, name: site.name)
                                    removed(site.id)
                                }
                            }
                        }
                }
                Divider().padding(.vertical, 4)
                row("Browse the web", "globe", selected: isWeb) { choose(SiteRef.web.id) }
                if typed == nil {
                    row("Add a website…", "plus", selected: false, closes: false) { typed = ""; typing = true }
                } else {
                    TextField(String("cosmos.so"), text: Binding(get: { typed ?? "" }, set: { typed = $0; refused = false }))
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .focused($typing)
                        .onAppear { typing = true }
                        .onSubmit(addWebsite)
                        .accessibilityLabel("Website address")
                    if refused {
                        Text("Type a website address, such as cosmos.so.").font(.caption).foregroundStyle(.red)
                    }
                }
            }
            .padding(8)
            .frame(width: 190)
        }
        .help(LocalizedStringKey(newTab ? "New tab" : "Choose a website. Starred sites are favourites; star any page you visit to keep it."))
        .onChange(of: open) { _, shown in if !shown { typed = nil; refused = false } }
    }

    @MainActor private func addWebsite() {
        guard let found = website(from: typed ?? "") else { refused = true; return }
        if !favourites.all.contains(where: { sameAddress($0.home, found.url) }) { favourites.toggle(found.url, name: found.name) }
        if let site = favourites.all.first(where: { sameAddress($0.home, found.url) }) { choose(site.id) }
        open = false
    }

    private func row(_ title: String, _ symbol: String, selected: Bool, closes: Bool = true, action: @escaping () -> Void) -> some View {
        Button { action(); if closes { open = false } } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 10)).frame(width: 14)
                Text(NSLocalizedString(title, comment: "")) // a favourite's name passes through unchanged
                Spacer()
                if selected { Image(systemName: "checkmark").font(.system(size: 10)) }
            }
            .font(.system(size: 12))
            .padding(.horizontal, 8)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The panel beside the boards: a card like the sidebar, holding websites to
/// drag references from.
struct BrowsePanel: View {
    let project: Project
    @Binding var expanded: Bool
    let close: () -> Void

    @AppStorage("browseSite") private var siteID = "arena"
    /// The sites open as tabs, in order, separated by commas.
    @AppStorage("browseTabs") private var tabList = ""
    private let favourites = Favourites.shared

    /// Every open tab, the current one always among them.
    private var tabs: [String] {
        var list: [String] = []
        for id in tabList.split(separator: ",").map(String.init) where exists(id) && !list.contains(id) { list.append(id) }
        if !list.contains(siteID) { list.insert(siteID, at: 0) }
        return list
    }

    private func exists(_ id: String) -> Bool { id == SiteRef.web.id || favourites.all.contains { $0.id == id } }

    var body: some View {
        let open = tabs
        VStack(spacing: 0) {
            // Spaced like the navigation row below it: the same inset from the card's edges.
            HStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(open, id: \.self) { id in
                            if id == siteID {
                                SiteMenu(siteID: siteID, choose: { replaceCurrent(with: $0) }, removed: closeTab)
                                    .contextMenu { if open.count > 1 { Button("Close Tab") { closeTab(id) } } }
                            } else {
                                SiteTab(name: name(of: id), select: { siteID = id }, close: { closeTab(id) })
                            }
                        }
                        SiteMenu(siteID: siteID, newTab: true, choose: openTab, removed: closeTab)
                    }
                }
                Spacer(minLength: 0)
                BarButton(symbol: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                          help: expanded ? "Restore width" : "Expand") { withAnimation(.snappy) { expanded.toggle() } }
                BarButton(symbol: "sidebar.right", help: "Close panel (⇧⌘A)", action: close)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10)
            .frame(height: 44)
            if siteID == SiteRef.arena.id {
                ArenaPanel(project: project)
            } else {
                SiteView(site: favourites.site(siteID), project: project).id(siteID)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .onChange(of: siteID) { if !exists(siteID) { siteID = SiteRef.arena.id } }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.hairline))
    }
}

extension BrowsePanel {
    private func name(of id: String) -> String {
        id == SiteRef.web.id ? String(localized: "Web") : favourites.site(id).name
    }

    private func save(_ list: [String]) { tabList = list.joined(separator: ",") }

    /// The menu of the current tab shows another site in it, or goes to that site's tab.
    private func replaceCurrent(with id: String) {
        var list = tabs
        if !list.contains(id), let i = list.firstIndex(of: siteID) { list[i] = id }
        save(list)
        siteID = id
    }

    private func openTab(_ id: String) {
        var list = tabs
        if !list.contains(id) { list.insert(id, at: (list.firstIndex(of: siteID) ?? list.count - 1) + 1) }
        save(list)
        siteID = id
    }

    private func closeTab(_ id: String) {
        var list = tabs
        guard let i = list.firstIndex(of: id) else { return }
        list.remove(at: i)
        if list.isEmpty { list = [SiteRef.arena.id] }
        save(list)
        if siteID == id || !exists(siteID) { siteID = list[min(i, list.count - 1)] }
    }
}

/// A tab that isn't showing: its name in the accent colour, with a close button on hover.
private struct SiteTab: View {
    let name: String
    let select: () -> Void
    let close: () -> Void
    @Environment(\.accent) private var accent
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 2) {
            Button(action: select) {
                Text(verbatim: name)
                    .lineLimit(1)
                    .padding(.leading, 10)
                    .frame(height: 26)
                    .contentShape(Rectangle())
            }
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .frame(width: 14, height: 26)
                    .contentShape(Rectangle())
            }
            .opacity(hovering ? 0.8 : 0)
            .help("Close Tab")
            .accessibilityLabel("Close Tab")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(accent.opacity(hovering ? 1 : 0.85))
        .padding(.trailing, 2)
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .contextMenu { Button("Close Tab", action: close) }
    }
}

/// Puts the panel beside the workspace, with a draggable left edge.
struct BrowseSplit<Content: View>: View {
    let project: Project?
    @ViewBuilder var content: Content

    @AppStorage("showsArena") private var shows = false
    @AppStorage("browseWidth") private var width = 440.0
    @AppStorage("browseExpanded") private var expanded = false
    @State private var dragStart: Double?

    static var minimum: Double { 280 }
    /// Room always left for the board, so there is somewhere to drop onto.
    static var boardMinimum: Double { 340 }

    var body: some View {
        GeometryReader { geo in
            let largest = max(Self.minimum, geo.size.width - Self.boardMinimum)
            let shown = expanded ? largest : min(max(width, Self.minimum), largest)
            HStack(spacing: 0) {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
                if shows, let project {
                    handle(shown: shown, largest: largest)
                    BrowsePanel(project: project, expanded: $expanded,
                                close: { withAnimation(.snappy) { shows = false } })
                        .frame(width: shown)
                        .padding(.vertical, 8)
                        .padding(.trailing, 8)
                        // Reaches the top of the window, level with the sidebar.
                        .ignoresSafeArea(.container, edges: .top)
                        .transition(.move(edge: .trailing))
                }
            }
        }
        .toolbar(.hidden, for: .windowToolbar)
    }

    private func handle(shown: Double, largest: Double) -> some View {
        Color.clear
            .frame(width: 10)
            .overlay(Capsule().fill(Color.primary.opacity(dragStart == nil ? 0.12 : 0.35)).frame(width: 4, height: 40))
            .contentShape(Rectangle())
            .onHover { inside in if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() } }
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let start = dragStart ?? shown
                    dragStart = start
                    expanded = false
                    width = min(max(start - value.translation.width, Self.minimum), largest)
                }
                .onEnded { _ in dragStart = nil })
            .help("Drag to resize")
    }
}
