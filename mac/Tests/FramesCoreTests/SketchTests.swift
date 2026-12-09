import XCTest
import AVFoundation
import PDFKit
import ImageIO
import UniformTypeIdentifiers
@testable import FramesCore

private func root() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("frames-sketch-\(UUID().uuidString)") }
private func ref() -> AssetRef { AssetRef(fileName: "\(UUID().uuidString).png", pixelWidth: 160, pixelHeight: 90) }
private func line(_ tool: PenTool, _ a: CGPoint, _ b: CGPoint, width: CGFloat = 4) -> Stroke {
    Stroke(tool: tool, color: "#FF0000", width: width, points: [a, CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), b])
}
private func whitePNG() -> Data {
    let c = CGContext(data: nil, width: 320, height: 180, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 320, height: 180))
    let data = NSMutableData()
    let d = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d)
    return data as Data
}

final class SketchTests: XCTestCase {
    func testEveryLineIsAnItemOfItsOwnAndErasesAndRecolours() {
        var board = Moodboard()
        let first = board.draw(line(.pen, .zero, CGPoint(x: 100, y: 0)))
        let second = board.draw(line(.crayon, CGPoint(x: 0, y: 200), CGPoint(x: 300, y: 200)))
        // Nothing groups them, and each can be picked up by itself.
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(board.items.count, 2)
        XCTAssertTrue(board.items.allSatisfy { $0.groupID == nil })
        XCTAssertTrue(board.items[1].frame.contains(CGPoint(x: 299, y: 199)))
        XCTAssertTrue(board.items[0].frame.contains(CGPoint(x: 1, y: -1)))
        XCTAssertFalse(board.items[0].frame.contains(CGPoint(x: 150, y: 200)))
        board.recolor([board.items[1].id], "#00FF00")
        board.erase(at: CGPoint(x: 50, y: 1), radius: 5)
        XCTAssertEqual(board.items.map(\.id), [second])
        guard case .drawing(let d) = board.items[0].content else { return XCTFail() }
        XCTAssertEqual(d.strokes.map(\.tool), [.crayon])
        XCTAssertEqual(d.strokes[0].color, "#00FF00")
        board.erase(at: CGPoint(x: 150, y: 200), radius: 5)
        XCTAssertTrue(board.items.isEmpty)
    }

    func testAThinLineStillHasRoomToBePicked() {
        var board = Moodboard()
        board.draw(line(.pen, .zero, CGPoint(x: 200, y: 0)))
        XCTAssertGreaterThanOrEqual(board.items[0].frame.height, 16)
    }

    func testTextAndLinesGetBiggerAndSmallerAboutTheirCentre() {
        var board = Moodboard()
        let text = CanvasItem(content: .text("Hello", .medium), frame: CGRect(x: 100, y: 100, width: 200, height: 40))
        board.items.append(text)
        board.draw(line(.pen, .zero, CGPoint(x: 100, y: 50)))
        let drawing = board.items[1]
        let picture = CanvasItem(content: .swatch("#FF0000"), frame: CGRect(x: 500, y: 500, width: 50, height: 50))
        board.items.append(picture)

        board.scale([text.id, drawing.id, picture.id], by: 2) { _, points, _ in points * 2 }
        XCTAssertEqual(board.items[0].fontScale, 2)
        XCTAssertEqual(board.items[0].textPoints, TextSize.medium.points * 2)
        XCTAssertEqual(board.items[0].frame.width, 400)
        XCTAssertEqual(board.items[0].frame.midX, 200)
        XCTAssertEqual(board.items[1].frame.width, drawing.frame.width * 2, accuracy: 0.001)
        XCTAssertEqual(board.items[1].frame.midX, drawing.frame.midX, accuracy: 0.001)
        XCTAssertEqual(board.items[2].frame, picture.frame)

        board.scale([text.id], by: 0.5) { _, _, _ in 20 }
        XCTAssertNil(board.items[0].fontScale)
        XCTAssertEqual(board.items[0].frame.width, 200)
        board.scale([text.id], by: 1000) { _, _, _ in 20 }
        XCTAssertEqual(board.items[0].fontScale, Moodboard.fontScaleRange.upperBound)
    }

    func testEveryToolPaintsRepeatably() {
        func paint(_ stroke: Stroke) -> [UInt8] {
            var pixels = [UInt8](repeating: 0, count: 100 * 100 * 4)
            pixels.withUnsafeMutableBytes {
                let c = CGContext(data: $0.baseAddress, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 400,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                StrokePainter.draw([stroke], in: c, scale: CGSize(width: 1, height: 1))
            }
            return pixels
        }
        for tool in PenTool.allCases {
            let s = line(tool, CGPoint(x: 10, y: 50), CGPoint(x: 90, y: 50), width: 8)
            let once = paint(s)
            XCTAssertTrue(once.contains { $0 > 0 }, tool.rawValue)
            XCTAssertEqual(once, paint(s), tool.rawValue)
        }
    }

    func testScenesSurviveReorderingAndRemoval() {
        var board = Storyboard()
        board.insert((0..<5).map { _ in ref() })
        board.frames[0].scene = "A"
        board.frames[2].scene = "B"
        XCTAssertEqual(board.scenes.map(\.frames), [0..<2, 2..<5])
        XCTAssertEqual(board.scenes[1].duration, 9)
        board.move(board.frames[2].id, to: 4)
        XCTAssertEqual(board.frames.map(\.scene), ["A", nil, "B", nil, nil])
        board.remove([board.frames[2].id])
        XCTAssertEqual(board.frames.map(\.scene), ["A", nil, "B", nil])
        board.remove([board.frames[0].id, board.frames[1].id])
        XCTAssertEqual(board.frames.map(\.scene), ["B", nil])
    }

    func testSceneLayout() {
        var board = Storyboard()
        board.insert((0..<5).map { _ in ref() })
        board.frames[0].scene = "A"
        board.frames[2].scene = "B"
        let grid = GridMetrics(width: 940, targetWidth: 300, aspect: 16 / 9, noteHeight: 56)
        let layout = BoardLayout(grid: grid, board: board)
        XCTAssertEqual(layout.headers.keys.sorted(), [0, 2])
        XCTAssertEqual(layout.origin(of: 2).x, 0)
        XCTAssertGreaterThan(layout.origin(of: 2).y, layout.origin(of: 1).y)
        for i in 0..<5 {
            let middle = CGPoint(x: layout.origin(of: i).x + grid.cellWidth / 2 - 2, y: layout.origin(of: i).y + 20)
            XCTAssertEqual(layout.slot(at: middle), i)
            XCTAssertEqual(layout.frameIndex(at: middle), i)
            XCTAssertEqual(layout.insertionIndex(at: middle), i)
        }
        XCTAssertEqual(layout.insertionIndex(at: CGPoint(x: 900, y: 5000)), 5)
        XCTAssertEqual(BoardLayout(grid: grid, board: Storyboard()).contentHeight, grid.cellHeight)
    }

    func testShotListEscaping() {
        var board = Storyboard()
        board.insert([ref(), ref()])
        board.frames[0].scene = "Opening"
        board.frames[0].note = "He says \"go\", then runs"
        board.frames[1].note = "=HYPERLINK(1)"
        let csv = ShotList.csv(board, library: Library())
        XCTAssertTrue(csv.contains("\"He says \"\"go\"\", then runs\""))
        XCTAssertTrue(csv.contains("'=HYPERLINK(1)"))
        XCTAssertEqual(csv.components(separatedBy: "\r\n").count, 4)
        XCTAssertTrue(csv.contains("2,Opening,"))
    }

    func testTemplatesKeepTheStoryboardSelected() {
        for template in ProjectTemplate.allCases {
            var library = Library()
            library.addProject(named: "x", template: template)
            XCTAssertEqual(library.projects[0].sections.map(\.name), template.sections.map(\.name))
            XCTAssertEqual(library.projects[0].sections.map(\.kind), template.sections.map(\.kind))
        }
    }

    func testOwnTemplates() throws {
        var library = Library()
        let p = library.addBoardProject(named: "Source")
        library.updateProject(p) { project in
            project.addMoodboard(named: "Light")
            project.updateSection(project.sections[0].id) {
                var s = Storyboard(); s.aspect = .scope; s.insert([ref()]); $0.content = .storyboard(s)
            }
        }
        let used = library.referencedAssetNames
        let empty = try XCTUnwrap(library.saveTemplate(from: p, name: "Bare", includingContent: false))
        library.saveTemplate(from: p, name: "Full", includingContent: true)
        library.deleteProject(p)
        XCTAssertEqual(library.referencedAssetNames, used, "a template with content keeps its files")

        let templates = try XCTUnwrap(library.templates)
        library.addProject(named: "A", from: templates[1])
        library.addProject(named: "B", from: templates[1])
        let a = library.projects[0], b = library.projects[1]
        XCTAssertEqual(a.sections.map(\.name), ["Storyboard", "Light"])
        XCTAssertNotEqual(a.sections[0].id, b.sections[0].id)
        guard case .storyboard(let first) = a.sections[0].content, case .storyboard(let second) = b.sections[0].content
        else { return XCTFail() }
        XCTAssertNotEqual(first.frames[0].id, second.frames[0].id)
        XCTAssertEqual(first.aspect, .scope)
        XCTAssertTrue(templates[0].project.sections[0].assets.isEmpty)

        let light = templates[0].project.sections[1].id
        library.setTemplate(empty, name: "Renamed", sections: [TemplateSection(id: templates[0].project.sections[0].id, name: "Storyboard", kind: .storyboard), TemplateSection(name: "New"), TemplateSection(id: light, name: "Lighting"), TemplateSection(name: "  ")])
        library.setTemplate(nil, name: "Scratch", sections: [TemplateSection(name: "Type", kind: .typography)])
        XCTAssertEqual(library.templates?.map(\.name), ["Renamed", "Full", "Scratch"])
        XCTAssertEqual(library.templates?[0].project.sections.map(\.name), ["Storyboard", "New", "Lighting"])
        XCTAssertEqual(library.templates?[0].project.sections[2].id, light)
        library.deleteTemplate(empty)
        XCTAssertEqual(library.templates?.count, 2)
        XCTAssertEqual(try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(library)), library)
    }

    func testDeck() throws {
        let store = AssetStore(root: root())
        let a = try store.importImage(data: whitePNG())
        var library = Library()
        let p = library.addProject(named: "Deck", template: .shortFilm)
        library.updateProject(p) { project in
            project.updateSection(project.sections[0].id) {
                var s = Storyboard(); s.insert([a, a]); s.frames[0].scene = "Dawn"; $0.content = .storyboard(s)
            }
            project.updateSection(project.sections[1].id) {
                var m = Moodboard(); m.draw(line(.marker, .zero, CGPoint(x: 90, y: 40))); $0.content = .moodboard(m)
            }
        }
        let project = library.projects[0]
        let data = try BoardExporter.pitchDeck(project, sections: Set(project.sections.map(\.id)), subtitle: "Treatment",
                                               dark: false, library: library, thumbnails: ThumbnailCache(store: store))
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(pdf.pageCount, 5, "cover, two section titles, one board page each")
        XCTAssertTrue(pdf.string!.contains("Treatment"))
        XCTAssertTrue(pdf.string!.contains("Dawn"))
    }

    func testVideoExportWithAnnotationsAndSound() async throws {
        let folder = root()
        let store = AssetStore(root: folder)
        let a = try store.importImage(data: whitePNG())
        var board = Storyboard()
        board.insert([a, a])
        board.frames[0].shot = ShotDetails(duration: 1)
        board.frames[1].shot = ShotDetails(duration: 0.5)
        board.frames[0].strokes = [Stroke(tool: .pen, color: "#FF0000", width: 0.2, points: [CGPoint(x: 0, y: 0.15), CGPoint(x: 1, y: 0.15)])]
        let wav = folder.appendingPathComponent("tone.wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        do {
            let file = try AVAudioFile(forWriting: wav, settings: format.settings)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100 * 4)!
            buffer.frameLength = buffer.frameCapacity
            for i in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][i] = sin(Float(i) / 20) * 0.2 }
            try file.write(from: buffer)
        }
        board.soundtrack = try await store.importSoundtrack(at: wav)
        let out = folder.appendingPathComponent("animatic.mp4")
        try await VideoExporter.export(board, to: out, assets: store, thumbnails: ThumbnailCache(store: store), longSide: 640)
        let movie = AVURLAsset(url: out)
        let length = try await movie.load(.duration).seconds
        XCTAssertEqual(length, 1.5, accuracy: 0.1)
        let tracks = try await (movie.loadTracks(withMediaType: .video).count, movie.loadTracks(withMediaType: .audio).count)
        XCTAssertEqual([tracks.0, tracks.1], [1, 1])
        let generator = AVAssetImageGenerator(asset: movie)
        let first = try await generator.image(at: CMTime(seconds: 0.2, preferredTimescale: 600)).image
        // The annotation sits near the top, and only on the first frame.
        func pixel(_ image: CGImage, y: Int) -> [Int] {
            var p = [UInt8](repeating: 0, count: 4)
            p.withUnsafeMutableBytes {
                let c = CGContext(data: $0.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.draw(image.cropping(to: CGRect(x: image.width / 2, y: y, width: 1, height: 1))!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            return p.map(Int.init)
        }
        XCTAssertLessThan(pixel(first, y: first.height * 15 / 100)[1], 100, "red line")
        XCTAssertGreaterThan(pixel(first, y: first.height * 85 / 100)[1], 200, "white below")
        if let keep = ProcessInfo.processInfo.environment["EXPORT_DIR"] {
            try FileManager.default.copyItem(at: out, to: URL(fileURLWithPath: keep + "/animatic.mp4"))
        }
    }

    @MainActor func testDailySnapshotsProtectDeletedWork() throws {
        let folder = root()
        let store = LibraryStore(root: folder)
        let a = try store.assets.importImage(data: whitePNG())
        let p = store.library.selectedProjectID!, sb = store.storyboardID()
        store.editStoryboard(sb, in: p) { $0.insert([a]) }
        store.flush()
        let repository = LibraryRepository(root: folder)
        repository.snapshot(on: Date(timeIntervalSinceNow: -86_400))
        store.edit { $0.deleteProject(p) }
        store.flush()
        let reopened = LibraryStore(root: folder)
        XCTAssertTrue(FileManager.default.fileExists(atPath: reopened.assets.url(for: a).path), "kept for the backup")
        let old = try XCTUnwrap(reopened.snapshots.first { $0.library.projects.contains { $0.id == p } })
        reopened.recover(old.library.projects[0], from: old.library, label: "recovered")
        XCTAssertEqual(reopened.library.projects.last?.sections.first(where: \.isStoryboard)?.assets, [a])
        for day in 2...30 { repository.snapshot(on: Date(timeIntervalSinceNow: Double(-day) * 86_400)) }
        XCTAssertLessThanOrEqual(repository.snapshots().count, 14)
    }
}
