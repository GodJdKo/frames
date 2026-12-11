import Foundation
import CryptoKit
import Network

/// An encrypted connection between two Frames devices (docs/sync.md, "Talking to another device").
/// The Windows app (channel.ts) speaks exactly the same protocol.
public enum SyncProtocol {
    public static let name = "frames-sync-1"
    public static let serviceType = "_frames-sync._tcp"

    /// A short, stable id for a public key: the first 16 bytes of its SHA-256, in hex.
    public static func deviceID(_ publicKey: Data) -> String {
        SHA256.hash(data: publicKey).prefix(16).map { String(format: "%02X", $0) }.joined()
    }

    /// A code to show for pairing: six random digits, never sent; the other device's person types it.
    public static func pairingCode() -> String { String(format: "%06u", UInt32.random(in: 0..<1_000_000)) }

    /// Proof that the code was typed, tied to this connection (`binding`, its session code), so it can't be replayed.
    public static func pairingProof(code: String, binding: String) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data("\(name) pair \(binding)".utf8), using: SymmetricKey(data: Data(code.utf8)))
        return mac.map { String(format: "%02x", $0) }.joined()
    }

    public static func proofMatches(_ proof: String?, code: String, binding: String) -> Bool {
        guard let proof else { return false }
        let want = Array(pairingProof(code: code, binding: binding).utf8), got = Array(proof.utf8)
        guard want.count == got.count else { return false }
        return zip(want, got).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    public struct Keys {
        public var send: SymmetricKey
        public var receive: SymmetricKey
        /// The six digits both screens show when pairing: equal on both only if nobody sits in between.
        public var code: String
    }

    /// Keys for this connection from both fresh keys. The side whose fresh key sorts first sends with the first half.
    public static func keys(mine: Curve25519.KeyAgreement.PrivateKey, theirs: Data) throws -> Keys {
        let myPublic = mine.publicKey.rawRepresentation
        let shared = try mine.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: theirs))
        let first = myPublic.lexicographicallyPrecedes(theirs)
        let salt = first ? myPublic + theirs : theirs + myPublic
        let both = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt, sharedInfo: Data("\(name) keys".utf8), outputByteCount: 64)
            .withUnsafeBytes { Data($0) }
        let pin = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: salt, sharedInfo: Data("\(name) code".utf8), outputByteCount: 4)
            .withUnsafeBytes { Data($0) }.reduce(UInt32(0)) { $0 << 8 | UInt32($1) } % 1_000_000
        let low = SymmetricKey(data: both.prefix(32)), high = SymmetricKey(data: both.suffix(32))
        return Keys(send: first ? low : high, receive: first ? high : low, code: String(format: "%06u", pin))
    }
}

/// This device's lasting key. Its public half identifies it to the devices it is paired with.
public struct SyncIdentity {
    public let key: Curve25519.Signing.PrivateKey
    public let name: String
    public var publicKey: Data { key.publicKey.rawRepresentation }
    public var id: String { SyncProtocol.deviceID(publicKey) }

    public init(key: Curve25519.Signing.PrivateKey = .init(), name: String) {
        self.key = key
        self.name = name
    }
}

/// The first frame each side sends, in clear: who it is, and a fresh key for this connection only.
struct Hello: Codable {
    var `protocol`: String
    var id: String
    var name: String
    var key: String
    var ephemeral: String
    var signature: String
}

/// ChaCha20-Poly1305, with a counter for nonce: 4 zero bytes, then the frame number, big-endian.
struct Sealer {
    let key: SymmetricKey
    private var count: UInt64 = 0

    init(key: SymmetricKey) { self.key = key }

    private mutating func nonce() throws -> ChaChaPoly.Nonce {
        var bytes = Data(count: 4)
        withUnsafeBytes(of: count.bigEndian) { bytes.append(contentsOf: $0) }
        count += 1
        return try ChaChaPoly.Nonce(data: bytes)
    }

    mutating func seal(_ plain: Data) throws -> Data {
        let box = try ChaChaPoly.seal(plain, using: key, nonce: nonce())
        return box.ciphertext + box.tag
    }

    mutating func open(_ sealed: Data) throws -> Data {
        guard sealed.count >= 16 else { throw SyncChannel.Failure.badFrame }
        let box = try ChaChaPoly.SealedBox(nonce: nonce(), ciphertext: sealed.dropLast(16), tag: sealed.suffix(16))
        return try ChaChaPoly.open(box, using: key)
    }
}

/// Carries the bytes of a channel: a TCP connection on the local network, or Bluetooth (SyncBluetooth).
@MainActor
public protocol SyncTransport: AnyObject {
    /// Whole files travel only over the local network; Bluetooth carries changes and thumbnails.
    var carriesFiles: Bool { get }
    var onOpen: () -> Void { get set }
    var onData: (Data) -> Void { get set }
    var onClose: () -> Void { get set }
    func start()
    func send(_ data: Data)
    /// Closes the transport; onClose is called once, whichever side closed.
    func cancel()
}

/// A TCP connection on the local network.
@MainActor
final class NetworkTransport: SyncTransport {
    let carriesFiles = true
    var onOpen: () -> Void = {}
    var onData: (Data) -> Void = { _ in }
    var onClose: () -> Void = {}
    private let connection: NWConnection
    private var closed = false

    init(_ connection: NWConnection) { self.connection = connection }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .ready: self?.onOpen()
                case .failed, .cancelled, .waiting: self?.cancel()
                default: break
                }
            }
        }
        connection.start(queue: .main)
        receive()
    }

    func send(_ data: Data) {
        guard !closed else { return }
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    func cancel() {
        guard !closed else { return }
        closed = true
        connection.cancel()
        onClose()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { [weak self] data, _, done, error in
            MainActor.assumeIsolated {
                guard let self, !self.closed else { return }
                if let data, !data.isEmpty { self.onData(data) }
                if self.closed { return }
                if done || error != nil { return self.cancel() }
                self.receive()
            }
        }
    }
}

/// A connection to another device. Calls back on the main queue.
@MainActor
public final class SyncChannel {
    enum Failure: Error { case badFrame, badHello, closed }

    /// What a sealed frame carries: its first byte says what the rest is.
    public enum Kind: UInt8 { case sync = 1, control = 2, document = 3, file = 4, thumbnail = 5 }

    public private(set) var peerID = ""
    public private(set) var peerName = ""
    public private(set) var peerKey = Data()
    public private(set) var code = ""
    public private(set) var isReady = false

    /// Set once both hellos are checked.
    var onReady: () -> Void = {}
    var onMessage: (Kind, Data) -> Void = { _, _ in }
    var onClose: () -> Void = {}

    let transport: SyncTransport
    private let identity: SyncIdentity
    private let ephemeral = Curve25519.KeyAgreement.PrivateKey()
    private var buffer = Data()
    private var out: Sealer?
    private var `in`: Sealer?
    private var closed = false
    private static let limit = 64 * 1024 * 1024

    /// Whole files may be sent on this channel (local network only).
    public var carriesFiles: Bool { transport.carriesFiles }

    init(transport: SyncTransport, identity: SyncIdentity) {
        self.transport = transport
        self.identity = identity
    }

    func start() {
        transport.onOpen = { [weak self] in self?.sendHello() }
        transport.onData = { [weak self] data in
            guard let self, !self.closed else { return }
            self.buffer.append(data)
            do { try self.readFrames() } catch { self.close() }
        }
        transport.onClose = { [weak self] in self?.close() }
        transport.start()
    }

    public func close() {
        guard !closed else { return }
        closed = true
        transport.cancel()
        onClose()
    }

    func send(_ kind: Kind, _ body: Data) {
        guard !closed, var sealer = out else { return }
        do {
            let sealed = try sealer.seal(Data([kind.rawValue]) + body)
            out = sealer
            write(sealed)
        } catch { close() }
    }

    func control(_ message: [String: Any]) {
        send(.control, (try? JSONSerialization.data(withJSONObject: message)) ?? Data())
    }

    /// A piece of a file: a 2-byte length, a JSON header `{ name, offset, total }`, then the bytes.
    static func filePart(name: String, offset: Int, total: Int, data: Data) -> Data {
        let head = (try? JSONSerialization.data(withJSONObject: ["name": name, "offset": offset, "total": total])) ?? Data()
        return Data([UInt8(head.count >> 8), UInt8(head.count & 0xFF)]) + head + data
    }

    static func readFilePart(_ body: Data) throws -> (name: String, offset: Int, total: Int, data: Data) {
        let bytes = [UInt8](body.prefix(2))
        guard bytes.count == 2 else { throw Failure.badFrame }
        let size = Int(bytes[0]) << 8 | Int(bytes[1])
        guard body.count >= 2 + size,
              let head = try JSONSerialization.jsonObject(with: body.dropFirst(2).prefix(size)) as? [String: Any],
              let name = head["name"] as? String, let offset = head["offset"] as? Int, let total = head["total"] as? Int
        else { throw Failure.badFrame }
        return (name, offset, total, Data(body.dropFirst(2 + size)))
    }

    // MARK: Frames

    private func write(_ payload: Data) {
        var head = Data(count: 0)
        withUnsafeBytes(of: UInt32(payload.count).bigEndian) { head.append(contentsOf: $0) }
        transport.send(head + payload)
    }

    private func readFrames() throws {
        while buffer.count >= 4, !closed {
            let length = buffer.prefix(4).reduce(0) { $0 << 8 | Int($1) }
            guard length <= Self.limit else { throw Failure.badFrame }
            guard buffer.count >= 4 + length else { return }
            let frame = Data(buffer.dropFirst(4).prefix(length))
            buffer = Data(buffer.dropFirst(4 + length))
            try handle(frame)
        }
    }

    private func handle(_ frame: Data) throws {
        guard var opener = `in` else { return try readHello(frame) }
        let plain = try opener.open(frame)
        `in` = opener
        guard let first = plain.first, let kind = Kind(rawValue: first) else { throw Failure.badFrame }
        onMessage(kind, Data(plain.dropFirst()))
    }

    // MARK: Handshake

    private func sendHello() {
        let fresh = ephemeral.publicKey.rawRepresentation
        guard let signature = try? identity.key.signature(for: Data(SyncProtocol.name.utf8) + fresh) else { return close() }
        let hello = Hello(protocol: SyncProtocol.name, id: identity.id, name: identity.name,
                          key: identity.publicKey.base64EncodedString(), ephemeral: fresh.base64EncodedString(),
                          signature: signature.base64EncodedString())
        guard let data = try? JSONEncoder().encode(hello) else { return close() }
        write(data)
    }

    /// The other side's fresh key must be signed by the lasting key it names.
    private func readHello(_ frame: Data) throws {
        let hello = try JSONDecoder().decode(Hello.self, from: frame)
        guard hello.protocol == SyncProtocol.name,
              let key = Data(base64Encoded: hello.key), let fresh = Data(base64Encoded: hello.ephemeral),
              let signature = Data(base64Encoded: hello.signature),
              key.count == 32, fresh.count == 32, SyncProtocol.deviceID(key) == hello.id, hello.id != identity.id,
              try Curve25519.Signing.PublicKey(rawRepresentation: key).isValidSignature(signature, for: Data(SyncProtocol.name.utf8) + fresh)
        else { throw Failure.badHello }
        let keys = try SyncProtocol.keys(mine: ephemeral, theirs: fresh)
        out = Sealer(key: keys.send)
        `in` = Sealer(key: keys.receive)
        peerID = hello.id
        peerName = hello.name
        peerKey = key
        code = keys.code
        isReady = true
        onReady()
    }
}
