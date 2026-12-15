import AppKit

/// A text element on a board can hold a little Markdown, so text pasted with its look keeps it:
/// headings, bold, italic, struck-through and code words, links, lists and quotes.
/// Away from editing the marks are not shown, only the look they give.
public enum BoardText {
    public struct Style: Equatable, Sendable {
        public var bold = false, italic = false, strike = false, code = false, link = false
        /// Size relative to the element's own: larger for headings.
        public var scale: CGFloat = 1
    }

    private static let marks = try! NSRegularExpression(
        pattern: #"\*\*\S|__\S|~~\S|`[^`\n]+`|\[[^\]\n]+\]\(https?://|^#{1,3} |^\s*[-*+] |^\s*\d+[.)] |^> |(^|[^\w*])\*[^\s*]"#,
        options: [.anchorsMatchLines])

    /// Whether the text uses any of the marks this understands.
    public static func hasMarks(_ text: String) -> Bool {
        marks.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    private static let inline = try! NSRegularExpression(pattern:
        #"\*\*(?=\S)(.+?)(?<=\S)\*\*|__(?=\S)(.+?)(?<=\S)__|~~(?=\S)(.+?)(?<=\S)~~|`([^`\n]+)`|\[([^\]\n]+)\]\((https?://[^)\s]+)\)|(?<![*\w])\*(?=[^\s*])([^*\n]+?)(?<=\S)\*(?![*\w])|(?<![_\w])_(?=[^\s_])([^_\n]+?)(?<=\S)_(?![_\w])"#)

    /// The words as they are shown, each piece with its look. Lines are kept apart by "\n".
    public static func runs(_ text: String) -> [(String, Style)] {
        var out: [(String, Style)] = []
        let lines = text.components(separatedBy: "\n")
        for (index, raw) in lines.enumerated() {
            var line = raw
            var style = Style()
            var lead = ""
            if let heading = line.range(of: #"^#{1,3} "#, options: .regularExpression) {
                let level = line[heading].count - 1
                style.bold = true
                style.scale = [1.6, 1.3, 1.15][level - 1]
                line.removeSubrange(heading)
            } else if let quote = line.range(of: #"^> ?"#, options: .regularExpression) {
                style.italic = true
                line.removeSubrange(quote)
            } else if let item = line.range(of: #"^\s*[-*+] (\[[ xX]\] )?"#, options: .regularExpression) {
                let mark = String(line[item])
                let indent = String(mark.prefix { $0 == " " || $0 == "\t" })
                lead = indent + (mark.contains("[ ]") ? "☐ " : mark.lowercased().contains("[x]") ? "☑ " : "• ")
                line.removeSubrange(item)
            }
            if !lead.isEmpty { out.append((lead, Style())) }
            parse(line, style, into: &out)
            if index < lines.count - 1 { out.append(("\n", Style())) }
        }
        return out
    }

    private static func parse(_ text: String, _ outer: Style, into out: inout [(String, Style)]) {
        let ns = text as NSString
        var cursor = 0
        for match in inline.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if match.range.location > cursor {
                out.append((ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor)), outer))
            }
            var style = outer
            func group(_ i: Int) -> String? {
                let r = match.range(at: i)
                return r.location == NSNotFound ? nil : ns.substring(with: r)
            }
            if let inner = group(1) ?? group(2) { style.bold = true; parse(inner, style, into: &out) }
            else if let inner = group(3) { style.strike = true; parse(inner, style, into: &out) }
            else if let inner = group(4) { style.code = true; out.append((inner, style)) }
            else if let inner = group(5) { style.link = true; parse(inner, style, into: &out) }
            else if let inner = group(7) ?? group(8) { style.italic = true; parse(inner, style, into: &out) }
            cursor = NSMaxRange(match.range)
        }
        if cursor < ns.length { out.append((ns.substring(from: cursor), outer)) }
    }

    /// The font a piece is drawn in, from the element's typeface, weight, slant and size.
    public static func font(_ style: Style, family: String?, bold: Bool, italic: Bool, size: CGFloat) -> NSFont {
        let points = size * style.scale
        if style.code { return NSFont.monospacedSystemFont(ofSize: points * 0.92, weight: bold || style.bold ? .bold : .regular) }
        return CanvasItem.font(family: family, bold: bold || style.bold, italic: italic || style.italic, size: points)
    }

    /// The text drawn, for measuring.
    public static func attributed(_ text: String, family: String?, bold: Bool, italic: Bool, size: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (piece, style) in runs(text) {
            var attributes: [NSAttributedString.Key: Any] = [.font: font(style, family: family, bold: bold, italic: italic, size: size)]
            if style.strike { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
            if style.link { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            result.append(NSAttributedString(string: piece, attributes: attributes))
        }
        return result
    }
}
