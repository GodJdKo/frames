import Foundation

public enum ShotList {
    /// A spreadsheet of every shot, as CSV.
    public static func csv(_ board: Storyboard, library: Library) -> String {
        var rows = [["Shot", "Scene", "Shot size", "Lens", "Movement", "Seconds", "Description", "Source"]]
        var scene = ""
        for (i, frame) in board.frames.enumerated() {
            scene = frame.scene ?? scene
            let shot = frame.shot ?? ShotDetails()
            rows.append(["\(i + 1)", scene, shot.size, shot.lens, shot.movement,
                         String(format: "%g", shot.duration ?? Timeline.defaultDuration), frame.note,
                         library.info(for: frame.asset).source?.absoluteString ?? ""])
        }
        return rows.map { $0.map(field).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func field(_ value: String) -> String {
        // Stops spreadsheet apps from running text that looks like a formula.
        let safe = value.first.map { "=+-@\t".contains($0) } == true ? "'" + value : value
        guard safe.contains(where: { ",\"\n\r".contains($0) }) else { return safe }
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
