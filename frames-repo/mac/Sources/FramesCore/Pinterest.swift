import Foundation

public enum Pinterest {
    /// Pins are shown as reduced copies. These are the addresses to try, largest
    /// first, ending with the one that was on screen.
    public static func imageCandidates(for url: URL) -> [URL] {
        guard url.scheme == "https", url.host()?.lowercased() == "i.pinimg.com" else { return [url] }
        var parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count > 1, parts[0].range(of: #"^(\d+x\d*|originals)(_.*)?$"#, options: .regularExpression) != nil
        else { return [url] }
        var found: [URL] = []
        for size in ["originals", "736x"] {
            parts[0] = size
            var changed = URLComponents(url: url, resolvingAgainstBaseURL: false)!
            changed.path = "/" + parts.joined(separator: "/")
            if let candidate = changed.url { found.append(candidate) }
        }
        return found.contains(url) ? found : found + [url]
    }

    public static func isSite(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return host.split(separator: ".").contains("pinterest")
    }

    /// The pin's own page, such as https://www.pinterest.com/pin/123/.
    public static func isPin(_ url: URL) -> Bool {
        let parts = url.pathComponents
        guard isSite(url), let i = parts.firstIndex(of: "pin"), parts.indices.contains(i + 1) else { return false }
        return !parts[i + 1].isEmpty && parts[i + 1] != "/"
    }
}
