import Foundation

/// Keeps a copy of an online video on this Mac, for when it can't be played
/// online. The copy is fetched with yt-dlp and re-encoded with ffmpeg in HEVC:
/// at most 1080p, small, and with no loss you can see. Both tools are installed
/// separately (`brew install yt-dlp ffmpeg`); Frames doesn't include them.
public enum VideoDownload {
    public enum Problem: LocalizedError {
        case missingTools([String])
        case failed(String)

        public var errorDescription: String? {
            switch self {
            case .missingTools(let names):
                String(localized: "Install \(names.joined(separator: " and ")) to keep videos on this Mac, for example with “brew install \(names.joined(separator: " "))”.")
            case .failed(let detail):
                String(localized: "The video couldn't be downloaded. \(detail)")
            }
        }
    }

    /// Where command-line tools are usually installed. Apps don't get the shell's PATH.
    static var searchPaths: [String] {
        let path = ProcessInfo.processInfo.environment["PATH"]?.split(separator: ":").map(String.init) ?? []
        return ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin", NSHomeDirectory() + "/.local/bin"] + path
    }

    public static func tool(_ name: String) -> URL? {
        searchPaths.lazy.map { URL(fileURLWithPath: $0).appendingPathComponent(name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    public static var missingTools: [String] { ["yt-dlp", "ffmpeg"].filter { tool($0) == nil } }

    /// Downloads the video at a page address into `work` and returns the HEVC copy.
    public static func download(_ page: URL, into work: URL) async throws -> URL {
        let missing = missingTools
        guard missing.isEmpty, let ytdlp = tool("yt-dlp"), let ffmpeg = tool("ffmpeg") else { throw Problem.missingTools(missing) }
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        do {
            try await run(ytdlp, ["--no-playlist", "--no-progress", "--quiet", "--no-warnings",
                                  "-f", "bv*[height<=1080]+ba/b[height<=1080]/bv*+ba/b",
                                  "--merge-output-format", "mkv", "--ffmpeg-location", ffmpeg.path,
                                  "-o", work.appendingPathComponent("source.%(ext)s").path, page.absoluteString], in: work)
        } catch Problem.failed(let detail) {
            // YouTube changes often, and a refusal usually means yt-dlp is out of date.
            throw Problem.failed(detail + "\n" + String(localized: "Updating yt-dlp often fixes this: brew upgrade yt-dlp"))
        }
        let files = (try? FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil)) ?? []
        guard let source = files.first(where: { $0.lastPathComponent.hasPrefix("source.") && $0.pathExtension != "part" })
        else { throw Problem.failed("") }
        let output = work.appendingPathComponent("video.mp4")
        let input = ["-y", "-loglevel", "error", "-i", source.path, "-map", "0:v:0", "-map", "0:a:0?"]
        let finish = ["-pix_fmt", "yuv420p", "-tag:v", "hvc1", "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", output.path]
        do {
            // x265 gives the smallest files; quality 23 looks the same as the source.
            try await run(ffmpeg, input + ["-c:v", "libx265", "-preset", "slow", "-crf", "23", "-x265-params", "log-level=error"] + finish, in: work)
        } catch {
            // An ffmpeg without x265: the Mac's own encoder.
            try await run(ffmpeg, input + ["-c:v", "hevc_videotoolbox", "-q:v", "65"] + finish, in: work)
        }
        return output
    }

    private static func run(_ tool: URL, _ arguments: [String], in work: URL) async throws {
        let log = work.appendingPathComponent("\(tool.lastPathComponent).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = tool
            process.arguments = arguments
            process.currentDirectoryURL = work
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = searchPaths.joined(separator: ":")
            process.environment = environment
            process.standardOutput = FileHandle.nullDevice
            process.standardError = handle
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 { done.resume(); return }
                let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
                let last = text.split(separator: "\n").last.map(String.init) ?? ""
                done.resume(throwing: Problem.failed(String(last.prefix(300))))
            }
            do { try process.run() } catch { done.resume(throwing: error) }
        }
    }
}
