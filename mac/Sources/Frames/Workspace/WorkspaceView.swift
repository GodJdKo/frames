import SwiftUI
import FramesCore

struct WorkspaceView: View {
    let project: Project
    var sidebarHidden = false
    var showSidebar: () -> Void = {}
    /// The menu of the area this board fills.
    var areaMenu: AnyView?
    private let areas = AreaStore.shared
    @AppStorage("showsTabs") private var showsTabs = true

    /// Stands in for the tab bar when it is switched off in Settings.
    private var sectionTitle: some View {
        Text(project.selectedSection.name)
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 16)
            .frame(height: 44)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if sidebarHidden {
                    // The window buttons sit over the left edge when the sidebar is away.
                    Button(action: showSidebar) { Image(systemName: "sidebar.left").frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 84)
                        .help("Show the sidebar (⌃⌘S)")
                    // With the sidebar away, its pin and opacity slider come here.
                    WindowFloatControl().padding(.leading, 4)
                }
                if showsTabs { SectionBar(project: project) } else { sectionTitle }
                if showsTabs {} else { Spacer() }
                if let areaMenu { areaMenu.padding(.trailing, 4) }
                let showsBrowser = areas.hasBrowse
                Button { withAnimation(.snappy) { areas.toggleBrowse() } } label: {
                    Text("Browse")
                        .font(.system(size: 12, weight: showsBrowser ? .medium : .regular))
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .accentSelection(showsBrowser)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 12)
                .help("Browse websites for references (⇧⌘A)")
            }
            .padding(.top, 8)
            .background(WindowDragHandle())
            Divider().opacity(0.6)
            ZStack {
                SectionBoardView(project: project, section: project.selectedSection)
                    .transition(.opacity)
            }
            .animation(.easeInOut(duration: 0.15), value: project.selectedSectionID)
            // Only the board itself is solid: the bar above it lets the background picture through.
            .background(Theme.canvas)
        }
        // Starts at the top of the window, level with the sidebar's logo and the panel.
        .ignoresSafeArea(.container, edges: .top)
    }
}
