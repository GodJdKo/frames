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

/// Shows the code to compare while two devices pair.
struct PairingSheet: View {
    let sync: SyncService
    let request: PairingRequest

    var body: some View {
        VStack(spacing: 14) {
            Text("Pair with \(request.name)?").font(.headline)
            Text(verbatim: "\(request.code.prefix(3)) \(request.code.suffix(3))")
                .font(.system(size: 34, weight: .medium, design: .rounded).monospacedDigit())
                .tracking(6)
            Text("Check that \(request.name) shows the same code, then pair on both devices.")
                .multilineTextAlignment(.center)
            if request.outgoing {
                Text("This device joins the library of \(request.name). The projects already here are added to it.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if sync.waitingForOther {
                Text("Waiting for \(request.name)…").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Cancel", role: .cancel) { sync.confirm(false) }
                    .keyboardShortcut(.cancelAction)
                Button("Pair") { sync.confirm(true) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(sync.waitingForOther)
            }
        }
        .padding(24)
        .frame(width: 380)
    }
}

/// Puts the pairing sheet over the window whenever a pairing is under way, and says how it ended.
struct PairingPresenter: ViewModifier {
    @Environment(LibraryStore.self) private var store

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { store.sync?.pairing != nil }, set: { if !$0 { store.sync?.confirm(false) } })) {
                if let sync = store.sync, let request = sync.pairing { PairingSheet(sync: sync, request: request) }
            }
            .onChange(of: store.sync?.lastPairing?.name) { _, _ in
                guard let ended = store.sync?.lastPairing else { return }
                store.announce(ended.paired ? String(localized: "Paired with \(ended.name)") : String(localized: "Pairing cancelled"))
            }
    }
}
