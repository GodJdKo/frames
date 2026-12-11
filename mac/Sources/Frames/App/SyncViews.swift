import SwiftUI
import FramesCore

/// Settings section for syncing with the person's other devices (docs/sync.md).
struct SyncSettings: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        if let sync = store.sync {
            Section("Sync with your devices") {
                ForEach(sync.paired) { peer in
                    LabeledContent {
                        Button("Remove") { sync.forget(peer.id) }
                    } label: {
                        Text(peer.name)
                        if !sync.isConnected(peer.id) {
                            Text("Not nearby")
                        } else if sync.nearby.first(where: { $0.id == peer.id })?.bluetooth == true {
                            Text("Connected over Bluetooth")
                        } else {
                            Text("Connected")
                        }
                    }
                }
                ForEach(sync.nearby.filter { !$0.paired }) { device in
                    LabeledContent(device.name) {
                        Button("Pair") { sync.pair(device.id) }
                    }
                }
                if sync.paired.isEmpty && !sync.nearby.contains(where: { !$0.paired }) {
                    Text("Open Frames on another device nearby to pair it.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("This device is \(sync.deviceName). Paired devices nearby keep the same library, with no account and no internet.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// While two devices pair: the device that was asked shows a code, and the person types it on the device that asked.
struct PairingSheet: View {
    let sync: SyncService
    let request: PairingRequest
    @State private var typed = ""
    @FocusState private var focused: Bool

    private var digits: String { String(typed.filter(\.isNumber).prefix(6)) }

    var body: some View {
        VStack(spacing: 14) {
            Text("Pair with \(request.name)?").font(.headline)
            if request.outgoing {
                Text("Type the code shown on \(request.name).")
                    .multilineTextAlignment(.center)
                TextField("000 000", text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 28, weight: .medium, design: .rounded).monospacedDigit())
                    .multilineTextAlignment(.center)
                    .frame(width: 180)
                    .focused($focused)
                    .disabled(sync.waitingForOther)
                    .onSubmit(send)
                    .accessibilityLabel("Pairing code")
                    .onAppear { focused = true }
                Text("This device joins the library of \(request.name). The projects already here are added to it.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                if sync.waitingForOther {
                    Text("Waiting for \(request.name)…").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text(verbatim: "\(request.code.prefix(3)) \(request.code.suffix(3))")
                    .font(.system(size: 34, weight: .medium, design: .rounded).monospacedDigit())
                    .tracking(6)
                Text("Type this code on \(request.name) to pair. Never share it with anyone else.")
                    .multilineTextAlignment(.center)
            }
            HStack {
                Button("Cancel", role: .cancel) { sync.confirm(code: nil) }
                    .keyboardShortcut(.cancelAction)
                if request.outgoing {
                    Button("Pair", action: send)
                        .keyboardShortcut(.defaultAction)
                        .disabled(sync.waitingForOther || digits.count != 6)
                }
            }
        }
        .padding(24)
        .frame(width: 380)
    }

    private func send() {
        guard digits.count == 6, !sync.waitingForOther else { return }
        sync.confirm(code: digits)
    }
}

/// Puts the pairing sheet over the window whenever a pairing is under way, and says how it ended.
struct PairingPresenter: ViewModifier {
    @Environment(LibraryStore.self) private var store

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { store.sync?.pairing != nil }, set: { if !$0 { store.sync?.confirm(code: nil) } })) {
                if let sync = store.sync, let request = sync.pairing { PairingSheet(sync: sync, request: request) }
            }
            .onChange(of: store.sync?.pairingEndings) { _, _ in
                guard let ended = store.sync?.lastPairing else { return }
                store.announce(ended.paired ? String(localized: "Paired with \(ended.name)")
                               : ended.wrongCode ? String(localized: "Wrong code. Pair again to get a new one.") : String(localized: "Pairing cancelled"))
            }
    }
}
