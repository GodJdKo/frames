import XCTest
@testable import FramesCore

final class WebsiteTests: XCTestCase {
    func testTypedWebsite() {
        XCTAssertEqual(website(from: " cosmos.so ")?.url.absoluteString, "https://cosmos.so")
        XCTAssertEqual(website(from: "https://www.savee.it/search")?.name, "Savee")
        XCTAssertNil(website(from: "two words.com"))
        XCTAssertNil(website(from: "localhost"))
        XCTAssertNil(website(from: "file://etc.d/x"))
    }

    func testSameAddress() {
        XCTAssertTrue(sameAddress(URL(string: "https://cosmos.so")!, URL(string: "https://www.cosmos.so/")!))
        XCTAssertFalse(sameAddress(URL(string: "https://cosmos.so")!, URL(string: "https://cosmos.so/a")!))
    }
}
