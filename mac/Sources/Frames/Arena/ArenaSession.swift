import SwiftUI
import Security
import FramesCore

/// The signed-in state, shared by Settings and the browser panel.
@MainActor @Observable
final class ArenaSession {
    static let shared = ArenaSession()

    private(set) var user: ArenaUser?
    private(set) var busy = false
    var problem: String?
    @ObservationIgnored private var token: String?
    @ObservationIgnored private var restored = false

    var client: ArenaClient { ArenaClient(token: token) }

    /// Reads the saved token the first time Are.na is actually used.
    func restore() async {
        // A separate data folder means a test run: leave the real Keychain alone.
        guard !restored, ProcessInfo.processInfo.environment["FRAMES_DATA_DIR"] == nil else { return }
        restored = true
        // macOS may stop to ask permission, so don't read on the main thread.
        busy = true
        let saved = await Task.detached { TokenKeychain.read() }.value
        busy = false
        if let saved { await signIn(saved, save: false) }
    }

    func connect(_ entered: String) async {
        let trimmed = entered.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await signIn(trimmed, save: true)
    }

    func disconnect() {
        TokenKeychain.delete()
        token = nil
        user = nil
        problem = nil
    }

    private func signIn(_ candidate: String, save: Bool) async {
        busy = true
        defer { busy = false }
        do {
            let me = try await ArenaClient(token: candidate).me()
            if save && !TokenKeychain.write(candidate) {
                problem = String(localized: "Connected, but the token couldn't be saved to your Keychain.")
            } else {
                problem = nil
            }
            token = candidate
            user = me
        } catch {
            problem = error.localizedDescription
            // A saved token that failed (offline, say) can be retried later.
            if !save { restored = false }
        }
    }
}

private enum TokenKeychain {
    private static var query: [CFString: Any] { [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "local.frames.app.arena",
        kSecAttrAccount: "personal-access-token",
    ] }

    static func read() -> String? {
        var request = query
        request[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ token: String) -> Bool {
        delete()
        var item = query
        item[kSecValueData] = Data(token.utf8)
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func delete() { SecItemDelete(query as CFDictionary) }
}
