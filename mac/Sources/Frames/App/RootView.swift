import SwiftUI
import FramesCore

struct RootView: View {
    @Environment(LibraryStore.self) private var store
    @State private var visibility = NavigationSplitViewVisibility.all
    @State private var fullScreen = false
    @AppStorage(WindowFloat.floatsKey) private var floats = false
    @AppStorage(WindowFloat.opacityKey) private var opacity = 1.0

    private func toggleSidebar() {
        withAnimation(.snappy) { visibility = visibility == .detailOnly ? .all : .detailOnly }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            SidebarView(toggleSidebar: toggleSidebar)
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            ZStack {
                if let project = store.library.selectedProject {
                    AreasView(project: project, sidebarHidden: visibility == .detailOnly, fullScreen: fullScreen, showSidebar: toggleSidebar)
                        .id(project.id)
                        .transition(.opacity)
                } else {
                    VStack(spacing: 12) {
                        Text("No projects").foregroundStyle(.secondary)
                        Button("New Project") { store.createProject() }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.canvas)
                }
            }
            .animation(.easeInOut(duration: 0.18), value: store.library.selectedProjectID)
            .background { StripBackground().ignoresSafeArea() }
            .navigationTitle(store.library.selectedProject?.name ?? "Frames")
        }
        .background { BackgroundImageView().ignoresSafeArea() }
        // In full screen the toolbar is a solid bar of its own, so the window draws its own row instead.
        // Only there: hiding it in a window would take the close and minimise buttons with it.
        .toolbar(fullScreen ? .hidden : .automatic, for: .windowToolbar)
        .background(WindowChrome(fullScreen: $fullScreen))
        .tourTarget(.window)
        .background(WindowFloatApplier(floats: floats, opacity: opacity))
        .task {
            // AppKit focuses the first text field at launch; start with nothing being edited.
            try? await Task.sleep(for: .milliseconds(150))
            endTextEditing()
            try? await Task.sleep(for: .milliseconds(600))
            Tour.shared.startIfFirstLaunch()
        }
        // The tour points at the sidebar, so it must be showing.
        .onChange(of: Tour.shared.isShowing) { _, showing in
            if showing && visibility == .detailOnly { withAnimation(.snappy) { visibility = .all } }
        }
        .sheet(isPresented: Binding(get: { store.showsSearch }, set: { store.showsSearch = $0 })) {
            SearchView()
        }
        .sheet(isPresented: Binding(get: { store.showsDeckExport }, set: { store.showsDeckExport = $0 })) {
            DeckSheet()
        }
        .sheet(isPresented: Binding(get: { store.showsRecovery }, set: { store.showsRecovery = $0 })) {
            RecoverySheet()
        }
        .sheet(isPresented: Binding(get: { store.showsShortcuts }, set: { store.showsShortcuts = $0 })) {
            ShortcutsSheet()
        }
        .overlay(alignment: .top) {
            if let notice = store.notice {
                Text(notice).font(.system(size: 12))
                    .padding(.horizontal, 14).frame(height: 32)
                    .glassSurface(in: Capsule())
                    .padding(.top, 8)
                    .transition(.opacity)
            } else if let activity = store.activity {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(activity).font(.system(size: 12)) }
                    .padding(.horizontal, 14).frame(height: 32)
                    .glassSurface(in: Capsule())
                    .padding(.top, 8)
            }
        }
        .sheet(isPresented: Binding(get: { store.showsTemplates }, set: { store.showsTemplates = $0 })) {
            TemplatesSheet()
        }
        .sheet(isPresented: Binding(get: { store.templateSource != nil }, set: { if !$0 { store.templateSource = nil } })) {
            if let id = store.templateSource { SaveTemplateSheet(projectID: id) }
        }
        .alert("Frames", isPresented: Binding(
            get: { store.warning != nil }, set: { if !$0 { store.warning = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.warning ?? "")
        }
    }
}

/// What shows around the workspace: the chosen picture, or the plain canvas colour.
private struct StripBackground: View {
    @AppStorage(AppBackground.fileKey) private var file = ""

    var body: some View {
        // The detail column paints its own background, so the picture is drawn inside it.
        if file.isEmpty { Theme.canvas } else { WindowAlignedBackground() }
    }
}

/// Hides the window's title text, and says when the window is in full screen. The title bar otherwise
/// takes the clicks over the top of the browse panel; the project name is in the sidebar.
private struct WindowChrome: NSViewRepresentable {
    @Binding var fullScreen: Bool

    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ view: NSView, context: Context) {
        (view as? Probe)?.report = { fullScreen = $0 }
    }

    private final class Probe: NSView {
        var report: ((Bool) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.titleVisibility = .hidden
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard let window else { return }
            center.addObserver(self, selector: #selector(entering), name: NSWindow.willEnterFullScreenNotification, object: window)
            center.addObserver(self, selector: #selector(leaving), name: NSWindow.willExitFullScreenNotification, object: window)
            // A window can be restored already in full screen.
            DispatchQueue.main.async { [weak self] in self?.report?(window.styleMask.contains(.fullScreen)) }
        }

        @objc private func entering() { report?(true) }
        @objc private func leaving() { report?(false) }
    }
}
