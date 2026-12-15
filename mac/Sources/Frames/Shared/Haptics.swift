import AppKit

/// Taps on a Force Touch trackpad, so handling things on a board has some weight: picking up,
/// letting go, lining up with a guide, a zoom step. The trackpad plays them only while a finger
/// rests on it, which is exactly when dragging or pinching. A mouse plays nothing.
@MainActor
enum Haptics {
    static let preferenceKey = "trackpadFeedback"

    static var isOn: Bool { UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true }

    /// Picked up, or let go.
    static func grab() { play(.generic) }
    static func drop() { play(.generic) }
    /// Lined up with a guide, settled onto an angle, a target under the pointer.
    static func align() { play(.alignment) }
    /// A step crossed: a zoom stop, the end of the zoom range.
    static func step() { play(.levelChange) }

    /// Zoom levels that tick as a pinch or a ⌘-scroll goes past them.
    static let zoomStops: [CGFloat] = [0.25, 0.5, 1, 2]

    /// Ticks when a zoom from `old` to `new` crosses a stop, or reaches either end of the range.
    static func zoomed(from old: CGFloat, to new: CGFloat, range: ClosedRange<CGFloat>) {
        guard abs(new - old) > 0.0001 else { return }
        let low = min(old, new), high = max(old, new)
        // Once a stop has ticked, hovering around it stays quiet until the zoom moves well away.
        if let stop = lastStop, abs(new - stop) / stop > 0.05 { lastStop = nil }
        // Crossed or landed on a stop, never counting the one it set out from.
        let crossed = zoomStops.first { stop in
            stop > low - 0.0001 && stop < high + 0.0001 && abs(stop - old) > 0.0001 && stop != lastStop
        }
        let atEnd = (new <= range.lowerBound + 0.0001 && old > range.lowerBound + 0.0001)
            || (new >= range.upperBound - 0.0001 && old < range.upperBound - 0.0001)
        if let crossed { lastStop = crossed }
        if crossed != nil || atEnd { step() }
    }

    private static var lastStop: CGFloat?
    private static var lastPlayed = Date.distantPast

    private static func play(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard isOn else { return }
        // Two taps closer than this blur into a buzz.
        let now = Date()
        guard now.timeIntervalSince(lastPlayed) > 0.04 else { return }
        lastPlayed = now
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}
