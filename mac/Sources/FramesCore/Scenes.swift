import CoreGraphics
import Foundation

/// A run of frames, started by a frame that carries a scene title.
public struct SceneRange: Equatable, Sendable {
    public var title: String?
    public var frames: Range<Int>
    public var duration: Double
}

extension Storyboard {
    public var scenes: [SceneRange] {
        guard !frames.isEmpty else { return [] }
        let starts = [0] + frames.indices.dropFirst().filter { frames[$0].scene != nil }
        let timeline = Timeline(self)
        return starts.enumerated().map { n, start in
            let end = n + 1 < starts.count ? starts[n + 1] : frames.count
            return SceneRange(title: frames[start].scene, frames: start..<end,
                              duration: timeline.durations[start..<end].reduce(0, +))
        }
    }
}

/// The storyboard grid with a heading row wherever a scene begins.
public struct BoardLayout: Equatable {
    public let grid: GridMetrics
    public static let headerHeight: CGFloat = 36
    /// Frame positions, followed by the position of the slot after the last frame.
    private let origins: [CGPoint]
    /// Heading positions, keyed by the index of the scene's first frame.
    public let headers: [Int: CGFloat]
    public let contentHeight: CGFloat

    public init(grid: GridMetrics, board: Storyboard) {
        self.grid = grid
        var origins: [CGPoint] = [], headers: [Int: CGFloat] = [:]
        var column = 0
        var y: CGFloat = 0
        for index in 0...board.frames.count {
            let titled = index < board.frames.count && board.frames[index].scene != nil
            if titled && column > 0 {
                column = 0
                y += grid.cellHeight + grid.rowSpacing
            }
            if titled {
                headers[index] = y
                y += Self.headerHeight
            }
            origins.append(CGPoint(x: CGFloat(column) * (grid.cellWidth + grid.spacing), y: y))
            column += 1
            if column == grid.columns && index < board.frames.count {
                column = 0
                y += grid.cellHeight + grid.rowSpacing
            }
        }
        self.origins = origins
        self.headers = headers
        contentHeight = origins.last!.y + grid.cellHeight
    }

    private var count: Int { origins.count - 1 }

    public func origin(of index: Int) -> CGPoint { origins[min(max(index, 0), count)] }

    /// The frame whose cell is nearest to a point.
    public func slot(at point: CGPoint) -> Int {
        guard count > 0 else { return 0 }
        func distance(_ i: Int) -> CGFloat {
            let dx = origins[i].x + grid.cellWidth / 2 - point.x, dy = origins[i].y + grid.cellHeight / 2 - point.y
            return dx * dx + dy * dy * 4
        }
        return (0..<count).min { distance($0) < distance($1) }!
    }

    public func insertionIndex(at point: CGPoint) -> Int {
        guard count > 0 else { return 0 }
        if let last = origins.last, point.y > last.y + grid.cellHeight || (point.y >= last.y && point.x > last.x) { return count }
        let i = slot(at: point)
        return point.x > origins[i].x + grid.cellWidth / 2 ? i + 1 : i
    }

    public func frameIndex(at point: CGPoint) -> Int? {
        (0..<count).first { CGRect(origin: origins[$0], size: CGSize(width: grid.cellWidth, height: grid.cellHeight)).contains(point) }
    }
}
