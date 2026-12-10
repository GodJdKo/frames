import SwiftUI
import FramesCore

/// The Notes area. The notes editor plugs in here: replace this body with it.
struct NotesArea: View {
    let project: Project

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "note.text").font(.system(size: 28, weight: .light))
            Text("Notes will appear here.")
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas)
    }
}
