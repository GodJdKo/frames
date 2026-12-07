import Foundation

/// A website typed by hand, such as "cosmos.so", as an address and a short name.
public func website(from typed: String) -> (url: URL, name: String)? {
    let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, text.rangeOfCharacter(from: .whitespaces) == nil,
          let url = URL(string: text.contains("://") ? text : "https://\(text)"),
          url.scheme == "https" || url.scheme == "http",
          var host = url.host(), host.contains(".")
    else { return nil }
    if host.hasPrefix("www.") { host.removeFirst(4) }
    let word = host.prefix { $0 != "." }
    return (url, word.prefix(1).uppercased() + word.dropFirst())
}

/// One favourite per page: sites add "www." or a final slash to the address that was typed.
public func sameAddress(_ a: URL, _ b: URL) -> Bool {
    func plain(_ url: URL) -> String {
        var text = url.absoluteString.replacingOccurrences(of: "://www.", with: "://")
        if text.hasSuffix("/") { text.removeLast() }
        return text
    }
    return plain(a) == plain(b)
}
