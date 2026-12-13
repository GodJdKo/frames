import AppKit
import FramesCore

/// A logo chosen in Settings, shown above the sidebar instead of the Neptun mark.
enum AppLogo {
    static let fileKey = "logoFile"

    /// Inside the library folder, so a test run with its own data folder never touches the real one.
    static var folder: URL {
        LibraryRepository.defaultRoot.appendingPathComponent("Logo", isDirectory: true)
    }

    /// Copies a picture or SVG into the app's folder and uses it.
    static func choose(_ source: URL) throws {
        guard let image = NSImage(contentsOf: source), image.isValid else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "\(UUID().uuidString).\(source.pathExtension.lowercased())"
        try FileManager.default.copyItem(at: source, to: folder.appendingPathComponent(name))
        remove(except: name)
        UserDefaults.standard.set(name, forKey: fileKey)
    }

    /// Back to the Neptun mark.
    static func reset() {
        remove(except: nil)
        UserDefaults.standard.removeObject(forKey: fileKey)
    }

    private static func remove(except keep: String?) {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for file in files where file != keep { try? FileManager.default.removeItem(at: folder.appendingPathComponent(file)) }
    }

    static func image(named name: String) -> NSImage? {
        NSImage(contentsOf: folder.appendingPathComponent(name))
    }
}
