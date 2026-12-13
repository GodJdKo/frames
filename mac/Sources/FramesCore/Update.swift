import Foundation

/// A version number such as 1.2.3, compared the way people expect: 1.10 is newer than 1.9.
public struct AppVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    public let parts: [Int]

    /// Reads "1.2.3", "1.2" or "v1.2.3". Anything else, such as "1.2-beta", is not a version.
    public init?(_ text: String) {
        let trimmed = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let pieces = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(pieces.count) else { return nil }
        var numbers: [Int] = []
        for piece in pieces {
            guard !piece.isEmpty, piece.count < 9, piece.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(piece) else { return nil }
            numbers.append(n)
        }
        parts = numbers
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0, y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }
}

/// A newer release, as announced on GitHub.
public struct AvailableUpdate: Equatable, Sendable {
    public var version: AppVersion
    public var downloadURL: URL
    public var pageURL: URL
    public var notes: String
}

/// Where new versions are announced, and how to read the announcement.
public enum UpdateFeed {
    public static let latest = URL(string: "https://api.github.com/repos/fuckofflee/frames/releases/latest")!
    public static let releasesPage = URL(string: "https://github.com/fuckofflee/frames/releases")!
    public static let assetName = "Frames-Mac.zip"
    /// Downloads are only ever taken from this project's releases.
    static let downloadPrefix = "https://github.com/fuckofflee/frames/releases/download/"

    private struct Release: Decodable {
        struct Asset: Decodable { var name: String; var browser_download_url: String }
        var tag_name: String
        var html_url: String
        var body: String?
        var draft: Bool?
        var prerelease: Bool?
        var assets: [Asset]
    }

    /// The release described by GitHub's answer, if it is a published one that is newer than `current`
    /// and has the Mac download. Otherwise nil.
    public static func newerRelease(in data: Data, than current: AppVersion) throws -> AvailableUpdate? {
        let release = try JSONDecoder().decode(Release.self, from: data)
        guard release.draft != true, release.prerelease != true, let version = AppVersion(release.tag_name), version > current,
              let asset = release.assets.first(where: { $0.name == assetName }),
              asset.browser_download_url.hasPrefix(downloadPrefix),
              let download = URL(string: asset.browser_download_url),
              let page = URL(string: release.html_url), page.scheme == "https" else { return nil }
        return AvailableUpdate(version: version, downloadURL: download, pageURL: page, notes: whatsNew(in: release.body ?? ""))
    }

    /// The part of a release's text that says what changed: everything above the download table,
    /// with the headings and bullets made plain so it reads well in a dialog.
    public static func whatsNew(in body: String) -> String {
        let text = body.replacingOccurrences(of: "\r\n", with: "\n")
        let head = text.components(separatedBy: "## Choose your download").first ?? text
        let lines = head.split(separator: "\n", omittingEmptySubsequences: false).compactMap { raw -> String? in
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") { return nil }
            if line.hasPrefix("- ") || line.hasPrefix("* ") { line = "• " + line.dropFirst(2) }
            // A dialog shows Markdown's marks as they are.
            return line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        }
        var result = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        while result.contains("\n\n\n") { result = result.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
        return result.count > 1200 ? String(result.prefix(1200)) + "…" : result
    }
}

/// Replacing the running app with a new copy.
public enum UpdateInstaller {
    /// A folder beside the app, on the same disk, so that the swap below is a rename and never a half-finished copy.
    public static func stagingFolder(besides app: URL) -> URL {
        app.deletingLastPathComponent().appendingPathComponent(".FramesUpdate-\(UUID().uuidString)", isDirectory: true)
    }

    /// Run after Frames quits: puts the new app where the old one was, and opens it.
    /// Arguments: the process to wait for, the new app, the app to replace, a name for the old one, and "open" or "keep".
    /// If anything goes wrong the old app is put back.
    public static let swapScript = """
    #!/bin/bash
    PID="$1"; NEW="$2"; TARGET="$3"; OLD="$4"; AFTER="$5"
    for _ in $(seq 1 300); do kill -0 "$PID" 2>/dev/null || break; sleep 0.2; done
    if kill -0 "$PID" 2>/dev/null; then rm -rf "$(dirname "$NEW")"; exit 1; fi
    [ -d "$NEW" ] && [ -d "$TARGET" ] || { rm -rf "$(dirname "$NEW")"; exit 1; }
    mv "$TARGET" "$OLD" || exit 1
    if ! mv "$NEW" "$TARGET"; then mv "$OLD" "$TARGET"; [ "$AFTER" = open ] && open "$TARGET"; exit 1; fi
    xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null
    rm -rf "$OLD" "$(dirname "$NEW")"
    [ "$AFTER" = open ] && open "$TARGET"
    exit 0
    """
}
