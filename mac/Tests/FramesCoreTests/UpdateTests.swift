import XCTest
@testable import FramesCore

final class UpdateTests: XCTestCase {
    func testVersionsCompareByNumber() {
        let v = { AppVersion($0)! }
        XCTAssertLessThan(v("1.0.1"), v("1.0.2"))
        XCTAssertLessThan(v("1.9"), v("1.10"))
        XCTAssertLessThan(v("1.0.1"), v("1.1"))
        XCTAssertEqual(v("1.0"), v("1.0.0"))
        XCTAssertEqual(v("v2.3.4"), v("2.3.4"))
        XCTAssertEqual(v("v2.3.4").description, "2.3.4")
        XCTAssertGreaterThan(v("10.0.0"), v("9.9.9"))
    }

    func testThingsThatAreNotVersionsAreRefused() {
        for text in ["", "v", "1..2", "1.2-beta", "latest", "1.2.3.4.5", "1.a", "-1.0", "٣.٤"] { XCTAssertNil(AppVersion(text), text) }
    }

    private func release(tag: String = "v1.0.2", draft: Bool = false, prerelease: Bool = false,
                         asset: String = "Frames-Mac.zip", url: String? = nil, page: String = "https://github.com/fuckofflee/frames/releases/tag/v1.0.2") -> Data {
        let link = url ?? "https://github.com/fuckofflee/frames/releases/download/\(tag)/\(asset)"
        let json: [String: Any] = ["tag_name": tag, "html_url": page, "body": "What changed", "draft": draft, "prerelease": prerelease,
                                   "assets": [["name": "Frames-Windows-Setup.exe", "browser_download_url": "https://github.com/fuckofflee/frames/releases/download/\(tag)/Frames-Windows-Setup.exe"],
                                              ["name": asset, "browser_download_url": link]]]
        return try! JSONSerialization.data(withJSONObject: json)
    }

    func testANewerReleaseIsOffered() throws {
        let update = try XCTUnwrap(UpdateFeed.newerRelease(in: release(), than: AppVersion("1.0.1")!))
        XCTAssertEqual(update.version, AppVersion("1.0.2"))
        XCTAssertEqual(update.downloadURL.lastPathComponent, "Frames-Mac.zip")
        XCTAssertEqual(update.notes, "What changed")
    }

    func testTheSameOrAnOlderReleaseIsNot() throws {
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(), than: AppVersion("1.0.2")!))
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(), than: AppVersion("1.1")!))
    }

    func testDraftsPrereleasesAndReleasesWithoutTheMacAppAreIgnored() throws {
        let now = AppVersion("1.0.1")!
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(draft: true), than: now))
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(prerelease: true), than: now))
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(asset: "Other.zip"), than: now))
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(tag: "nightly"), than: now))
    }

    func testDownloadsOnlyComeFromThisProjectsReleases() throws {
        let now = AppVersion("1.0.1")!
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(url: "https://example.com/Frames-Mac.zip"), than: now))
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(url: "http://github.com/fuckofflee/frames/releases/download/v1.0.2/Frames-Mac.zip"), than: now))
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(url: "https://github.com/someone-else/frames/releases/download/v1.0.2/Frames-Mac.zip"), than: now))
        XCTAssertNil(try UpdateFeed.newerRelease(in: release(page: "http://example.com"), than: now))
    }

    func testUnreadableAnswersThrow() {
        XCTAssertThrowsError(try UpdateFeed.newerRelease(in: Data("not json".utf8), than: AppVersion("1.0")!))
    }

    // MARK: The swap

    private func run(_ arguments: [String], waitingFor process: Process) throws -> Int32 {
        let script = FileManager.default.temporaryDirectory.appendingPathComponent("swap-\(UUID().uuidString).sh")
        try UpdateInstaller.swapScript.write(to: script, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: script) }
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/bash")
        shell.arguments = [script.path, String(process.processIdentifier)] + arguments
        try shell.run()
        shell.waitUntilExit()
        return shell.terminationStatus
    }

    private func sleeper() throws -> Process {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sleep"); p.arguments = ["1"]; try p.run(); return p
    }

    private func fakeApp(_ url: URL, containing text: String) throws {
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        try text.write(to: url.appendingPathComponent("Contents/marker"), atomically: true, encoding: .utf8)
    }

    func testSwapReplacesTheAppAfterItQuitsAndCleansUp() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("swap-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Frames.app")
        let staging = UpdateInstaller.stagingFolder(besides: target)
        XCTAssertEqual(staging.deletingLastPathComponent().path, root.path)
        try fakeApp(target, containing: "old")
        try fakeApp(staging.appendingPathComponent("Frames.app"), containing: "new")
        let old = root.appendingPathComponent(".Frames-old")
        let status = try run([staging.appendingPathComponent("Frames.app").path, target.path, old.path, "keep"], waitingFor: try sleeper())
        XCTAssertEqual(status, 0)
        XCTAssertEqual(try String(contentsOf: target.appendingPathComponent("Contents/marker")), "new")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["Frames.app"])
    }

    func testSwapLeavesTheOldAppAloneWhenTheNewOneIsMissing() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("swap-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Frames.app")
        try fakeApp(target, containing: "old")
        let status = try run([root.appendingPathComponent("nothing/Frames.app").path, target.path, root.appendingPathComponent(".old").path, "keep"], waitingFor: try sleeper())
        XCTAssertNotEqual(status, 0)
        XCTAssertEqual(try String(contentsOf: target.appendingPathComponent("Contents/marker")), "old")
    }

    func testSwapWaitsForTheAppToQuit() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("swap-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("Frames.app")
        try fakeApp(target, containing: "old")
        let running = Process(); running.executableURL = URL(fileURLWithPath: "/bin/sleep"); running.arguments = ["3"]; try running.run()
        let staging = UpdateInstaller.stagingFolder(besides: target)
        try fakeApp(staging.appendingPathComponent("Frames.app"), containing: "new")
        let status = try run([staging.appendingPathComponent("Frames.app").path, target.path, root.appendingPathComponent(".old").path, "keep"], waitingFor: running)
        // The old app was still running for 3 seconds; the swap waited for that, then went ahead.
        XCTAssertFalse(running.isRunning)
        XCTAssertEqual(status, 0)
        XCTAssertEqual(try String(contentsOf: target.appendingPathComponent("Contents/marker")), "new")
    }
}

final class ReleaseNotesTests: XCTestCase {
    func testOnlyWhatChangedIsShown() {
        let body = "## What's new\r\n- Fixed **A**\r\n- Fixed B\r\n\r\n\r\n\r\n## Choose your download below, under Assets\r\n\r\n| Mac | x |"
        XCTAssertEqual(UpdateFeed.whatsNew(in: body), "• Fixed **A**\n• Fixed B")
        XCTAssertEqual(UpdateFeed.whatsNew(in: ""), "")
        XCTAssertLessThanOrEqual(UpdateFeed.whatsNew(in: String(repeating: "word ", count: 1000)).count, 1201)
    }
}
