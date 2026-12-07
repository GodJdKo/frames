import XCTest
@testable import FramesCore

final class PinterestTests: XCTestCase {
    private func url(_ s: String) -> URL { URL(string: s)! }

    func testTriesLargestImageFirst() {
        XCTAssertEqual(Pinterest.imageCandidates(for: url("https://i.pinimg.com/236x/ab/cd/ef/x.jpg")).map(\.absoluteString),
                       ["https://i.pinimg.com/originals/ab/cd/ef/x.jpg", "https://i.pinimg.com/736x/ab/cd/ef/x.jpg",
                        "https://i.pinimg.com/236x/ab/cd/ef/x.jpg"])
        XCTAssertEqual(Pinterest.imageCandidates(for: url("https://i.pinimg.com/736x/a/x.jpg")).count, 2)
        for other in ["https://example.com/236x/x.jpg", "http://i.pinimg.com/236x/a/x.jpg", "https://i.pinimg.com/avatars/a.jpg",
                      "https://i.pinimg.com.evil.test/236x/a/x.jpg"] {
            XCTAssertEqual(Pinterest.imageCandidates(for: url(other)), [url(other)])
        }
    }

    func testRecognisesPinPages() {
        XCTAssertTrue(Pinterest.isPin(url("https://www.pinterest.com/pin/123/")))
        XCTAssertTrue(Pinterest.isPin(url("https://fr.pinterest.com/pin/123")))
        XCTAssertFalse(Pinterest.isPin(url("https://www.pinterest.com/someone/board/")))
        XCTAssertFalse(Pinterest.isPin(url("https://pinterest.evil/pin")))
        XCTAssertFalse(Pinterest.isSite(url("https://notpinterest.com/pin/1")))
    }
}
