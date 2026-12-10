import Foundation
import CoreBluetooth

/// Finds Frames devices nearby over Bluetooth LE and carries channels between them when they share no
/// network (docs/sync.md, "Bluetooth"). Each device both advertises the Frames service (peripheral) and
/// looks for it (central). The service has three characteristics:
/// - info (read): `{"id", "name", "v"}`, so a device knows who it found;
/// - inbox (write without response): the central's bytes to the peripheral;
/// - outbox (notify): the peripheral's bytes to the central.
/// Both carry the same byte stream as TCP, cut to the link's size. Files don't go this way, only changes
/// and thumbnails. The Windows app will do the same (phase 5).
@MainActor
public final class SyncBluetooth: NSObject {
    public static let service = CBUUID(string: "8753ACC5-1B7E-483C-836A-58DF5760DABA")
    static let info = CBUUID(string: "8B887727-DE1A-4766-9163-3CB301BE1D7D")
    static let inbox = CBUUID(string: "AB58E943-C072-4010-94F3-2612ECBBC8A2")
    static let outbox = CBUUID(string: "4A3051B6-3637-4A48-83F9-25918AB453CA")

    public struct Device {
        public var name: String
        var peripheral: CBPeripheral
        var time: Date
    }

    /// Frames devices in Bluetooth range, by device id.
    public private(set) var seen: [String: Device] = [:]
    /// Called when `seen` changes.
    var onChange: () -> Void = {}
    /// Another device connected to this one.
    var onIncoming: (SyncTransport) -> Void = { _ in }

    private let id: String
    private let name: String
    private var central: CBCentralManager?
    private var manager: CBPeripheralManager?
    private var outboxCharacteristic: CBMutableCharacteristic?
    /// Which device each peripheral is (peripheral ids change when the device's address does).
    private var known: [UUID: (id: String, name: String)] = [:]
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var probing: Set<UUID> = []
    /// When each peripheral was last asked who it is, so one that doesn't answer isn't asked constantly.
    private var probed: [UUID: Date] = [:]
    /// Channels this device opened, by peripheral; and those opened to it, by central.
    private var outgoing: [UUID: BluetoothTransport] = [:]
    private var incoming: [UUID: BluetoothTransport] = [:]

    init(id: String, name: String) {
        self.id = id
        self.name = name
        super.init()
    }

    func start() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main)
        manager = CBPeripheralManager(delegate: self, queue: .main)
    }

    func stop() {
        for transport in Array(outgoing.values) + Array(incoming.values) { transport.cancel() }
        central?.stopScan()
        manager?.stopAdvertising()
        manager?.removeAllServices()
        central = nil
        manager = nil
        seen = [:]
    }

    /// Forgets devices not heard from for a while, except those in `keep` (connected: they may stop advertising).
    func prune(keep: Set<String>) {
        let before = seen.count
        seen = seen.filter { keep.contains($0.key) || $0.value.time.timeIntervalSinceNow > -30 }
        if seen.count != before { onChange() }
    }

    /// Opens a channel to a device in range.
    func connect(_ device: String) -> SyncTransport? {
        guard let central, let peripheral = seen[device]?.peripheral, outgoing[peripheral.identifier] == nil else { return nil }
        let transport = BluetoothTransport()
        transport.write = { [weak peripheral] chunk in
            guard let peripheral, peripheral.canSendWriteWithoutResponse,
                  let inbox = Self.characteristic(Self.inbox, of: peripheral) else { return false }
            peripheral.writeValue(chunk, for: inbox, type: .withoutResponse)
            return true
        }
        transport.chunkSize = { [weak peripheral] in peripheral?.maximumWriteValueLength(for: .withoutResponse) ?? 20 }
        transport.begin = { [weak peripheral] in
            guard let peripheral else { return }
            if let outbox = Self.characteristic(Self.outbox, of: peripheral), peripheral.state == .connected {
                peripheral.setNotifyValue(true, for: outbox)
            } else {
                central.connect(peripheral)
            }
        }
        transport.end = { [weak self, weak peripheral] _ in
            guard let self, let peripheral else { return }
            self.outgoing[peripheral.identifier] = nil
            if peripheral.state == .connected { central.cancelPeripheralConnection(peripheral) }
        }
        outgoing[peripheral.identifier] = transport
        return transport
    }

    private static func characteristic(_ uuid: CBUUID, of peripheral: CBPeripheral) -> CBCharacteristic? {
        peripheral.services?.first { $0.uuid == service }?.characteristics?.first { $0.uuid == uuid }
    }

    private func found(_ peripheral: CBPeripheral, id: String, name: String) {
        guard id != self.id else { return }
        let isNew = seen[id] == nil || seen[id]?.peripheral !== peripheral || seen[id]?.name != name
        seen[id] = Device(name: name, peripheral: peripheral, time: Date())
        if isNew { onChange() }
    }

    // MARK: Peripheral side

    private func advertise() {
        guard let manager, manager.state == .poweredOn else { return }
        let info = try? JSONSerialization.data(withJSONObject: ["id": id, "name": name, "v": 1])
        let outbox = CBMutableCharacteristic(type: Self.outbox, properties: [.notify], value: nil, permissions: [.readable])
        let service = CBMutableService(type: Self.service, primary: true)
        service.characteristics = [
            CBMutableCharacteristic(type: Self.info, properties: [.read], value: info, permissions: [.readable]),
            CBMutableCharacteristic(type: Self.inbox, properties: [.writeWithoutResponse], value: nil, permissions: [.writeable]),
            outbox,
        ]
        outboxCharacteristic = outbox
        manager.removeAllServices()
        manager.add(service)
    }

    /// Sends what each channel to this device has waiting, as the link allows.
    private func flushIncoming() {
        for transport in incoming.values { transport.pump() }
    }
}

// MARK: - Central

extension SyncBluetooth: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            central.scanForPeripherals(withServices: [Self.service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        } else {
            for transport in Array(outgoing.values) { transport.cancel() }
            seen = [:]
            onChange()
        }
    }

    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                               advertisementData: [String: Any], rssi RSSI: NSNumber) {
        peripherals[peripheral.identifier] = peripheral
        if let device = known[peripheral.identifier] {
            found(peripheral, id: device.id, name: device.name)
        } else if !probing.contains(peripheral.identifier), (probed[peripheral.identifier]?.timeIntervalSinceNow ?? -60) < -30 {
            // Who is it? Connect to read its info, once per address.
            probing.insert(peripheral.identifier)
            probed[peripheral.identifier] = Date()
            central.connect(peripheral)
        }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripheral.discoverServices([Self.service])
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        disconnected(peripheral)
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        disconnected(peripheral)
    }

    private func disconnected(_ peripheral: CBPeripheral) {
        probing.remove(peripheral.identifier)
        outgoing[peripheral.identifier]?.cancel()
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            return giveUp(peripheral)
        }
        peripheral.discoverCharacteristics([Self.info, Self.inbox, Self.outbox], for: service)
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let info = Self.characteristic(Self.info, of: peripheral),
              let outbox = Self.characteristic(Self.outbox, of: peripheral),
              Self.characteristic(Self.inbox, of: peripheral) != nil
        else { return giveUp(peripheral) }
        if known[peripheral.identifier] == nil { peripheral.readValue(for: info) }
        if outgoing[peripheral.identifier] != nil { peripheral.setNotifyValue(true, for: outbox) }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let value = characteristic.value else { return }
        if characteristic.uuid == Self.outbox {
            outgoing[peripheral.identifier]?.received(value)
        } else if characteristic.uuid == Self.info {
            probing.remove(peripheral.identifier)
            guard let info = try? JSONSerialization.jsonObject(with: value) as? [String: Any],
                  let id = info["id"] as? String, let name = info["name"] as? String
            else { return giveUp(peripheral) }
            known[peripheral.identifier] = (id, name)
            found(peripheral, id: id, name: name)
            if outgoing[peripheral.identifier] == nil { central?.cancelPeripheralConnection(peripheral) }
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == Self.outbox, let transport = outgoing[peripheral.identifier] else { return }
        if characteristic.isNotifying { transport.opened() } else { transport.cancel() }
    }

    public func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        outgoing[peripheral.identifier]?.pump()
    }

    private func giveUp(_ peripheral: CBPeripheral) {
        probing.remove(peripheral.identifier)
        central?.cancelPeripheralConnection(peripheral)
    }
}

// MARK: - Peripheral

extension SyncBluetooth: @preconcurrency CBPeripheralManagerDelegate {
    public func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        if peripheral.state == .poweredOn {
            advertise()
        } else {
            for transport in Array(incoming.values) { transport.cancel() }
        }
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        guard error == nil else { return }
        peripheral.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [Self.service], CBAdvertisementDataLocalNameKey: "Frames"])
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        guard characteristic.uuid == Self.outbox, incoming[central.identifier] == nil else { return }
        let transport = BluetoothTransport()
        transport.chunkSize = { [weak central] in central?.maximumUpdateValueLength ?? 20 }
        transport.write = { [weak self, weak central] chunk in
            guard let self, let central, let manager = self.manager, let outbox = self.outboxCharacteristic else { return false }
            return manager.updateValue(chunk, for: outbox, onSubscribedCentrals: [central])
        }
        transport.begin = { [weak transport] in transport?.opened() }
        transport.end = { [weak self] closedHere in
            guard let self else { return }
            self.incoming[central.identifier] = nil
            // A peripheral can't hang up on a central: an empty frame tells the other side's channel to close.
            if closedHere, let manager = self.manager, let outbox = self.outboxCharacteristic {
                _ = manager.updateValue(BluetoothTransport.goodbye, for: outbox, onSubscribedCentrals: [central])
            }
        }
        incoming[central.identifier] = transport
        onIncoming(transport)
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        guard characteristic.uuid == Self.outbox else { return }
        incoming[central.identifier]?.closedThere()
    }

    public func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests where request.characteristic.uuid == Self.inbox {
            guard let value = request.value else { continue }
            incoming[request.central.identifier]?.received(value)
        }
    }

    public func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        flushIncoming()
    }
}

/// One channel's bytes over Bluetooth, in pieces as large as the link takes, sent as fast as it allows.
@MainActor
final class BluetoothTransport: SyncTransport {
    /// Four zero bytes: a frame of length 0, which no channel accepts, so it closes.
    static let goodbye = Data(count: 4)

    let carriesFiles = false
    var onOpen: () -> Void = {}
    var onData: (Data) -> Void = { _ in }
    var onClose: () -> Void = {}

    /// Sends one piece; false when the link is busy (pump is called again once it is ready).
    var write: (Data) -> Bool = { _ in false }
    var chunkSize: () -> Int = { 20 }
    var begin: () -> Void = {}
    /// Called once when closed; true if this side closed it.
    var end: (_ closedHere: Bool) -> Void = { _ in }

    private var queue = Data()
    /// Bytes that came before this side saw the link open (the other side may start first).
    private var early = Data()
    private var isOpen = false
    private var closed = false
    private var timer: Timer?

    func start() {
        // Gives up if the link doesn't open soon.
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { if self?.isOpen == false { self?.cancel() } }
        }
        begin()
    }

    func opened() {
        guard !isOpen, !closed else { return }
        isOpen = true
        timer?.invalidate()
        onOpen()
        if !early.isEmpty, !closed {
            let data = early
            early = Data()
            onData(data)
        }
        pump()
    }

    func received(_ data: Data) {
        guard !closed else { return }
        if isOpen { onData(data) } else { early.append(data) }
    }

    func send(_ data: Data) {
        guard !closed else { return }
        queue.append(data)
        pump()
    }

    func pump() {
        guard isOpen, !closed else { return }
        let size = max(20, chunkSize())
        while !queue.isEmpty {
            let chunk = Data(queue.prefix(size))
            guard write(chunk) else { return }
            queue = Data(queue.dropFirst(chunk.count))
        }
    }

    func cancel() { finish(closedHere: true) }

    func closedThere() { finish(closedHere: false) }

    private func finish(closedHere: Bool) {
        guard !closed else { return }
        closed = true
        timer?.invalidate()
        end(closedHere)
        onClose()
    }
}
