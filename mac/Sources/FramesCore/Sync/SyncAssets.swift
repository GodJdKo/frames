import Foundation
import CryptoKit
import ImageIO

/// Picture, video, sound and font files between devices (docs/sync.md, "Files"). The document lists each
/// file the library uses with its SHA-256 and size; a device that lacks one fetches it from any paired
/// device that has it, a piece at a time, and keeps it only if it matches. Windows: files.ts.
public enum SyncAssets {
    /// Each request asks for this much of a file.
    public static let part = 512 * 1024
    /// Thumbnails sent over Bluetooth are about 5 KB; larger ones are refused.
    public static let thumbnailLimit = 64 * 1024
    /// The long side of a thumbnail, in pixels.
    public static let thumbnailSide = 160

    public struct Entry: Equatable, Sendable {
        public var sha256: String
        public var bytes: Int
    }

    /// The file list in a document tree.
    public static func list(_ tree: Json) -> [String: Entry] {
        guard case .object(let list)? = tree["assets"] else { return [:] }
        var out: [String: Entry] = [:]
        for (name, entry) in list {
            if let sha = entry["sha256"]?.text, case .number(let bytes)? = entry["bytes"] { out[name] = Entry(sha256: sha, bytes: Int(bytes)) }
        }
        return out
    }

    /// Every file the library refers to, those of `first` (a project id) first.
    public static func referenced(_ tree: Json, first: String? = nil) -> [String] {
        var names: [String] = []
        func walk(_ value: Json?) {
            switch value {
            case .array(let a)?: a.forEach(walk)
            case .object(let o)?:
                for key in o.keys.sorted() {
                    if key == "fileName", let name = o[key]?.text { names.append(name) } else { walk(o[key]) }
                }
            case .string(let text)? where text.contains(NoteMarkup.imageScheme):
                // Pictures shown in notes.
                names += NoteMarkup.images(in: text).map(\.fileName)
            default: break
            }
        }
        if let first, let project = tree["projects"]?[first] { walk(project) }
        walk(tree["projects"])
        walk(tree["templates"])
        var seen: Set<String> = []
        return names.filter { seen.insert($0).inserted }
    }

    static func plain(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && !name.contains("\\") && !name.hasPrefix(".")
    }

    public static func hash(_ url: URL) throws -> Entry {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var bytes = 0
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
            bytes += chunk.count
        }
        return Entry(sha256: hasher.finalize().map { String(format: "%02x", $0) }.joined(), bytes: bytes)
    }

    /// Operations adding files this device has and the list lacks. Reads files: call it off the main thread.
    public static func listOwnFiles(_ tree: Json, assets: URL) -> [SyncOp] {
        let known = list(tree)
        var ops: [SyncOp] = []
        if tree["assets"] == nil { ops.append(.put(["assets"], .object([:]))) }
        for name in referenced(tree) where known[name] == nil && plain(name) {
            let url = assets.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path), let entry = try? hash(url) else { continue }
            ops.append(.put(["assets", name], .object(["sha256": .string(entry.sha256), "bytes": .number(Double(entry.bytes))])))
        }
        return ops
    }
}

/// What the sync service needs to read and store files.
@MainActor
public protocol SyncFileStore: AnyObject {
    /// Files the library refers to and this device lacks, the most wanted first.
    func wanted() -> [String]
    func read(_ name: String, offset: Int, length: Int) -> (data: Data, total: Int)?
    /// How much of a file has already arrived.
    func received(_ name: String) -> Int
    /// Stores a piece: .done once the whole file is in and matches its hash, .bad when it doesn't (it is thrown away).
    func write(_ name: String, offset: Int, total: Int, data: Data) -> SyncPieceResult
    /// A small JPEG of a file this device has, for a device that can't fetch the file yet. Nil if it can't make one.
    func thumbnail(_ name: String) async -> Data?
    func hasThumbnail(_ name: String) -> Bool
    /// Keeps a thumbnail from another device until the file arrives. False if it isn't a picture.
    func saveThumbnail(_ name: String, _ data: Data) -> Bool
}

public enum SyncPieceResult { case more, done, bad }

/// Files in Assets/, pieces still arriving in Sync/incoming/, thumbnails of files still to come in Sync/thumbnails/.
@MainActor
public final class SyncAssetFiles: SyncFileStore {
    let assets: URL
    let incoming: URL
    let thumbnails: URL
    let tree: () -> Json
    let selectedProject: () -> String?
    let makeThumbnail: (String) async -> Data?

    public init(assets: URL, sync: URL, tree: @escaping () -> Json, selectedProject: @escaping () -> String?,
                makeThumbnail: @escaping (String) async -> Data?) {
        self.assets = assets
        self.incoming = sync.appendingPathComponent("incoming")
        self.thumbnails = sync.appendingPathComponent("thumbnails")
        self.tree = tree
        self.selectedProject = selectedProject
        self.makeThumbnail = makeThumbnail
    }

    /// Where the thumbnail of a file still to come is kept.
    public static func thumbnailURL(_ name: String, sync: URL) -> URL? {
        SyncAssets.plain(name) ? sync.appendingPathComponent("thumbnails").appendingPathComponent(name + ".jpg") : nil
    }

    public func thumbnail(_ name: String) async -> Data? {
        guard has(name) else { return nil }
        return await makeThumbnail(name)
    }

    public func hasThumbnail(_ name: String) -> Bool {
        guard SyncAssets.plain(name) else { return true }
        return FileManager.default.fileExists(atPath: thumbnails.appendingPathComponent(name + ".jpg").path)
    }

    public func saveThumbnail(_ name: String, _ data: Data) -> Bool {
        guard SyncAssets.plain(name), let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { return false }
        do {
            try FileManager.default.createDirectory(at: thumbnails, withIntermediateDirectories: true)
            try data.write(to: thumbnails.appendingPathComponent(name + ".jpg"), options: .atomic)
            return true
        } catch { return false }
    }

    private func has(_ name: String) -> Bool {
        SyncAssets.plain(name) && FileManager.default.fileExists(atPath: assets.appendingPathComponent(name).path)
    }

    public func wanted() -> [String] {
        let tree = tree()
        let list = SyncAssets.list(tree)
        return SyncAssets.referenced(tree, first: selectedProject()).filter { list[$0] != nil && SyncAssets.plain($0) && !has($0) }
    }

    public func read(_ name: String, offset: Int, length: Int) -> (data: Data, total: Int)? {
        guard has(name), let handle = try? FileHandle(forReadingFrom: assets.appendingPathComponent(name)) else { return nil }
        defer { try? handle.close() }
        guard let total = try? handle.seekToEnd(), offset >= 0, offset <= Int(total) else { return nil }
        try? handle.seek(toOffset: UInt64(offset))
        let data = (try? handle.read(upToCount: min(length, Int(total) - offset))) ?? Data()
        return (data, Int(total))
    }

    public func received(_ name: String) -> Int {
        let url = incoming.appendingPathComponent(name)
        guard SyncAssets.plain(name), let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int else { return 0 }
        return size
    }

    public func write(_ name: String, offset: Int, total: Int, data: Data) -> SyncPieceResult {
        guard let entry = SyncAssets.list(tree())[name], SyncAssets.plain(name), entry.bytes == total else { return .bad }
        let url = incoming.appendingPathComponent(name)
        let manager = FileManager.default
        guard offset == received(name) else {
            try? manager.removeItem(at: url)
            return .bad
        }
        do {
            try manager.createDirectory(at: incoming, withIntermediateDirectories: true)
            if !manager.fileExists(atPath: url.path) { manager.createFile(atPath: url.path, contents: nil) }
            let handle = try FileHandle(forWritingTo: url)
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
            try handle.close()
            let size = offset + data.count
            if size < total { return .more }
            guard size == total, try SyncAssets.hash(url) == entry else {
                try? manager.removeItem(at: url)
                return .bad
            }
            try manager.createDirectory(at: assets, withIntermediateDirectories: true)
            try manager.moveItem(at: url, to: assets.appendingPathComponent(name))
            try? manager.removeItem(at: thumbnails.appendingPathComponent(name + ".jpg"))
            return .done
        } catch {
            try? manager.removeItem(at: url)
            return .bad
        }
    }
}

extension SyncAssets {
    /// A JPEG of about 5 KB from a picture: long side `thumbnailSide`, quality 0.6.
    public static func thumbnailJPEG(_ image: CGImage) -> Data? {
        let scale = min(1, CGFloat(thumbnailSide) / CGFloat(max(image.width, image.height)))
        let width = max(1, Int(CGFloat(image.width) * scale)), height = max(1, Int(CGFloat(image.height) * scale))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let small = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, small, [kCGImageDestinationLossyCompressionQuality: 0.6] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
