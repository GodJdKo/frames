//! The Frames GATT service on Windows: the same service as the Mac (SyncBluetooth.swift).

use crate::emit;
use base64::{engine::general_purpose::STANDARD as B64, Engine};
use serde_json::{json, Value};
use std::collections::{HashMap, HashSet};
use std::io::BufRead;
use std::sync::mpsc::{channel, Receiver, Sender};
use std::time::{Duration, Instant};
use windows::core::{Result, GUID};
use windows::Devices::Bluetooth::Advertisement::{
    BluetoothLEAdvertisementReceivedEventArgs, BluetoothLEAdvertisementWatcher, BluetoothLEScanningMode,
};
use windows::Devices::Bluetooth::GenericAttributeProfile::*;
use windows::Devices::Bluetooth::{BluetoothCacheMode, BluetoothConnectionStatus, BluetoothError, BluetoothLEDevice};
use windows::Foundation::TypedEventHandler;
use windows::Storage::Streams::{DataReader, DataWriter, IBuffer};

const SERVICE: GUID = GUID::from_u128(0x8753ACC5_1B7E_483C_836A_58DF5760DABA);
const INFO: GUID = GUID::from_u128(0x8B887727_DE1A_4766_9163_3CB301BE1D7D);
const INBOX: GUID = GUID::from_u128(0xAB58E943_C072_4010_94F3_2612ECBBC8A2);
const OUTBOX: GUID = GUID::from_u128(0x4A3051B6_3637_4A48_83F9_25918AB453CA);
const FIRST_INCOMING: u64 = 1 << 30;
/// Four zero bytes: a frame of length 0, which no channel accepts. A server can't hang up, so it sends this.
const GOODBYE: [u8; 4] = [0; 4];

enum Msg {
    Command(Value),
    InputEnded,
    Heard(u64),
    Probed { address: u64, info: Option<(String, String)> },
    Subscribers,
    Written { client: String, data: Vec<u8> },
    Opened(u64),
    Data(u64, Vec<u8>),
    Closed(u64),
}

fn buffer(bytes: &[u8]) -> Result<IBuffer> {
    let writer = DataWriter::new()?;
    writer.WriteBytes(bytes)?;
    writer.DetachBuffer()
}

fn bytes(buffer: &IBuffer) -> Result<Vec<u8>> {
    let reader = DataReader::FromBuffer(buffer)?;
    let mut out = vec![0u8; buffer.Length()? as usize];
    reader.ReadBytes(&mut out)?;
    Ok(out)
}

fn off(reason: &str) {
    emit(json!({ "ev": "off", "reason": reason }));
}

pub fn run() {
    let (tx, rx) = channel::<Msg>();
    let input = tx.clone();
    std::thread::spawn(move || {
        for line in std::io::stdin().lock().lines() {
            let Ok(line) = line else { break };
            if let Ok(value) = serde_json::from_str::<Value>(&line) {
                if input.send(Msg::Command(value)).is_err() {
                    break;
                }
            }
        }
        let _ = input.send(Msg::InputEnded);
    });
    let mut state = State::new(tx);
    for msg in rx {
        if !state.handle(msg) {
            break;
        }
    }
    // The app went away: stop advertising and close every link.
    state.stop();
}

struct Incoming {
    link: u64,
    /// None once this side closed: the device is still subscribed, but only hears goodbye.
    writer: Option<Sender<Vec<u8>>>,
    client: GattSubscribedClient,
}

struct State {
    tx: Sender<Msg>,
    started: bool,
    watcher: Option<BluetoothLEAdvertisementWatcher>,
    provider: Option<GattServiceProvider>,
    outbox: Option<GattLocalCharacteristic>,
    /// Who each Bluetooth address is, and when it was last reported or asked.
    known: HashMap<u64, (String, String)>,
    reported: HashMap<u64, Instant>,
    probing: HashSet<u64>,
    probed: HashMap<u64, Instant>,
    /// Device id to its latest address.
    addresses: HashMap<String, u64>,
    outgoing: HashMap<u64, Sender<Vec<u8>>>,
    /// Devices connected to this one, by their Bluetooth device id.
    incoming: HashMap<String, Incoming>,
    next_incoming: u64,
}

impl State {
    fn new(tx: Sender<Msg>) -> Self {
        State {
            tx,
            started: false,
            watcher: None,
            provider: None,
            outbox: None,
            known: HashMap::new(),
            reported: HashMap::new(),
            probing: HashSet::new(),
            probed: HashMap::new(),
            addresses: HashMap::new(),
            outgoing: HashMap::new(),
            incoming: HashMap::new(),
            next_incoming: FIRST_INCOMING,
        }
    }

    /// False when the helper should end.
    fn handle(&mut self, msg: Msg) -> bool {
        match msg {
            Msg::InputEnded => return false,
            Msg::Command(command) => self.command(command),
            Msg::Heard(address) => self.heard(address),
            Msg::Probed { address, info } => {
                self.probing.remove(&address);
                if let Some((id, name)) = info {
                    self.known.insert(address, (id, name));
                    self.heard(address);
                }
            }
            Msg::Subscribers => self.subscribers(),
            Msg::Written { client, data } => self.written(client, data),
            Msg::Opened(link) => {
                if self.outgoing.contains_key(&link) {
                    emit(json!({ "ev": "open", "link": link }));
                }
            }
            Msg::Data(link, data) => {
                if self.outgoing.contains_key(&link) {
                    emit(json!({ "ev": "data", "link": link, "data": B64.encode(data) }));
                }
            }
            Msg::Closed(link) => {
                if self.outgoing.remove(&link).is_some() {
                    emit(json!({ "ev": "closed", "link": link }));
                }
            }
        }
        true
    }

    fn command(&mut self, command: Value) {
        let link = command["link"].as_u64().unwrap_or(0);
        match command["cmd"].as_str().unwrap_or("") {
            "start" if !self.started => {
                self.started = true;
                let id = command["id"].as_str().unwrap_or("").to_string();
                let name = command["name"].as_str().unwrap_or("").to_string();
                match self.start(&id, &name) {
                    Ok(()) => emit(json!({ "ev": "ready" })),
                    Err(error) => off(&error.message()),
                }
            }
            "connect" if link > 0 && link < FIRST_INCOMING && !self.outgoing.contains_key(&link) => {
                let device = command["device"].as_str().unwrap_or("");
                let Some(&address) = self.addresses.get(device) else {
                    return emit(json!({ "ev": "closed", "link": link }));
                };
                let (writer, queue) = channel();
                self.outgoing.insert(link, writer);
                let tx = self.tx.clone();
                std::thread::spawn(move || {
                    if let Err(_error) = client_link(link, address, queue, tx.clone()) {
                        // Falls through to Closed.
                    }
                    let _ = tx.send(Msg::Closed(link));
                });
            }
            "send" => {
                let Ok(data) = B64.decode(command["data"].as_str().unwrap_or("")) else { return };
                if let Some(writer) = self.outgoing.get(&link) {
                    let _ = writer.send(data);
                } else if let Some(writer) = self.incoming.values().find(|i| i.link == link).and_then(|i| i.writer.as_ref()) {
                    let _ = writer.send(data);
                }
            }
            "close" => {
                // Dropping the queue ends the link's thread, which disconnects.
                self.outgoing.remove(&link);
                if let Some(incoming) = self.incoming.values_mut().find(|i| i.link == link) {
                    if let Some(writer) = incoming.writer.take() {
                        let _ = writer.send(GOODBYE.to_vec());
                    }
                }
            }
            _ => {}
        }
    }

    fn start(&mut self, id: &str, name: &str) -> Result<()> {
        // Server: the Frames service, advertised.
        let result = GattServiceProvider::CreateAsync(SERVICE)?.get()?;
        if result.Error()? != BluetoothError::Success {
            return Err(windows::core::Error::new(windows::core::HRESULT(-1), "Bluetooth isn't available"));
        }
        let provider = result.ServiceProvider()?;
        let service = provider.Service()?;

        let info = GattLocalCharacteristicParameters::new()?;
        info.SetCharacteristicProperties(GattCharacteristicProperties::Read)?;
        info.SetReadProtectionLevel(GattProtectionLevel::Plain)?;
        info.SetStaticValue(&buffer(json!({ "id": id, "name": name, "v": 1 }).to_string().as_bytes())?)?;
        service.CreateCharacteristicAsync(INFO, &info)?.get()?.Characteristic()?;

        let inbox = GattLocalCharacteristicParameters::new()?;
        inbox.SetCharacteristicProperties(GattCharacteristicProperties::WriteWithoutResponse)?;
        inbox.SetWriteProtectionLevel(GattProtectionLevel::Plain)?;
        let inbox = service.CreateCharacteristicAsync(INBOX, &inbox)?.get()?.Characteristic()?;
        let tx = self.tx.clone();
        inbox.WriteRequested(&TypedEventHandler::new(move |_, args: windows::core::Ref<GattWriteRequestedEventArgs>| {
            if let Some(args) = args.as_ref() {
                let deferral = args.GetDeferral()?;
                let client = args.Session()?.DeviceId()?.Id()?.to_string();
                let request = args.GetRequestAsync()?.get()?;
                let data = bytes(&request.Value()?)?;
                let _ = tx.send(Msg::Written { client, data });
                deferral.Complete()?;
            }
            Ok(())
        }))?;

        let outbox = GattLocalCharacteristicParameters::new()?;
        outbox.SetCharacteristicProperties(GattCharacteristicProperties::Notify)?;
        outbox.SetReadProtectionLevel(GattProtectionLevel::Plain)?;
        let outbox = service.CreateCharacteristicAsync(OUTBOX, &outbox)?.get()?.Characteristic()?;
        let tx = self.tx.clone();
        outbox.SubscribedClientsChanged(&TypedEventHandler::new(move |_, _| {
            let _ = tx.send(Msg::Subscribers);
            Ok(())
        }))?;

        let advertising = GattServiceProviderAdvertisingParameters::new()?;
        advertising.SetIsConnectable(true)?;
        advertising.SetIsDiscoverable(true)?;
        provider.StartAdvertisingWithParameters(&advertising)?;
        self.provider = Some(provider);
        self.outbox = Some(outbox);

        // Client: look for the service.
        let watcher = BluetoothLEAdvertisementWatcher::new()?;
        watcher.SetScanningMode(BluetoothLEScanningMode::Active)?;
        watcher.AdvertisementFilter()?.Advertisement()?.ServiceUuids()?.Append(SERVICE)?;
        let tx = self.tx.clone();
        watcher.Received(&TypedEventHandler::new(
            move |_, args: windows::core::Ref<BluetoothLEAdvertisementReceivedEventArgs>| {
                if let Some(args) = args.as_ref() {
                    let _ = tx.send(Msg::Heard(args.BluetoothAddress()?));
                }
                Ok(())
            },
        ))?;
        watcher.Start()?;
        self.watcher = Some(watcher);
        Ok(())
    }

    fn stop(&mut self) {
        if let Some(watcher) = self.watcher.take() {
            let _ = watcher.Stop();
        }
        if let Some(provider) = self.provider.take() {
            let _ = provider.StopAdvertising();
        }
        self.outgoing.clear();
        self.incoming.clear();
    }

    fn heard(&mut self, address: u64) {
        if let Some((id, name)) = self.known.get(&address) {
            self.addresses.insert(id.clone(), address);
            let recent = self.reported.get(&address).is_some_and(|t| t.elapsed() < Duration::from_secs(2));
            if !recent {
                self.reported.insert(address, Instant::now());
                emit(json!({ "ev": "seen", "id": id, "name": name }));
            }
        } else if !self.probing.contains(&address)
            && self.probed.get(&address).is_none_or(|t| t.elapsed() > Duration::from_secs(30))
        {
            // Who is it? Connect to read its info, once per address.
            self.probing.insert(address);
            self.probed.insert(address, Instant::now());
            let tx = self.tx.clone();
            std::thread::spawn(move || {
                let info = probe(address).ok().flatten();
                let _ = tx.send(Msg::Probed { address, info });
            });
        }
    }

    /// Devices subscribing to the outbox open a link; those leaving close theirs.
    fn subscribers(&mut self) {
        let Some(outbox) = self.outbox.clone() else { return };
        let mut now: HashMap<String, GattSubscribedClient> = HashMap::new();
        if let Ok(clients) = outbox.SubscribedClients() {
            for client in clients {
                if let Ok(id) = client.Session().and_then(|s| s.DeviceId()).and_then(|d| d.Id()) {
                    now.insert(id.to_string(), client);
                }
            }
        }
        let gone: Vec<String> = self.incoming.keys().filter(|k| !now.contains_key(*k)).cloned().collect();
        for key in gone {
            if let Some(incoming) = self.incoming.remove(&key) {
                if incoming.writer.is_some() {
                    emit(json!({ "ev": "closed", "link": incoming.link }));
                }
            }
        }
        for (key, client) in now {
            if self.incoming.contains_key(&key) {
                continue;
            }
            let link = self.next_incoming;
            self.next_incoming += 1;
            let (writer, queue) = channel();
            let outbox = outbox.clone();
            let notified = client.clone();
            std::thread::spawn(move || server_writer(outbox, notified, queue));
            self.incoming.insert(key, Incoming { link, writer: Some(writer), client });
            emit(json!({ "ev": "incoming", "link": link }));
            emit(json!({ "ev": "open", "link": link }));
        }
    }

    fn written(&mut self, client: String, data: Vec<u8>) {
        let Some(incoming) = self.incoming.get(&client) else { return };
        if incoming.writer.is_some() {
            emit(json!({ "ev": "data", "link": incoming.link, "data": B64.encode(data) }));
        } else if let Some(outbox) = self.outbox.clone() {
            // Closed here, still talking: say goodbye again.
            let client = incoming.client.clone();
            std::thread::spawn(move || {
                if let Ok(buffer) = buffer(&GOODBYE) {
                    let _ = outbox.NotifyValueForSubscribedClientAsync(&buffer, &client).and_then(|op| op.get());
                }
            });
        }
    }
}

/// The largest piece a link takes: its ATT MTU minus 3.
fn piece_size(session: &GattSession) -> usize {
    session.MaxPduSize().map(|size| (size as usize).saturating_sub(3)).unwrap_or(20).max(20)
}

/// Sends a server link's bytes as notifications, in order, each waiting for the last.
fn server_writer(outbox: GattLocalCharacteristic, client: GattSubscribedClient, queue: Receiver<Vec<u8>>) {
    let size = client.Session().map(|s| piece_size(&s)).unwrap_or(20);
    for data in queue {
        let goodbye = data == GOODBYE;
        for piece in data.chunks(size) {
            let sent = buffer(piece).and_then(|b| outbox.NotifyValueForSubscribedClientAsync(&b, &client)).and_then(|op| op.get());
            if sent.is_err() {
                return;
            }
        }
        if goodbye {
            return;
        }
    }
}

fn frames_service(device: &BluetoothLEDevice) -> Result<Option<GattDeviceService>> {
    let result = device.GetGattServicesForUuidWithCacheModeAsync(SERVICE, BluetoothCacheMode::Uncached)?.get()?;
    if result.Status()? != GattCommunicationStatus::Success {
        return Ok(None);
    }
    let services = result.Services()?;
    Ok(if services.Size()? > 0 { Some(services.GetAt(0)?) } else { None })
}

fn characteristic(service: &GattDeviceService, uuid: GUID) -> Result<Option<GattCharacteristic>> {
    let result = service.GetCharacteristicsForUuidWithCacheModeAsync(uuid, BluetoothCacheMode::Uncached)?.get()?;
    if result.Status()? != GattCommunicationStatus::Success {
        return Ok(None);
    }
    let list = result.Characteristics()?;
    Ok(if list.Size()? > 0 { Some(list.GetAt(0)?) } else { None })
}

/// Reads who a device is.
fn probe(address: u64) -> Result<Option<(String, String)>> {
    let device = BluetoothLEDevice::FromBluetoothAddressAsync(address)?.get()?;
    let info = (|| -> Result<Option<(String, String)>> {
        let Some(service) = frames_service(&device)? else { return Ok(None) };
        let Some(info) = characteristic(&service, INFO)? else { return Ok(None) };
        let result = info.ReadValueWithCacheModeAsync(BluetoothCacheMode::Uncached)?.get()?;
        let _ = service.Close();
        if result.Status()? != GattCommunicationStatus::Success {
            return Ok(None);
        }
        let value: Value = serde_json::from_slice(&bytes(&result.Value()?)?).unwrap_or(Value::Null);
        Ok(match (value["id"].as_str(), value["name"].as_str()) {
            (Some(id), Some(name)) => Some((id.to_string(), name.to_string())),
            _ => None,
        })
    })();
    let _ = device.Close();
    info
}

/// A link this device opened: subscribes to the other's outbox, then writes to its inbox until closed.
fn client_link(link: u64, address: u64, queue: Receiver<Vec<u8>>, tx: Sender<Msg>) -> Result<()> {
    let device = BluetoothLEDevice::FromBluetoothAddressAsync(address)?.get()?;
    let session = GattSession::FromDeviceIdAsync(&device.BluetoothDeviceId()?)?.get()?;
    session.SetMaintainConnection(true)?;
    let result = (|| -> Result<()> {
        let Some(service) = frames_service(&device)? else { return Ok(()) };
        let (Some(inbox), Some(outbox)) = (characteristic(&service, INBOX)?, characteristic(&service, OUTBOX)?) else {
            return Ok(());
        };
        let data_tx = tx.clone();
        outbox.ValueChanged(&TypedEventHandler::new(move |_, args: windows::core::Ref<GattValueChangedEventArgs>| {
            if let Some(args) = args.as_ref() {
                let _ = data_tx.send(Msg::Data(link, bytes(&args.CharacteristicValue()?)?));
            }
            Ok(())
        }))?;
        let closed_tx = tx.clone();
        device.ConnectionStatusChanged(&TypedEventHandler::new(move |device: windows::core::Ref<BluetoothLEDevice>, _| {
            if let Some(device) = device.as_ref() {
                if device.ConnectionStatus()? == BluetoothConnectionStatus::Disconnected {
                    let _ = closed_tx.send(Msg::Closed(link));
                }
            }
            Ok(())
        }))?;
        let subscribed = outbox
            .WriteClientCharacteristicConfigurationDescriptorAsync(GattClientCharacteristicConfigurationDescriptorValue::Notify)?
            .get()?;
        if subscribed != GattCommunicationStatus::Success {
            return Ok(());
        }
        let _ = tx.send(Msg::Opened(link));
        let size = piece_size(&session);
        'writing: for data in queue {
            for piece in data.chunks(size) {
                let written = inbox.WriteValueWithResultAndOptionAsync(&buffer(piece)?, GattWriteOption::WriteWithoutResponse)?.get()?;
                if written.Status()? != GattCommunicationStatus::Success {
                    break 'writing;
                }
            }
        }
        let _ = outbox
            .WriteClientCharacteristicConfigurationDescriptorAsync(GattClientCharacteristicConfigurationDescriptorValue::None)
            .and_then(|op| op.get());
        let _ = service.Close();
        Ok(())
    })();
    let _ = session.Close();
    let _ = device.Close();
    result
}
