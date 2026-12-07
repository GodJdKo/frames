import SwiftUI

/// In-place renaming: Return or clicking away commits, Escape cancels.
struct RenameField: View {
    let initial: String
    let onFinish: (String?) -> Void

    @State private var draft = ""
    @State private var finished = false
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: $draft)
            .textFieldStyle(.plain)
            .focused($focused)
            .onAppear {
                draft = initial
                DispatchQueue.main.async { focused = true }
            }
            .onSubmit { finish(draft) }
            .onExitCommand { finish(nil) }
            .onChange(of: focused) { was, now in if was && !now { finish(draft) } }
            .onDisappear { finish(draft) }
    }

    private func finish(_ value: String?) {
        guard !finished else { return }
        finished = true
        onFinish(value)
    }
}
