import Foundation

/// When each frame of a storyboard is on screen.
public struct Timeline: Equatable, Sendable {
    public static let defaultDuration = 3.0
    public let durations: [Double]

    public init(_ board: Storyboard) {
        durations = board.frames.map { max($0.shot?.duration ?? Self.defaultDuration, 0.1) }
    }

    public var total: Double { durations.reduce(0, +) }

    public func start(of index: Int) -> Double { durations.prefix(max(index, 0)).reduce(0, +) }

    /// The frame showing at a time; the last frame once the end is reached.
    public func index(at time: Double) -> Int {
        var end = 0.0
        for (i, d) in durations.enumerated() {
            end += d
            if time < end - 0.0001 { return i }
        }
        return max(durations.count - 1, 0)
    }
}
