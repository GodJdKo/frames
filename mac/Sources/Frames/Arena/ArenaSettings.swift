import SwiftUI

/// The Are.na part of the Settings window.
struct ArenaSettings: View {
    private let session = ArenaSession.shared
    @State private var token = ""

    var body: some View {
        Section("Are.na") {
            if let user = session.user {
                LabeledContent("Connected as \(user.name)") {
                    Button("Disconnect") { session.disconnect() }
                }
            } else {
                SecureField("Personal access token", text: $token)
                    .onSubmit(connect)
                HStack {
                    Link("Create a token on are.na", destination: URL(string: "https://www.are.na/settings/personal-access-tokens")!)
                    Spacer()
                    if session.busy { ProgressView().controlSize(.small) }
                    Button("Connect", action: connect)
                        .disabled(session.busy)
                }
                Text("Read access is enough. The token is stored in your Mac's Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let problem = session.problem {
                Text(problem).font(.caption).foregroundStyle(.red)
            }
        }
        .task { await session.restore() }
    }

    private func connect() {
        Task {
            await session.connect(token)
            if session.user != nil { token = "" }
        }
    }
}
