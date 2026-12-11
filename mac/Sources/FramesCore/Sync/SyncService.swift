import Foundation
import CryptoKit
import Network
import Observation
import Automerge

/// A device this one is paired with.
public struct SyncPeer: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    /// Its lasting public key, base64.
    public var key: String
}

public struct NearbyDevice: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var paired: Bool
    public var connected: Bool
    /// Only in Bluetooth range, not on the same network: changes sync, files wait.
    public var bluetooth: Bool
}

public struct PairingRequest: Equatable, Sendable {
    public var id: String
    public var name: String
    /// The six digits to show, on the device that was asked; empty on the device that asked, whose person types them.
    public var code: String
    /// This device asked, and so joins the other device's library.
    public var outgoing: Bool
}

/// What the sync service needs from the library.
@MainActor
public protocol SyncLibrary: AnyObject {
    var syncDocument: SyncDocument? { get }
    /// Another device changed the document.
    func remoteChanged()
    /// A file, or its thumbnail, arrived from another device.
    func fileArrived(_ name: String)
    /// This device joins another device's library, bringing its own projects.
    func join(_ theirs: SyncDocument)
}

/// Finds paired devices on the local network with Bonjour, or in Bluetooth range, and keeps them in step
/// (docs/sync.md). The local network is preferred: a Bluetooth link gives way to it once both devices are on it.
/// The Windows app (engine.ts, service.ts) does the same.
@MainActor @Observable
public final class SyncService {
    public private(set) var deviceName: String
    public private(set) var nearby: [NearbyDevice] = []
    public private(set) var paired: [SyncPeer] = []
    /// A pairing to confirm: shown with its code until both people confirm or one refuses.
    public private(set) var pairing: PairingRequest?
    public private(set) var waitingForOther = false
    public private(set) var lastPairing: (name: String, paired: Bool, wrongCode: Bool)?
    /// Counts endings, so the same device pairing twice is still announced.
    public private(set) var pairingEndings = 0

    @ObservationIgnored private let identity: SyncIdentity
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private weak var library: SyncLibrary?
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var bluetooth: SyncBluetooth?
    @ObservationIgnored private var seen: [String: (name: String, endpoint: NWEndpoint)] = [:]
    @ObservationIgnored private var links: [String: Link] = [:]
    @ObservationIgnored private var pending: [ObjectIdentifier: SyncChannel] = [:]
    /// Paired devices this one is connecting to.
    @ObservationIgnored private var dialing: Set<String> = []
    @ObservationIgnored private var retry: Timer?
    @ObservationIgnored public var files: SyncFileStore?

    private final class Link {
        let channel: SyncChannel
        var state = SyncState()
        var trusted: Bool
        var confirmedHere = false
        var confirmedThere = false
        var outgoing = false
        /// The code this device shows, when the other device asked to pair.
        var code: String?
        /// Waiting for the other device's whole library, after pairing from this side.
        var joining = false
        var timer: Timer?
        /// The file being fetched from this device, and those it said it doesn't have.
        var fetching: String?
        var lacks: Set<String> = []
        /// The same for thumbnails, asked over Bluetooth while the files can't come.
        var fetchingThumbnail: String?
        var noThumbnail: Set<String> = []

        init(channel: SyncChannel, trusted: Bool) {
            self.channel = channel
            self.trusted = trusted
        }
    }

    public init(folder: URL, deviceName: String, library: SyncLibrary) {
        self.folder = folder
        self.deviceName = deviceName
        self.library = library
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        identity = Self.loadIdentity(in: folder, name: deviceName)
        paired = (try? Data(contentsOf: folder.appendingPathComponent("peers.json")))
            .flatMap { try? JSONDecoder().decode([SyncPeer].self, from: $0) } ?? []
    }

    public var deviceID: String { identity.id }

    // MARK: Network

    public func start() {
        guard listener == nil, let listener = try? NWListener(using: .tcp) else { return }
        listener.service = NWListener.Service(name: identity.id, type: SyncProtocol.serviceType,
                                              txtRecord: NWTXTRecord(["id": identity.id, "name": identity.name, "v": "1"]))
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.open(NetworkTransport(connection), pairing: false) }
        }
        listener.start(queue: .main)
        self.listener = listener

        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: SyncProtocol.serviceType, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.found(results) }
        }
        browser.start(queue: .main)
        self.browser = browser

        let bluetooth = SyncBluetooth(id: identity.id, name: identity.name)
        bluetooth.onChange = { [weak self] in
            self?.reconnect()
            self?.publish()
        }
        bluetooth.onIncoming = { [weak self] transport in self?.open(transport, pairing: false) }
        bluetooth.start()
        self.bluetooth = bluetooth
        // Bonjour doesn't always tell when a device's connection drops and it comes back: try again now and then.
        retry = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.bluetooth?.prune(keep: Set(self.links.keys))
                self.reconnect()
            }
        }
    }

    public func stop() {
        listener?.cancel()
        browser?.cancel()
        bluetooth?.stop()
        bluetooth = nil
        retry?.invalidate()
        listener = nil
        browser = nil
        retry = nil
        for channel in pending.values { channel.close() }
        for link in links.values { link.channel.close() }
        links = [:]
    }

    private func found(_ results: Set<NWBrowser.Result>) {
        seen = [:]
        for result in results {
            guard case .bonjour(let txt) = result.metadata, let id = txt["id"], id != identity.id else { continue }
            seen[id] = (txt["name"] ?? id, result.endpoint)
        }
        reconnect()
        publish()
    }

    /// Connects to paired devices in sight that aren't connected.
    private func reconnect() {
        // Of two paired devices, the one with the smaller id makes the connection, so they never cross.
        // On the same network, over the network (replacing a Bluetooth link); otherwise over Bluetooth.
        let ids = Set(seen.keys).union(bluetooth.map { Array($0.seen.keys) } ?? [])
        for id in ids where isPaired(id) && identity.id < id && !dialing.contains(id) {
            let link = links[id]
            if let device = seen[id] {
                guard link == nil || (link?.channel.carriesFiles == false && link?.joining == false) else { continue }
                dialing.insert(id)
                open(NetworkTransport(NWConnection(to: device.endpoint, using: .tcp)), pairing: false, dialing: id)
            } else if link == nil, let transport = bluetooth?.connect(id) {
                dialing.insert(id)
                open(transport, pairing: false, dialing: id)
            }
        }
    }

    private func isPaired(_ id: String) -> Bool { paired.contains { $0.id == id } }

    private func publish() {
        let connected = Set(links.filter { $0.value.trusted }.keys)
        var names = (bluetooth?.seen ?? [:]).mapValues(\.name)
        for (id, device) in seen { names[id] = device.name }
        nearby = names.map { NearbyDevice(id: $0.key, name: $0.value, paired: isPaired($0.key), connected: connected.contains($0.key),
                                          bluetooth: seen[$0.key] == nil) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func isConnected(_ id: String) -> Bool { links[id]?.trusted == true }

    // MARK: What the person does

    /// Asks a device nearby to pair.
    public func pair(_ id: String) {
        guard links[id] == nil else { return }
        if let endpoint = seen[id]?.endpoint {
            open(NetworkTransport(NWConnection(to: endpoint, using: .tcp)), pairing: true)
        } else if let transport = bluetooth?.connect(id) {
            open(transport, pairing: true)
        }
    }

    /// On the device that asked to pair: the code the person typed, or nil to cancel.
    /// On the other device, only cancelling does anything: it pairs once the right code is typed over there.
    public func confirm(code: String?) {
        guard let request = pairing, let link = links[request.id], !link.trusted else { pairing = nil; return }
        guard let code, link.outgoing else { return endPairing(request.id, link) }
        guard !link.confirmedHere else { return }
        link.confirmedHere = true
        waitingForOther = true
        let digits = code.filter(\.isNumber)
        link.channel.control(["type": "paired", "proof": SyncProtocol.pairingProof(code: digits, binding: link.channel.code)])
    }

    public func forget(_ id: String) {
        paired.removeAll { $0.id == id }
        savePeers()
        links[id]?.channel.close()
        publish()
    }

    /// Asks connected devices for the files this one lacks, one file per device at a time: whole files over
    /// the local network, thumbnails over Bluetooth.
    public func fetchFiles() {
        guard let files else { return }
        let all = files.wanted()
        fetchThumbnails(all, files)
        let busy = Set(links.values.compactMap(\.fetching))
        var wanted = all.filter { !busy.contains($0) }
        for link in links.values where link.trusted && !link.joining && link.fetching == nil && link.channel.carriesFiles {
            guard let i = wanted.firstIndex(where: { !link.lacks.contains($0) }) else { continue }
            let name = wanted.remove(at: i)
            link.fetching = name
            link.channel.control(["type": "want", "name": name, "offset": files.received(name)])
        }
    }

    private func fetchThumbnails(_ wanted: [String], _ files: SyncFileStore) {
        var busy = Set(links.values.compactMap(\.fetchingThumbnail))
        let wanted = wanted.filter { !files.hasThumbnail($0) }
        for link in links.values where link.trusted && !link.joining && link.fetchingThumbnail == nil && !link.channel.carriesFiles {
            guard let name = wanted.first(where: { !busy.contains($0) && !link.noThumbnail.contains($0) }) else { continue }
            busy.insert(name)
            link.fetchingThumbnail = name
            link.channel.control(["type": "want-thumbnail", "name": name])
        }
    }

    /// This device changed the document: tell everyone connected.
    public func localChange() {
        for link in links.values where link.trusted && !link.joining { sendSync(link) }
    }

    // MARK: Connections

    private func open(_ transport: SyncTransport, pairing: Bool, dialing id: String? = nil) {
        let channel = SyncChannel(transport: transport, identity: identity)
        let key = ObjectIdentifier(channel)
        pending[key] = channel
        channel.onClose = { [weak self] in
            self?.pending[key] = nil
            if let id { self?.dialing.remove(id) }
        }
        channel.onReady = { [weak self, weak channel] in
            guard let self, let channel else { return }
            self.pending[key] = nil
            if let id { self.dialing.remove(id) }
            self.accept(channel, pairing: pairing)
        }
        channel.start()
        // A connection that never gets through the hellos is closed.
        Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { [weak channel] _ in
            MainActor.assumeIsolated { if let channel, !channel.isReady { channel.close() } }
        }
    }

    private func accept(_ channel: SyncChannel, pairing: Bool) {
        let id = channel.peerID
        let known = paired.first { $0.id == id }
        if known != nil && known?.key != channel.peerKey.base64EncodedString() { return channel.close() }
        if let existing = links[id] {
            // Only a network connection replacing a Bluetooth one, once both devices are on the same network.
            guard known != nil, existing.trusted, !existing.joining, channel.carriesFiles, !existing.channel.carriesFiles
            else { return channel.close() }
            links[id] = nil
            existing.channel.close()
        }
        let link = Link(channel: channel, trusted: known != nil)
        links[id] = link
        channel.onClose = { [weak self, weak link] in
            guard let self, let link, self.links[id] === link else { return }
            self.links[id] = nil
            if !link.trusted { self.pairingEnded(id, paired: false) }
            self.publish()
        }
        channel.onMessage = { [weak self, weak link] kind, body in
            guard let self, let link else { return }
            do { try self.receive(id, link, kind, body) } catch { link.channel.close() }
        }
        if link.trusted {
            publish()
            sendSync(link)
            fetchFiles()
        } else {
            // Someone this device doesn't know: they may only pair, and only with the person's say-so.
            link.outgoing = pairing
            if !pairing { link.code = SyncProtocol.pairingCode() }
            link.timer = Timer.scheduledTimer(withTimeInterval: 180, repeats: false) { [weak self, weak link] _ in
                MainActor.assumeIsolated { if let self, let link { self.endPairing(id, link) } }
            }
            self.pairing = PairingRequest(id: id, name: channel.peerName, code: link.code ?? "", outgoing: pairing)
            waitingForOther = false
        }
    }

    private func receive(_ id: String, _ link: Link, _ kind: SyncChannel.Kind, _ body: Data) throws {
        guard let document = library?.syncDocument else { return }
        switch kind {
        case .control:
            let message = try JSONSerialization.jsonObject(with: body) as? [String: Any] ?? [:]
            let type = message["type"] as? String, name = message["name"] as? String ?? ""
            if type == "want", link.trusted, let offset = message["offset"] as? Int {
                if link.channel.carriesFiles, let part = files?.read(name, offset: offset, length: SyncAssets.part) {
                    link.channel.send(.file, SyncChannel.filePart(name: name, offset: offset, total: part.total, data: part.data))
                } else {
                    link.channel.control(["type": "missing", "name": name])
                }
            } else if type == "want-thumbnail", link.trusted {
                Task { [weak self, weak link] in
                    let data = await self?.files?.thumbnail(name) ?? Data()
                    link?.channel.send(.thumbnail, SyncChannel.filePart(name: name, offset: 0, total: data.count, data: data))
                }
            } else if type == "missing", link.fetching == name {
                link.lacks.insert(name)
                link.fetching = nil
                fetchFiles()
            } else if type == "paired", !link.trusted {
                if !link.outgoing {
                    // Asked to pair: only the code shown here, typed over there, lets the other device in. One try.
                    guard let code = link.code,
                          SyncProtocol.proofMatches(message["proof"] as? String, code: code, binding: link.channel.code) else {
                        link.channel.control(["type": "wrong-code"])
                        return endPairing(id, link, wrongCode: true)
                    }
                    link.confirmedHere = true
                    link.channel.control(["type": "paired"])
                } else if !link.confirmedHere {
                    return
                }
                link.confirmedThere = true
                maybePaired(id, link)
            } else if type == "wrong-code", !link.trusted {
                endPairing(id, link, wrongCode: true)
            } else if type == "send-document", link.trusted {
                link.state = SyncState()
                link.channel.send(.document, document.save())
            }
        case .document:
            guard link.trusted, link.joining else { return }
            link.joining = false
            library?.join(try SyncDocument(data: body))
            link.state = SyncState()
            sendSync(link)
            localChange()
            fetchFiles()
        case .file:
            guard link.trusted else { throw SyncChannel.Failure.badFrame }
            let part = try SyncChannel.readFilePart(body)
            guard let files, part.name == link.fetching else { return }
            switch files.write(part.name, offset: part.offset, total: part.total, data: part.data) {
            case .more:
                link.channel.control(["type": "want", "name": part.name, "offset": part.offset + part.data.count])
                return
            case .done:
                link.fetching = nil
                library?.fileArrived(part.name)
            case .bad:
                link.fetching = nil
                link.lacks.insert(part.name)
            }
            fetchFiles()
        case .thumbnail:
            guard link.trusted else { throw SyncChannel.Failure.badFrame }
            let part = try SyncChannel.readFilePart(body)
            guard part.name == link.fetchingThumbnail else { return }
            link.fetchingThumbnail = nil
            if part.data.isEmpty || part.data.count > SyncAssets.thumbnailLimit || files?.saveThumbnail(part.name, part.data) != true {
                link.noThumbnail.insert(part.name)
            } else {
                library?.fileArrived(part.name)
            }
            fetchFiles()
        case .sync:
            guard link.trusted else { throw SyncChannel.Failure.badFrame }
            guard !link.joining else { return }
            let before = document.document.heads()
            try document.document.receiveSyncMessage(state: link.state, message: body)
            let changed = document.document.heads() != before
            if changed { library?.remoteChanged() }
            sendSync(link)
            if changed { fetchFiles() }
            if changed { for other in links.values where other !== link && other.trusted && !other.joining { sendSync(other) } }
        }
    }

    private func sendSync(_ link: Link) {
        guard let document = library?.syncDocument,
              let message = document.document.generateSyncMessage(state: link.state) else { return }
        link.channel.send(.sync, message)
    }

    // MARK: Pairing

    private func maybePaired(_ id: String, _ link: Link) {
        guard link.confirmedHere, link.confirmedThere, !link.trusted else { return }
        link.timer?.invalidate()
        link.trusted = true
        paired.removeAll { $0.id == id }
        paired.append(SyncPeer(id: id, name: link.channel.peerName, key: link.channel.peerKey.base64EncodedString()))
        savePeers()
        pairingEnded(id, paired: true)
        publish()
        fetchFiles()
        // The device that asked joins the other's library; the other just starts syncing.
        if link.outgoing {
            link.joining = true
            link.channel.control(["type": "send-document"])
        }
    }

    private func endPairing(_ id: String, _ link: Link, wrongCode: Bool = false) {
        link.timer?.invalidate()
        if links[id] === link { links[id] = nil }
        pairingEnded(id, paired: false, wrongCode: wrongCode)
        // Closed a moment later, so the last message (wrong-code) goes out first.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 50_000_000)
            link.channel.close()
        }
    }

    private func pairingEnded(_ id: String, paired: Bool, wrongCode: Bool = false) {
        guard pairing?.id == id else { return }
        lastPairing = (pairing?.name ?? "", paired, wrongCode)
        pairingEndings += 1
        pairing = nil
        waitingForOther = false
    }

    // MARK: Files

    private func savePeers() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(paired).write(to: folder.appendingPathComponent("peers.json"), options: .atomic)
    }

    /// The device key is kept in the data folder, readable only by this user. A separate data folder
    /// (as dev.sh uses) is a separate device.
    private static func loadIdentity(in folder: URL, name: String) -> SyncIdentity {
        let file = folder.appendingPathComponent("device-key.bin")
        if let data = try? Data(contentsOf: file), let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data) {
            return SyncIdentity(key: key, name: name)
        }
        let identity = SyncIdentity(name: name)
        try? identity.key.rawRepresentation.write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return identity
    }
}
