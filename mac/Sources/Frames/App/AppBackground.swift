import SwiftUI
import ImageIO
import FramesCore

/// A picture chosen in Settings, shown behind the sidebar and around the workspace.
enum AppBackground {
    static let fileKey = "backgroundFile"
    static let dimKey = "backgroundDim"

    /// Inside the library folder, so a test run with its own data folder never touches the real one.
    static var folder: URL {
        LibraryRepository.defaultRoot.appendingPathComponent("Background", isDirectory: true)
    }

    /// Copies a picture into the app's folder and uses it.
    static func choose(_ source: URL) throws {
        guard CGImageSourceCreateWithURL(source as CFURL, nil) != nil else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "\(UUID().uuidString).\(source.pathExtension.lowercased())"
        try FileManager.default.copyItem(at: source, to: folder.appendingPathComponent(name))
        clear(keeping: name)
        UserDefaults.standard.set(name, forKey: fileKey)
    }

    static func clear(keeping keep: String? = nil) {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files where file != keep { try? FileManager.default.removeItem(at: folder.appendingPathComponent(file)) }
        if keep == nil { UserDefaults.standard.removeObject(forKey: fileKey) }
    }

    /// A screen-sized copy, so a large photo doesn't sit in memory whole.
    static func image(named name: String) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 3000] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}

struct BackgroundImageView: View {
    @AppStorage(AppBackground.fileKey) private var file = ""
    @AppStorage(AppBackground.dimKey) private var dim = 0.35
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                GeometryReader { geo in
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                }
                Theme.canvas.opacity(dim)
            }
        }
        .allowsHitTesting(false)
        .task(id: file) {
            let name = file
            image = name.isEmpty ? nil : await Task.detached { AppBackground.image(named: name) }.value
        }
    }
}

/// The background picture drawn so that it lines up with the whole window, whatever part it fills.
struct WindowAlignedBackground: View {
    var body: some View {
        GeometryReader { geo in
            let frame = geo.frame(in: .global)
            let window = NSApp.keyWindow?.contentView?.bounds.size ?? NSApp.windows.first?.contentView?.bounds.size ?? geo.size
            BackgroundImageView()
                .frame(width: window.width, height: window.height)
                .offset(x: -frame.minX, y: -frame.minY)
        }
        .clipped()
    }
}
