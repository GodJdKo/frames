import SwiftUI
import UniformTypeIdentifiers
import FramesCore

/// The freeform workspace: an unbounded canvas where everything is placed by hand.
struct MoodboardView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.accent) private var accent
    let projectID: UUID
    let sectionID: UUID
    let board: Moodboard

    @State private var camera: Viewport
    @State private var size: CGSize = .zero
    @State private var selection: Set<UUID> = []
    @State private var editing: Editing?
    @State private var interaction: Interaction?
    @State private var marquee: CGRect?
    @State private var marqueeBase: Set<UUID> = []
    @State private var panStart: CGPoint?
    @State private var isDropTarget = false
    @State private var sheet: BoardSheet?
    @State private var sketching = false
    @State private var showsInstalledFonts = false
    @State private var sampleText = ""
    /// The points of the stroke in progress.
    @State private var points: [CGPoint] = []
    @State private var guides = CanvasGeometry.Snap()

    private static let space = "moodboard"

    enum Editing: Equatable { case text(UUID), note(UUID) }

    /// A move or resize in progress. Committed to the model on release.
    enum Interaction: Equatable {
        case move(CGSize)
        case resize(UUID, Corner, CGSize)
        case rotate(UUID, Double)
    }

    init(projectID: UUID, sectionID: UUID, board: Moodboard) {
        self.projectID = projectID
        self.sectionID = sectionID
        self.board = board
        _camera = State(initialValue: board.viewport)
    }

    /// The stored offset is relative to the middle of the window, so resizing
    /// keeps the same part of the board centred.
    private var viewport: Viewport {
        Viewport(offset: CGPoint(x: camera.offset.x + size.width / 2, y: camera.offset.y + size.height / 2),
                 scale: camera.scale)
    }

    private var center: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }

    private func show(_ v: Viewport) {
        camera = Viewport(offset: CGPoint(x: v.offset.x - size.width / 2, y: v.offset.y - size.height / 2),
                          scale: v.scale)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Theme.canvas
                    .contentShape(Rectangle())
                    .gesture(backgroundGesture)
                DotGrid(viewport: viewport)
                if size != .zero {
                    ForEach(board.items) { item in itemView(item) }
                }
                if let x = guides.vertical {
                    Rectangle().fill(accent).frame(width: 1, height: geo.size.height)
                        .offset(x: x * viewport.scale + viewport.offset.x).allowsHitTesting(false)
                }
                if let y = guides.horizontal {
                    Rectangle().fill(accent).frame(width: geo.size.width, height: 1)
                        .offset(y: y * viewport.scale + viewport.offset.y).allowsHitTesting(false)
                }
                if sketching { sketchSurface }
                if let marquee {
                    Rectangle()
                        .fill(accent.opacity(0.1))
                        .overlay(Rectangle().strokeBorder(accent, lineWidth: 1))
                        .frame(width: marquee.width, height: marquee.height)
                        .offset(x: marquee.minX, y: marquee.minY)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .coordinateSpace(name: Self.space)
            .clipped()
            .contentShape(Rectangle())
            .onDrop(of: MediaImport.dropTypes, isTargeted: $isDropTarget) { providers, location in
                let point = viewport.toCanvas(location)
                MediaImport.receive(providers, store: store) { place($0, around: point) }
                return true
            }
            .background(WorkspaceEvents(onKey: handle, onScroll: scroll, onMagnify: magnify))
            .onAppear { size = geo.size }
            .onChange(of: geo.size) { _, new in size = new }
        }
        .overlay { if board.items.isEmpty { emptyHint } }
        .overlay { if isDropTarget { Rectangle().strokeBorder(accent, lineWidth: 2).allowsHitTesting(false) } }
        .overlay(alignment: .bottomTrailing) { if !sketching { controls } }
        .overlay(alignment: .bottom) { if sketching { DrawBar { stopSketching() } } }
        .overlay(alignment: .top) {
            if !sketching {
                VStack(spacing: 0) {
                    if board.purpose == .typography { typographyBar }
                    colourBar
                }
            }
        }
        .sheet(isPresented: $showsInstalledFonts) {
            InstalledFontsSheet { addSpecimens($0) }
        }
        .sheet(item: $sheet) { sheetView($0) }
        .task(id: "\(store.reveal?.uuidString ?? "")-\(size.width > 0)") {
            guard size.width > 0, let target = board.items.first(where: { $0.id == store.reveal }) else { return }
            selection = [target.id]
            withAnimation(.snappy) {
                camera.offset = CGPoint(x: -target.frame.midX * camera.scale, y: -target.frame.midY * camera.scale)
            }
            store.reveal = nil
        }
        .task(id: camera) {
            try? await Task.sleep(for: .milliseconds(250))
            if !Task.isCancelled { saveCamera() }
        }
        .onDisappear {
            finishEditing()
            saveCamera()
        }
    }

    // MARK: Items

    private func displayedFrame(_ item: CanvasItem) -> CGRect {
        switch interaction {
        case .move(let d) where selection.contains(item.id):
            return item.frame.offsetBy(dx: d.width, dy: d.height)
        case .resize(let id, let corner, let delta) where id == item.id:
            return resized(item, corner: corner, delta: delta).frame
        default:
            return item.frame
        }
    }

    /// The item with the text size it has while a corner is being dragged.
    private func displayed(_ item: CanvasItem) -> CanvasItem {
        guard case .resize(let id, let corner, let delta) = interaction, id == item.id,
              let scale = resized(item, corner: corner, delta: delta).fontScale else { return item }
        var copy = item
        copy.fontScale = scale
        return copy
    }

    /// The frame an item gets from dragging a corner. Dragging a corner of text makes the
    /// writing bigger or smaller, the way it does a picture, and gives its new `fontScale`.
    private func resized(_ item: CanvasItem, corner: Corner, delta: CGSize) -> (frame: CGRect, fontScale: Double?) {
        guard case .text(let string, let textSize) = item.content else {
            return (CanvasGeometry.resize(item.frame, corner: corner, by: delta, rotation: item.rotation ?? 0), nil)
        }
        let delta = CanvasGeometry.rotate(delta, degrees: -(item.rotation ?? 0))
        let before = item.fontScale ?? 1
        let dragged = max(item.frame.width + (corner.isLeft ? -delta.width : delta.width), 40)
        let next = min(max(before * Double(dragged / max(item.frame.width, 1)), Moodboard.fontScaleRange.lowerBound),
                       Moodboard.fontScaleRange.upperBound)
        let width = item.frame.width * CGFloat(next / before)
        let frame = CGRect(x: corner.isLeft ? item.frame.maxX - width : item.frame.minX, y: item.frame.minY, width: width,
                           height: TextMetrics.height(string, points: textSize.points * CGFloat(next), width: width))
        return (frame, next)
    }

    private func displayedRotation(_ item: CanvasItem) -> Double {
        if case .rotate(let id, let angle) = interaction, id == item.id { return angle }
        return item.rotation ?? 0
    }

    private func itemView(_ item: CanvasItem) -> some View {
        let rect = viewport.toScreen(displayedFrame(item))
        let isEditing = editing == .text(item.id) || editing == .note(item.id)
        return CanvasItemView(
            item: displayed(item), screenSize: rect.size, scale: viewport.scale,
            isSelected: selection.contains(item.id),
            showsHandles: selection == [item.id] && editing == nil,
            editing: editing,
            text: textBinding(item),
            note: noteBinding(item),
            onResize: { corner, translation, ended in
                let delta = CGSize(width: translation.width / viewport.scale, height: translation.height / viewport.scale)
                if ended {
                    let result = resized(item, corner: corner, delta: delta)
                    edit { $0.update(item.id) {
                        $0.frame = result.frame
                        if let scale = result.fontScale { $0.fontScale = abs(scale - 1) < 0.005 ? nil : (scale * 1000).rounded() / 1000 }
                    } }
                    interaction = nil
                } else {
                    interaction = .resize(item.id, corner, delta)
                }
            },
            onRotate: { location, ended in
                let middle = viewport.toScreen(item.frame)
                var angle = atan2(location.y - middle.midY, location.x - middle.midX) * 180 / .pi + 90
                // Settle onto multiples of 45 degrees when close.
                let nearest = (angle / 45).rounded() * 45
                if abs(angle - nearest) < 4 { angle = nearest }
                angle = (angle + 360).truncatingRemainder(dividingBy: 360)
                if ended {
                    edit { $0.update(item.id) { $0.rotation = angle == 0 ? nil : angle } }
                    interaction = nil
                } else {
                    interaction = .rotate(item.id, angle)
                }
            },
            onFinishEditing: finishEditing,
            space: Self.space)
        .frame(width: rect.width, height: rect.height, alignment: .topLeading)
        // Extends past the edges so the corner and rotate handles can be grabbed.
        .contentShape(HandleArea(active: selection == [item.id]))
        .gesture(moveGesture(item), including: isEditing ? .subviews : .all)
        .contextMenu { menu(for: item) }
        .rotationEffect(.degrees(displayedRotation(item)))
        .offset(x: rect.minX, y: rect.minY)
    }

    private func moveGesture(_ item: CanvasItem) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let extending = !NSEvent.modifierFlags.isDisjoint(with: [.shift, .command])
                if interaction == nil {
                    finishEditing()
                    let group = board.expandingGroups([item.id])
                    if extending { selection.formSymmetricDifference(group) }
                    else if !selection.contains(item.id) { selection = group }
                }
                let t = value.translation
                if case .move(let d) = interaction, d == .zero, abs(t.width) <= 2, abs(t.height) <= 2 { return }
                if interaction == nil && abs(t.width) <= 2 && abs(t.height) <= 2 {
                    interaction = .move(.zero)
                    return
                }
                var delta = CGSize(width: t.width / viewport.scale, height: t.height / viewport.scale)
                guides = CanvasGeometry.Snap()
                // Hold Control to move without snapping.
                if !NSEvent.modifierFlags.contains(.control) {
                    let moving = CanvasGeometry.union(board.items.filter { selection.contains($0.id) }.map(\.visibleBounds))
                    let snap = CanvasGeometry.snap(moving.offsetBy(dx: delta.width, dy: delta.height),
                                                   to: board.items.filter { !selection.contains($0.id) }.map(\.visibleBounds),
                                                   threshold: 6 / viewport.scale)
                    delta.width += snap.offset.width
                    delta.height += snap.offset.height
                    guides = snap
                }
                interaction = .move(delta)
            }
            .onEnded { _ in
                if case .move(let d) = interaction, d != .zero {
                    let ids = selection
                    edit { b in
                        for id in ids { b.update(id) { $0.frame = $0.frame.offsetBy(dx: d.width, dy: d.height) } }
                    }
                } else if NSApp.currentEvent?.clickCount == 2 {
                    selection = [item.id]
                    switch item.content {
                    case .text: editing = .text(item.id)
                    case .image: editing = .note(item.id)
                    case .swatch(let hex): copyText(hex)
                    case .drawing, .font: break
                    }
                }
                interaction = nil
                guides = CanvasGeometry.Snap()
            }
    }

    @ViewBuilder private func menu(for item: CanvasItem) -> some View {
        let targets: Set<UUID> = selection.contains(item.id) ? selection : board.expandingGroups([item.id])
        if case .text(let string, let current) = item.content {
            Button("Edit Text") { selection = [item.id]; editing = .text(item.id) }
            Menu("Text Size") {
                ForEach(TextSize.allCases, id: \.self) { value in
                    Toggle(LocalizedStringKey(value.rawValue.capitalized), isOn: Binding(get: { value == current && item.fontScale == nil }, set: { _ in
                        edit { $0.update(item.id) {
                            $0.content = .text(string, value)
                            $0.fontScale = nil
                            $0.frame.size.height = TextMetrics.height(string, points: value.points, width: $0.frame.width)
                        } }
                    }))
                }
            }
        } else {
            Button(item.note.isEmpty ? "Add Note" : "Edit Note") { selection = [item.id]; editing = .note(item.id) }
        }
        if case .swatch(let hex) = item.content { Button("Copy \(hex)") { copyText(hex) } }
        if colourableContent(item) {
            Menu("Colour") {
                ForEach(Array(zip(ColorRow.swatches, ["Black", "White", "Grey", "Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink"])), id: \.0) { hex, name in
                    Button(name) { recolour(targets, hex) }
                }
            }
        }
        if let asset = item.asset {
            Button("Replace…") { replace(item.id) }
            Button("Crop…") { sheet = .crop(item: item.id) }
            if OfflineCopies.canKeep(asset, store: store) {
                Button("Keep a Copy on This Mac") { OfflineCopies.keep(asset, store: store) }
            }
            Button("Colour Palette…") { sheet = .palette(asset, item: item.id) }
            Button("Details & Tags…") { sheet = .info(asset) }
        }
        Divider()
        arrangeMenu(targets)
        Menu("Rotate") {
            Button("15° Left") { rotate(targets, by: -15) }
            Button("15° Right") { rotate(targets, by: 15) }
            Button("90° Right") { rotate(targets, by: 90) }
            Button("Straighten") { edit { b in for id in targets { b.update(id) { $0.rotation = nil } } } }
        }
        SendMenu(store: store, from: SectionAddress(project: projectID, section: sectionID), ids: targets)
        Divider()
        Button("Bring to Front") { edit { $0.bringToFront(targets) } }
        Button("Send to Back") { edit { $0.sendToBack(targets) } }
        Button("Duplicate") { duplicate(targets) }
        Divider()
        Button("Delete", role: .destructive) { delete(targets) }
    }

    private func colourableContent(_ item: CanvasItem) -> Bool {
        switch item.content {
        case .text, .drawing: true
        case .image, .swatch, .font: false
        }
    }

    // MARK: Canvas

    private var backgroundGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if marquee == nil && panStart == nil {
                    finishEditing()
                    if NSEvent.modifierFlags.contains(.option) {
                        panStart = camera.offset
                    } else {
                        marqueeBase = NSEvent.modifierFlags.contains(.shift) ? selection : []
                        selection = marqueeBase
                    }
                }
                if let panStart {
                    camera.offset = CGPoint(x: panStart.x + value.translation.width, y: panStart.y + value.translation.height)
                } else {
                    let r = CGRect(x: min(value.startLocation.x, value.location.x),
                                   y: min(value.startLocation.y, value.location.y),
                                   width: abs(value.translation.width), height: abs(value.translation.height))
                    marquee = r
                    if r.width > 2 || r.height > 2 {
                        selection = board.expandingGroups(marqueeBase.union(
                            board.items.filter { viewport.toScreen($0.visibleBounds).intersects(r) }.map(\.id)))
                    }
                }
            }
            .onEnded { value in
                let isClick = abs(value.translation.width) < 3 && abs(value.translation.height) < 3
                if isClick && panStart == nil && NSApp.currentEvent?.clickCount == 2 {
                    addText(at: viewport.toCanvas(value.location))
                }
                marquee = nil
                panStart = nil
            }
    }

    private func scroll(_ delta: CGSize, at point: CGPoint, zooming: Bool) {
        if zooming {
            show(viewport.zoomed(to: viewport.scale * exp(delta.height * 0.006), anchor: point))
        } else {
            camera.offset.x += delta.width
            camera.offset.y += delta.height
        }
    }

    private func magnify(_ amount: CGFloat, at point: CGPoint) {
        show(viewport.zoomed(to: viewport.scale * (1 + amount), anchor: point))
    }

    private func zoom(to scale: CGFloat) {
        withAnimation(.snappy(duration: 0.2)) { show(viewport.zoomed(to: scale, anchor: center)) }
    }

    private func fit() {
        guard !board.items.isEmpty else { return withAnimation(.snappy) { camera = Viewport() } }
        withAnimation(.snappy) { show(.fitting(CanvasGeometry.union(board.items.map(\.visibleBounds)), in: size)) }
    }

    private func saveCamera() { store.setViewport(camera, section: sectionID, in: projectID) }

    private var emptyHint: some View {
        VStack(spacing: 6) {
            Text("Drop images or videos anywhere").font(.system(size: 14))
            Text("Double-click to write. Scroll to pan, pinch to zoom.").font(.system(size: 12)).foregroundStyle(.tertiary)
        }
        .foregroundStyle(.secondary)
        .allowsHitTesting(false)
    }

    private var controls: some View {
        FloatingBar {
            BarButton(symbol: "photo.badge.plus", help: "Add images or videos") {
                let point = viewport.toCanvas(center)
                let chosen = MediaImport.chooseFiles()
                if !chosen.isEmpty { MediaImport.add(chosen, store: store) { place($0, around: point) } }
            }
            BarButton(symbol: "textformat", help: "Add text") { addText(at: viewport.toCanvas(center)) }
            BarButton(symbol: "scribble.variable", help: "Sketch on the board") {
                finishEditing()
                selection = []
                sketching = true
            }
            BarButton(symbol: "eyedropper", help: "Pick a colour from anywhere on screen", action: pickColour)
            BarButton(symbol: "rectangle.3.group", help: "Tidy up (selection, or everything)") {
                let ids = selection.count > 1 ? selection : Set(board.items.map(\.id))
                withAnimation(.snappy) { edit { $0.autoArrange(ids) } }
            }
            if selection.count > 1 {
                Menu { arrangeMenu(selection) } label: { Image(systemName: "align.horizontal.left") }
                    .help("Align, distribute and group")
            }
            Menu {
                Button("Moodboard Image (PNG)…") { FileActions.exportSection(store: store) }
                Button("Pitch Deck…") { store.showsDeckExport = true }
            } label: {
                Image(systemName: "square.and.arrow.up")
            }
            .help("Export")
            Divider().frame(height: 14)
            BarButton(symbol: "minus", help: "Zoom out") { zoom(to: camera.scale / 1.25) }
            Button("\(Int((camera.scale * 100).rounded()))%") { zoom(to: 1) }
                .monospacedDigit()
                .help("Actual size")
            BarButton(symbol: "plus", help: "Zoom in") { zoom(to: camera.scale * 1.25) }
            BarButton(symbol: "arrow.up.left.and.down.right.magnifyingglass", help: "Fit everything", action: fit)
        }
    }

    // MARK: Editing

    private func edit(coalescing key: String? = nil, _ change: (inout Moodboard) -> Void) {
        store.editMoodboard(sectionID, in: projectID, coalescing: key, change)
    }

    private func textBinding(_ item: CanvasItem) -> Binding<String> {
        Binding(get: {
            if case .text(let s, _) = item.content { return s }
            return ""
        }, set: { string in
            guard case .text(_, let textSize) = item.content else { return }
            edit(coalescing: "text-\(item.id)") { $0.update(item.id) {
                $0.content = .text(string, textSize)
                $0.frame.size.height = TextMetrics.height(string, points: $0.textPoints ?? textSize.points, width: $0.frame.width)
            } }
        })
    }

    private func noteBinding(_ item: CanvasItem) -> Binding<String> {
        Binding(get: { item.note }, set: { text in
            edit(coalescing: "note-\(item.id)") { $0.update(item.id) { $0.note = text } }
        })
    }

    // MARK: Sketching and colour

    private var sketchSurface: some View {
        let live: [Stroke] = {
            guard case .tool(let tool) = DrawTools.shared.mode, !points.isEmpty else { return [] }
            return [Stroke(tool: tool, color: DrawTools.shared.color, width: DrawTools.shared.width, points: points)]
        }()
        let view = viewport
        return Canvas { context, _ in
            context.withCGContext { cg in
                cg.translateBy(x: view.offset.x, y: view.offset.y)
                cg.scaleBy(x: view.scale, y: view.scale)
                StrokePainter.draw(live, in: cg, scale: CGSize(width: 1, height: 1))
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let p = viewport.toCanvas(value.location)
                if DrawTools.shared.mode == .eraser {
                    edit(coalescing: "erase") { $0.erase(at: p, radius: DrawTools.eraserRadius / viewport.scale) }
                } else {
                    points.append(p)
                }
            }
            .onEnded { _ in
                if case .tool(let tool) = DrawTools.shared.mode, !points.isEmpty {
                    let stroke = Stroke(tool: tool, color: DrawTools.shared.color, width: DrawTools.shared.width, points: points)
                    edit { $0.draw(stroke) }
                }
                points = []
                store.endCoalescing()
            })
    }

    private func stopSketching() {
        sketching = false
        points = []
    }

    /// Appears when the selection can take a colour: text and sketches.
    @ViewBuilder private var colourBar: some View {
        let colourable = board.items.filter { item in
            guard selection.contains(item.id) else { return false }
            switch item.content {
            case .text, .drawing: return true
            case .image, .swatch, .font: return false
            }
        }
        if !colourable.isEmpty {
            FloatingBar {
                Text(colourable.allSatisfy { if case .text = $0.content { true } else { false } } ? "Text colour" : "Colour")
                ColorRow(selected: colourable.first?.color) { hex in recolour(Set(colourable.map(\.id)), hex) }
                if colourable.contains(where: { $0.color != nil }) {
                    Button("Default") { edit { b in for item in colourable { b.update(item.id) { $0.color = nil } } } }
                }
                Divider().frame(height: 14)
                Text("Size")
                BarButton(symbol: "minus", help: "Smaller") { resize(Set(colourable.map(\.id)), by: 1 / 1.25) }
                BarButton(symbol: "plus", help: "Larger") { resize(Set(colourable.map(\.id)), by: 1.25) }
            }
        }
    }

    private func resize(_ ids: Set<UUID>, by factor: Double) {
        edit(coalescing: "size-\(ids.hashValue)") { $0.scale(ids, by: factor) { TextMetrics.height($0, points: $1, width: $2) } }
    }

    private func recolour(_ ids: Set<UUID>, _ hex: String) {
        edit(coalescing: "colour-\(ids.hashValue)") { $0.recolor(ids, hex) }
    }

    // MARK: Typography

    private var specimens: [(id: UUID, specimen: FontSpecimen)] {
        board.items.compactMap { if case .font(let f) = $0.content { ($0.id, f) } else { nil } }
    }

    private var typographyBar: some View {
        let size = specimens.first?.specimen.points ?? 40
        let lines = board.lineMode == true
        return FloatingBar {
            BarButton(symbol: "folder.badge.plus", help: "Add every font in a folder", action: addFontFolder)
            BarButton(symbol: "doc.badge.plus", help: "Add font files", action: addFontFiles)
            BarButton(symbol: "textformat", help: "Add installed fonts") { showsInstalledFonts = true }
            Divider().frame(height: 14)
            TextField("Sample text", text: $sampleText)
                .textFieldStyle(.plain)
                .frame(width: 150)
                .onSubmit { applyToSpecimens(sample: sampleText.isEmpty ? nil : sampleText, points: nil) }
                .help("Press Return to use this text for every font")
            Slider(value: Binding(get: { size }, set: { applyToSpecimens(sample: nil, points: $0) }), in: 12...160)
                .frame(width: 90)
                .help("Size of the sample text")
            Button { toggleLines() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "text.alignleft")
                    Text(lines ? "Lines on" : "Lines off")
                }
                .padding(.horizontal, 8)
                .frame(height: 22)
                .accentSelection(lines, radius: 8)
            }
            .help("Keep fonts in full-width lines, one under another")
        }
        .padding(.top, 8)
    }

    private func addFontFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = String(localized: "Choose a folder of fonts. Fonts in the folders inside it are included.")
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        let found = FontCatalog.scan(folder)
        guard !found.isEmpty else { store.warning = String(localized: "No font files (TTF, OTF, TTC) were found in that folder."); return }
        let chosen = Array(found.prefix(200))
        if found.count > chosen.count { store.warning = String(localized: "The folder has \(String(found.count)) fonts. The first \(String(chosen.count)) were added.") }
        addSpecimens(FontCatalog.specimens(chosen, sample: sampleText.isEmpty ? nil : sampleText))
    }

    private func addFontFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = ["ttf", "otf", "ttc", "otc"].compactMap { UTType(filenameExtension: $0) }
        guard panel.runModal() == .OK else { return }
        let found = panel.urls.flatMap(FontCatalog.faces)
        guard !found.isEmpty else { store.warning = String(localized: "Those files couldn't be read as fonts."); return }
        addSpecimens(FontCatalog.specimens(found, sample: sampleText.isEmpty ? nil : sampleText))
    }

    private func addSpecimens(_ list: [FontSpecimen]) {
        let spot = board.openSpot
        edit { selection = $0.addSpecimens(list, at: CGPoint(x: spot.x - 260, y: spot.y - 100)) }
        fit()
    }

    private func applyToSpecimens(sample: String?, points: CGFloat?) {
        edit(coalescing: "specimens") { b in
            for entry in specimens {
                b.update(entry.id) { item in
                    guard case .font(var f) = item.content else { return }
                    if let sample { f.sample = sample }
                    if let points { f.points = points }
                    item.content = .font(f)
                    item.frame.size.height = CanvasItem.specimenHeight(f, width: item.frame.width)
                }
            }
            if b.lineMode == true { b.arrangeLines() }
        }
    }

    private func toggleLines() {
        edit { b in
            b.lineMode = b.lineMode == true ? nil : true
            if b.lineMode == true { b.arrangeLines() }
        }
        fit()
    }

    @ViewBuilder private func arrangeMenu(_ ids: Set<UUID>) -> some View {
        Menu("Arrange") {
            ForEach(Alignment2D.allCases, id: \.self) { edge in
                Button(Self.name(edge)) { withAnimation(.snappy) { edit { $0.align(ids, edge) } } }
            }
            .disabled(ids.count < 2)
            Divider()
            Button("Distribute Horizontally") { withAnimation(.snappy) { edit { $0.distribute(ids, .horizontal) } } }
                .disabled(ids.count < 3)
            Button("Distribute Vertically") { withAnimation(.snappy) { edit { $0.distribute(ids, .vertical) } } }
                .disabled(ids.count < 3)
            Button("Tidy Up") { withAnimation(.snappy) { edit { $0.autoArrange(ids) } } }.disabled(ids.count < 2)
            Divider()
            Button("Group  ⌘G") { edit { $0.group(ids) } }.disabled(ids.count < 2)
            Button("Ungroup  ⇧⌘G") { edit { $0.ungroup(ids) } }
        }
    }

    private static func name(_ edge: Alignment2D) -> String {
        switch edge {
        case .left: String(localized: "Align Left")
        case .centerX: String(localized: "Align Centres")
        case .right: String(localized: "Align Right")
        case .top: String(localized: "Align Top")
        case .centerY: String(localized: "Align Middles")
        case .bottom: String(localized: "Align Bottom")
        }
    }

    private func rotate(_ ids: Set<UUID>, by degrees: Double) {
        edit { b in
            for id in ids {
                b.update(id) {
                    let angle = (($0.rotation ?? 0) + degrees + 360).truncatingRemainder(dividingBy: 360)
                    $0.rotation = angle == 0 ? nil : angle
                }
            }
        }
    }

    private func pickColour() {
        let project = projectID
        let point = viewport.toCanvas(center)
        NSColorSampler().show { picked in
            guard let picked else { return }
            Task { @MainActor in
                guard let hex = Color(nsColor: picked).hexString else { return }
                copyText(hex)
                // A chip where you're looking, and a place in the palette.
                edit { selection = $0.addSwatches([hex], at: point) }
                let palette = store.addToPalette([hex], in: project)
                store.announce(String(localized: "\(hex) copied and added to “\(palette)”"))
            }
        }
    }

    @ViewBuilder private func sheetView(_ sheet: BoardSheet) -> some View {
        switch sheet {
        case .info(let asset): InfoSheet(asset: asset)
        case .palette(let asset, let id):
            PaletteSheet(asset: asset, crop: board.items.first { $0.id == id }?.crop) { colors in
                // Chips beside the picture show where they came from; the palette keeps them.
                let below = board.items.first { $0.id == id }?.visibleBounds
                let point = below.map { CGPoint(x: $0.midX, y: $0.maxY + 80) } ?? viewport.toCanvas(center)
                edit { selection = $0.addSwatches(colors, at: point) }
                let palette = store.addToPalette(colors, in: projectID)
                self.sheet = nil
                store.announce(String(localized: "Colours added next to the picture and to “\(palette)”"))
            }
        case .crop(let id):
            if let item = board.items.first(where: { $0.id == id }), let asset = item.asset {
                CropSheet(asset: asset, current: item.crop) { crop in
                    edit { $0.update(id) {
                        $0.crop = crop
                        // Same width; the height follows the new proportions.
                        if let aspect = $0.contentAspect { $0.frame.size.height = $0.frame.width / aspect }
                    } }
                }
            }
        case .shot, .sketch: EmptyView()
        }
    }

    private func finishEditing() {
        guard let current = editing else { return }
        editing = nil
        endTextEditing()
        // A text element left empty is removed.
        if case .text(let id) = current,
           let section = store.section(sectionID, in: projectID), case .moodboard(let now) = section.content,
           let item = now.items.first(where: { $0.id == id }), case .text(let string, _) = item.content,
           string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            edit(coalescing: "text-\(id)") { $0.remove([id]) }
            selection.remove(id)
        }
        store.endCoalescing()
    }

    private func place(_ assets: [AssetRef], around point: CGPoint) {
        let frames = CanvasGeometry.placement(for: assets, around: point)
        let items = zip(assets, frames).map { CanvasItem(content: .image($0), frame: $1) }
        withAnimation(.snappy) { edit { $0.items.append(contentsOf: items) } }
        selection = Set(items.map(\.id))
    }

    private func addText(at point: CGPoint) {
        finishEditing()
        let width: CGFloat = 260
        let height = TextMetrics.height("", points: TextSize.medium.points, width: width)
        let item = CanvasItem(content: .text("", .medium),
                              frame: CGRect(x: point.x, y: point.y - height / 2, width: width, height: height))
        // Shares the typing key, so one undo removes the new element and its text.
        edit(coalescing: "text-\(item.id)") { $0.items.append(item) }
        selection = [item.id]
        editing = .text(item.id)
    }

    private func delete(_ ids: Set<UUID>) {
        editing = nil
        withAnimation(.easeOut(duration: 0.15)) { edit { $0.remove(ids) } }
        selection.subtract(ids)
    }

    private func duplicate(_ ids: Set<UUID>) {
        var groups: [UUID: UUID] = [:]
        let copies = board.items.filter { ids.contains($0.id) }.map { original in
            var copy = original
            copy.id = UUID()
            copy.frame = original.frame.offsetBy(dx: 24, dy: 24)
            copy.groupID = original.groupID.map { old in
                let new = groups[old] ?? UUID()
                groups[old] = new
                return new
            }
            return copy
        }
        edit { $0.items.append(contentsOf: copies) }
        selection = Set(copies.map(\.id))
    }

    private func replace(_ id: UUID) {
        let chosen = MediaImport.chooseFiles(multiple: false)
        guard !chosen.isEmpty else { return }
        MediaImport.add(chosen, store: store) { refs in
            edit { $0.update(id) {
                // Same place and width; height follows the new proportions.
                $0.content = .image(refs[0])
                $0.crop = nil
                $0.frame.size.height = $0.frame.width / refs[0].aspectRatio
            } }
        }
    }

    private func handle(_ key: WorkspaceKey) -> Bool {
        switch key {
        case .delete:
            guard !selection.isEmpty else { return false }
            delete(selection)
        case .escape:
            if sketching { stopSketching(); return true }
            guard !selection.isEmpty else { return false }
            selection = []
        case .paste:
            let sources = MediaImport.fromPasteboard()
            guard !sources.isEmpty else { return false }
            let point = viewport.toCanvas(center)
            MediaImport.add(sources, store: store) { place($0, around: point) }
        case .selectAll: selection = Set(board.items.map(\.id))
        case .space: return false
        case .group:
            guard selection.count > 1 else { return false }
            edit { $0.group(selection) }
        case .ungroup:
            guard !selection.isEmpty else { return false }
            edit { $0.ungroup(selection) }
        case .duplicate:
            guard !selection.isEmpty else { return false }
            duplicate(selection)
        case .zoomIn: zoom(to: camera.scale * 1.25)
        case .zoomOut: zoom(to: camera.scale / 1.25)
        case .actualSize: zoom(to: 1)
        case .fit: fit()
        case .front, .back:
            guard !selection.isEmpty else { return false }
            edit { if case .front = key { $0.bringToFront(selection) } else { $0.sendToBack(selection) } }
        case .arrow(let dx, let dy):
            guard !selection.isEmpty else { return false }
            let ids = selection
            edit(coalescing: "nudge-\(ids.hashValue)") { b in
                for id in ids { b.update(id) { $0.frame = $0.frame.offsetBy(dx: dx, dy: dy) } }
            }
        }
        return true
    }
}

/// The item's rectangle, extended to reach its handles while it is the selection.
private struct HandleArea: Shape {
    let active: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path(active ? rect.insetBy(dx: -10, dy: -10) : rect)
        if active { path.addRect(CGRect(x: rect.midX - 14, y: rect.minY - 40, width: 28, height: 30)) }
        return path
    }
}

/// A grid of faint dots that moves and scales with the canvas, like a workspace.
private struct DotGrid: View {
    let viewport: Viewport

    var body: some View {
        Canvas { context, size in
            // Keep the dots from crowding together when zoomed far out.
            var step = 28 * viewport.scale
            while step < 14 { step *= 2 }
            let radius = min(max(viewport.scale, 0.6), 1.6) * 1.1
            var x = viewport.offset.x.truncatingRemainder(dividingBy: step)
            if x < 0 { x += step }
            let top = viewport.offset.y.truncatingRemainder(dividingBy: step)
            let start = top < 0 ? top + step : top
            var path = Path()
            while x < size.width {
                var y = start
                while y < size.height {
                    path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                    y += step
                }
                x += step
            }
            context.fill(path, with: .color(.primary.opacity(0.16)))
        }
        .allowsHitTesting(false)
    }
}
