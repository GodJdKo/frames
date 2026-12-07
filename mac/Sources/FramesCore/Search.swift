import Foundation

public struct SearchResult: Identifiable, Equatable, Sendable {
    public let address: SectionAddress
    public let itemID: UUID
    public let asset: AssetRef?
    public let title: String
    public let location: String
    public var id: UUID { itemID }
}

extension Library {
    /// Frames and canvas items matching every word, looked for in descriptions,
    /// text, shot details, tags, sources and the names of their section and project.
    public func search(_ query: String, limit: Int = 200) -> [SearchResult] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        var results: [SearchResult] = []
        for project in projects {
            for section in project.sections {
                let address = SectionAddress(project: project.id, section: section.id)
                let location = "\(project.name) › \(section.name)"
                func consider(_ id: UUID, _ asset: AssetRef?, _ texts: [String]) {
                    let details = asset.map { info(for: $0) } ?? AssetInfo()
                    let own = texts + (details.tags ?? [])
                        + [details.title, details.author, details.source?.absoluteString].compactMap { $0 }
                    let haystack = (own + [project.name, section.name]).joined(separator: "\n").lowercased()
                    guard results.count < limit, words.allSatisfy(haystack.contains) else { return }
                    results.append(SearchResult(address: address, itemID: id, asset: asset,
                                                title: own.first { !$0.isEmpty } ?? "", location: location))
                }
                switch section.content {
                case .storyboard(let board):
                    for f in board.frames { consider(f.id, f.asset, [f.note, f.shot?.summary ?? "", f.scene ?? ""]) }
                case .palette(let palette):
                    for category in palette.categories {
                        for colour in category.colors { consider(colour.id, nil, [colour.name ?? colour.hex, colour.hex, category.name]) }
                    }
                case .moodboard(let board):
                    for item in board.items {
                        switch item.content {
                        case .image(let a): consider(item.id, a, [item.note])
                        case .text(let s, _): consider(item.id, nil, [s, item.note])
                        case .swatch(let hex): consider(item.id, nil, [hex, item.note])
                        case .drawing: consider(item.id, nil, [item.note])
                        case .font(let f): consider(item.id, nil, [f.title, f.family, item.note])
                        }
                    }
                }
            }
        }
        return results
    }
}
