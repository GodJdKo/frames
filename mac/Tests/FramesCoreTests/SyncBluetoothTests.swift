import XCTest
import CoreGraphics
import ImageIO
@testable import FramesCore

/// The Bluetooth transport cuts the channel's bytes into pieces as small as the link takes and waits when
/// the link is busy; two channels must still agree on the code and read each other's frames.
final class SyncBluetoothTests: XCTestCase {
    @MainActor func testChannelsTalkOverSmallBusyPieces() {
        let a = BluetoothTransport(), b = BluetoothTransport()
        var calls = 0
        func wire(_ from: BluetoothTransport, _ to: BluetoothTransport) {
            from.chunkSize = { 20 }
            from.write = { chunk in
                calls += 1
                // Busy every third piece: the piece is kept and sent on the next pump.
                if calls % 3 == 0 { return false }
                XCTAssertLessThanOrEqual(chunk.count, 20)
                to.received(chunk)
                return true
            }
        }
        wire(a, b)
        wire(b, a)
        let left = SyncChannel(transport: a, identity: SyncIdentity(name: "Left"))
        let right = SyncChannel(transport: b, identity: SyncIdentity(name: "Right"))
        var got: [(SyncChannel.Kind, Data)] = []
        right.onMessage = { got.append(($0, $1)) }
        left.start()
        right.start()
        a.opened()
        b.opened()
        for _ in 0..<200 where !(left.isReady && right.isReady) { a.pump(); b.pump() }
        XCTAssertTrue(left.isReady && right.isReady)
        XCTAssertEqual(left.code, right.code)
        XCTAssertEqual(left.peerName, "Right")

        left.control(["type": "want-thumbnail", "name": "a.jpg"])
        left.send(.thumbnail, SyncChannel.filePart(name: "a.jpg", offset: 0, total: 3, data: Data([1, 2, 3])))
        for _ in 0..<200 where got.count < 2 { a.pump(); b.pump() }
        XCTAssertEqual(got.count, 2)
        XCTAssertEqual(got.first?.0, .control)
        XCTAssertEqual(got.last?.0, .thumbnail)
        XCTAssertEqual(try? SyncChannel.readFilePart(got.last!.1).data, Data([1, 2, 3]))
        XCTAssertFalse(left.carriesFiles)
    }

    /// The empty frame a peripheral sends to hang up closes the other channel.
    @MainActor func testGoodbyeClosesTheChannel() {
        let a = BluetoothTransport()
        let channel = SyncChannel(transport: a, identity: SyncIdentity(name: "Left"))
        var closed = false
        channel.onClose = { closed = true }
        channel.start()
        a.opened()
        a.received(BluetoothTransport.goodbye)
        XCTAssertTrue(closed)
    }

    func testThumbnailIsSmall() throws {
        let width = 1200, height = 800
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        for x in stride(from: 0, to: width, by: 40) {
            context.setFillColor(red: CGFloat(x) / CGFloat(width), green: 0.4, blue: 0.7, alpha: 1)
            context.fill(CGRect(x: x, y: 0, width: 40, height: height))
        }
        let jpeg = try XCTUnwrap(SyncAssets.thumbnailJPEG(try XCTUnwrap(context.makeImage())))
        XCTAssertLessThan(jpeg.count, 10_000)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, SyncAssets.thumbnailSide)
        XCTAssertEqual(image.height, SyncAssets.thumbnailSide * 2 / 3)
    }
}
