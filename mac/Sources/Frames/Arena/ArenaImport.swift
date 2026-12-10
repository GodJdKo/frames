import SwiftUI
import UniformTypeIdentifiers
import FramesCore

/// Brings Are.na blocks into the current section. Files are copied into the
/// library, so boards keep working offline.
@MainActor
enum ArenaImport {
    static func add(_ block: ArenaBlock, to section: BoardSection, in projectID: UUID,
                    store: LibraryStore) async throws {
        guard let media = block.media else { return }
        switch media {
        case .text(let string):
            guard case .moodboard(let board) = section.content else { return }
            let width: CGFloat = 300
            let height = TextMetrics.height(string, points: TextSize.small.points, width: width)
            let center = board.openSpot
            store.editMoodboard(section.id, in: projectID) {
                $0.items.append(CanvasItem(content: .text(string, .small), frame: CGRect(
                    x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)))
            }
        case .image(let url, _):
            // Downloaded by address, so the original stays reachable and a preview can be kept.
            MediaImport.add([.credited(.web(url), block.credit)], store: store) { refs in
                place(refs, in: section, of: projectID, store: store)
            }
        case .video(let url, let mime):
            let downloaded = try await ArenaClient.download(url)
            let named = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(UUID().uuidString).\(ArenaDrag.fileExtension(mime))")
            try FileManager.default.moveItem(at: downloaded, to: named)
            MediaImport.add([.temporary(named)], store: store) { refs in
                store.navigate { library in for ref in refs { library.setInfo(block.credit, for: ref.fileName) } }
                place(refs, in: section, of: projectID, store: store)
            }
        }
    }

    /// Appends imported files to a section, in whichever way suits its type.
    static func place(_ refs: [AssetRef], in section: BoardSection, of projectID: UUID, store: LibraryStore) {
        switch section.content {
        case .storyboard:
            store.editStoryboard(section.id, in: projectID) { $0.insert(refs) }
        case .palette:
            break
        case .moodboard:
            // Read the board again: it may have changed while downloading.
            guard let current = store.section(section.id, in: projectID),
                  case .moodboard(let board) = current.content else { return }
            let frames = CanvasGeometry.placement(for: refs, around: board.openSpot)
            store.editMoodboard(section.id, in: projectID) {
                $0.items += zip(refs, frames).map { CanvasItem(content: .image($0), frame: $1) }
            }
        }
    }
}

/// Outside the main actor: the system calls these loaders on its own threads.
enum ArenaDrag {
    /// Lets a tile be dragged onto a board: the file is downloaded when dropped.
    static func dragProvider(for block: ArenaBlock) -> NSItemProvider {
        let provider = NSItemProvider()
        let page = block.page
        provider.registerDataRepresentation(forTypeIdentifier: UTType.url.identifier, visibility: .ownProcess) { done in
            done(page.dataRepresentation, nil)
            return nil
        }
        switch block.media {
        case .image(let url, let mime):
            let type = UTType(mimeType: mime) ?? .jpeg
            provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .ownProcess) { done in
                Task {
                    do { done(try Data(contentsOf: try await ArenaClient.download(url)), nil) }
                    catch { done(nil, error) }
                }
                return nil
            }
        case .video(let url, let mime):
            let type = UTType(mimeType: mime) ?? .mpeg4Movie
            provider.registerFileRepresentation(forTypeIdentifier: type.identifier, visibility: .ownProcess) { done in
                Task {
                    do {
                        let named = FileManager.default.temporaryDirectory
                            .appendingPathComponent("\(UUID().uuidString).\(fileExtension(mime))")
                        try FileManager.default.moveItem(at: try await ArenaClient.download(url), to: named)
                        done(named, false, nil)
                    } catch { done(nil, false, error) }
                }
                return nil
            }
        case .text, nil:
            break
        }
        return provider
    }

    static func fileExtension(_ mime: String) -> String {
        UTType(mimeType: mime)?.preferredFilenameExtension ?? "jpg"
    }
}
