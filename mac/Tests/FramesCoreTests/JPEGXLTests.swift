import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import FramesCore

/// A photo-like picture: smooth gradients with fine noise, so it doesn't compress to nothing.
private func photo(width: Int = 480, height: Int = 320, type: UTType, orientation: Int = 1, alpha: Bool = false) -> Data {
    var generator = SystemRandomNumberGenerator()
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let i = (y * width + x) * 4
            let noise = Int.random(in: -12...12, using: &generator)
            pixels[i] = UInt8(clamping: x * 255 / width + noise)
            pixels[i + 1] = UInt8(clamping: y * 255 / height + noise)
            pixels[i + 2] = UInt8(clamping: 128 + noise)
            pixels[i + 3] = alpha && x < width / 4 ? 0 : 255
        }
    }
    let info = alpha ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast
    if alpha { for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] == 0 { pixels[i] = 0; pixels[i + 1] = 0; pixels[i + 2] = 0 } }
    let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info.rawValue)!
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!,
                               [kCGImagePropertyOrientation: orientation, kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    return data as Data
}

private func temporaryRoot() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("frames-jxl-\(UUID().uuidString)")
}

private func storedType(_ store: AssetStore, _ ref: AssetRef) -> String? {
    CGImageSourceCreateWithURL(store.url(for: ref) as CFURL, nil).flatMap { CGImageSourceGetType($0) as String? }
}

final class JPEGXLTests: XCTestCase {
    func testJPEGIsRecompressedWithoutLoss() throws {
        let original = photo(type: .jpeg)
        let store = AssetStore(root: temporaryRoot(), compressesImages: { true })
        let ref = try store.importImage(data: original)
        XCTAssertTrue(ref.fileName.hasSuffix(".jxl"))
        XCTAssertEqual(storedType(store, ref), "public.jpeg-xl")
        XCTAssertEqual([ref.pixelWidth, ref.pixelHeight], [480, 320])
        XCTAssertLessThan(try Data(contentsOf: store.url(for: ref)).count, original.count)
        XCTAssertNotNil(ThumbnailCache(store: store).image(ref, bucket: 320))
    }

    func testPNGIsEncodedAndKeepsTransparency() throws {
        let original = photo(type: .png, alpha: true)
        let store = AssetStore(root: temporaryRoot(), compressesImages: { true })
        let ref = try store.importImage(data: original)
        XCTAssertEqual(storedType(store, ref), "public.jpeg-xl")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(store.url(for: ref) as CFURL, nil))
        let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        XCTAssertEqual(props[kCGImagePropertyHasAlpha] as? Bool, true)
    }

    func testRotatedPhotoIsTurnedUpright() throws {
        let store = AssetStore(root: temporaryRoot(), compressesImages: { true })
        let ref = try store.importImage(data: photo(type: .jpeg, orientation: 6))
        XCTAssertEqual(storedType(store, ref), "public.jpeg-xl")
        XCTAssertEqual([ref.pixelWidth, ref.pixelHeight], [320, 480])
        let thumb = try XCTUnwrap(ThumbnailCache(store: store).image(ref, bucket: 320))
        XCTAssertLessThan(thumb.width, thumb.height)
    }

    func testOffKeepsOriginals() throws {
        let original = photo(type: .png)
        let store = AssetStore(root: temporaryRoot())
        let ref = try store.importImage(data: original)
        XCTAssertEqual(try Data(contentsOf: store.url(for: ref)), original)
    }

    func testAnimationsAndBrokenFilesAreLeftAlone() throws {
        XCTAssertNil(ImageCompressor.compress(Data("hello".utf8)))
        XCTAssertNil(ImageCompressor.compress(photo(type: .gif)))
        let store = AssetStore(root: temporaryRoot(), compressesImages: { true })
        XCTAssertThrowsError(try store.importImage(data: Data("hello".utf8)))
    }

    @MainActor func testExistingLibraryIsConverted() async throws {
        let root = temporaryRoot()
        let store = LibraryStore(root: root)
        let projectID = try XCTUnwrap(store.library.selectedProjectID)
        let boardID = store.storyboardID()
        let a = try store.assets.importImage(data: photo(type: .jpeg))
        let b = try store.assets.importImage(data: photo(type: .png))
        store.editStoryboard(boardID, in: projectID) { $0.insert([a, b]) }
        store.edit { $0.setInfo(AssetInfo(tags: ["kept"]), for: a.fileName) }
        store.flush()

        let saved = await store.compressLibrary()
        XCTAssertGreaterThan(saved, 0)
        let names = store.library.projects.flatMap { $0.sections.flatMap(\.fileNames) }
        XCTAssertEqual(names.count, 2)
        XCTAssertTrue(names.allSatisfy { $0.hasSuffix(".jxl") })
        XCTAssertEqual(store.library.info?[names[0]]?.tags, ["kept"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.assets.url(for: a).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.assets.url(for: b).path))

        let reopened = LibraryStore(root: root)
        XCTAssertEqual(reopened.library, store.library)
        for name in names {
            XCTAssertTrue(FileManager.default.fileExists(atPath: reopened.assets.directory.appendingPathComponent(name).path))
        }
    }
}
