// Finds paired devices on the local network with Bonjour, or in Bluetooth range, and keeps them in step
// (docs/sync.md). The local network is preferred: a Bluetooth link gives way to it once both devices are on it.

import { Bonjour, Service } from 'bonjour-service'
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { hostname } from 'node:os'
import { Identity, identityFrom, newIdentity } from './channel'
import { Bluetooth } from './bluetooth'
import { EngineEvents, FileStore, Library, Peer, PairingRequest, SyncEngine } from './engine'

export const SERVICE_TYPE = 'frames-sync'

/** `bluetooth`: only in Bluetooth range, not on the same network (changes sync, files wait). */
export interface NearbyDevice { id: string; name: string; paired: boolean; connected: boolean; bluetooth: boolean }
export interface SyncStatus { device: string; nearby: NearbyDevice[]; paired: Peer[] }

export interface Keychain {
  /** Encrypts the device key for disk, or returns undefined when this computer can't. */
  seal(data: Buffer): Buffer | undefined
  open(data: Buffer): Buffer | undefined
}

export interface ServiceEvents {
  status(status: SyncStatus): void
  pairing(request: PairingRequest): void
  pairingEnded(id: string, paired: boolean, wrongCode?: boolean): void
  fileArrived(name: string): void
}

export class SyncService {
  private readonly engine: SyncEngine
  private readonly identity: Identity
  private bonjour?: Bonjour
  private readonly seen = new Map<string, { name: string; host: string; port: number }>()
  private retry?: ReturnType<typeof setInterval>
  private readonly bluetooth?: Bluetooth

  /** `bluetoothHelper`: the path of frames-ble.exe, when this build has it. */
  constructor(private readonly folder: string, deviceName: string, keychain: Keychain, library: Library, private readonly events: ServiceEvents,
    files?: FileStore, bluetoothHelper?: string) {
    mkdirSync(folder, { recursive: true })
    this.identity = this.loadIdentity(deviceName, keychain)
    const engineEvents: EngineEvents = {
      pairing: r => events.pairing(r),
      pairingEnded: (id, paired, wrongCode) => { events.pairingEnded(id, paired, wrongCode); this.publishStatus() },
      connections: () => this.publishStatus(),
      peers: peers => { this.savePeers(peers); this.publishStatus() },
      fileArrived: name => events.fileArrived(name),
    }
    this.engine = new SyncEngine(this.identity, library, this.loadPeers(), engineEvents, files)
    if (bluetoothHelper) {
      this.bluetooth = new Bluetooth(bluetoothHelper, {
        changed: () => { this.reconnect(); this.publishStatus() },
        incoming: stream => this.engine.incoming(stream),
      })
    }
  }

  get id() { return this.identity.id }

  async start() {
    const port = await this.engine.listen()
    this.bonjour = new Bonjour()
    // The host must end in .local: without it, bonjour-service announces the bare computer name, which a Mac
    // can't look up, so it never reached this PC.
    const host = hostname().replace(/\.local\.?$/i, '') + '.local'
    this.bonjour.publish({ name: this.identity.id, type: SERVICE_TYPE, port, host, txt: { id: this.identity.id, name: this.identity.name, v: '1' } })
    const browser = this.bonjour.find({ type: SERVICE_TYPE })
    browser.on('up', (s: Service) => this.found(s))
    browser.on('down', (s: Service) => { const id = s.txt?.id; if (id) { this.seen.delete(id); this.publishStatus() } })
    this.bluetooth?.start(this.identity.id, this.identity.name)
    // Bonjour doesn't always tell when a device's connection drops and it comes back: try again now and then.
    this.retry = setInterval(() => {
      this.bluetooth?.prune(new Set(this.engine.connected))
      this.reconnect()
    }, 5000)
    this.retry.unref?.()
  }

  stop() {
    // Say goodbye before closing, so other devices stop listing this one at once.
    const bonjour = this.bonjour
    bonjour?.unpublishAll(() => bonjour.destroy())
    this.bonjour = undefined
    clearInterval(this.retry)
    this.retry = undefined
    this.bluetooth?.stop()
    this.engine.stop()
  }

  private found(s: Service) {
    const id = String(s.txt?.id ?? '')
    if (!id || id === this.identity.id) return
    const host = s.addresses?.find(a => a.includes('.')) ?? s.host
    this.seen.set(id, { name: String(s.txt?.name ?? s.name), host, port: s.port })
    this.reconnect()
    this.publishStatus()
  }

  /** Connects to paired devices in sight that aren't connected. */
  private reconnect() {
    // Of two paired devices, the one with the smaller id makes the connection, so they never cross.
    // On the same network, over the network (replacing a Bluetooth link); otherwise over Bluetooth.
    for (const [id, s] of this.seen) if (this.engine.isPaired(id) && this.identity.id < id) this.engine.connect(s.host, s.port, id)
    for (const id of this.bluetooth?.seen.keys() ?? []) {
      if (this.seen.has(id) || !this.engine.isPaired(id) || this.identity.id >= id || this.engine.linkState(id) !== 'none') continue
      const stream = this.bluetooth?.connect(id)
      if (stream) this.engine.connectStream(stream, id)
    }
  }

  /** The person chose a device nearby to pair with. */
  pair(id: string) {
    const s = this.seen.get(id)
    if (s) return this.engine.connect(s.host, s.port, id, true)
    const stream = this.bluetooth?.connect(id)
    if (stream) this.engine.connectStream(stream, id, true)
  }
  /** The code typed on the device that asked, or undefined to cancel. */
  confirm(id: string, code?: string) { this.engine.confirm(id, code) }
  forget(id: string) { this.engine.forget(id) }
  localChange() { this.engine.localChange() }
  fetchFiles() { this.engine.fetchFiles() }

  status(): SyncStatus {
    const connected = new Set(this.engine.connected)
    const names = new Map<string, string>()
    for (const [id, d] of this.bluetooth?.seen ?? []) names.set(id, d.name)
    for (const [id, s] of this.seen) names.set(id, s.name)
    return {
      device: this.identity.name,
      nearby: [...names].map(([id, name]) => ({
        id, name, paired: this.engine.isPaired(id), connected: connected.has(id), bluetooth: this.engine.overBluetooth(id) || !this.seen.has(id),
      })),
      paired: this.engine.paired,
    }
  }
  private publishStatus() { this.events.status(this.status()) }

  // MARK: Files

  private loadIdentity(name: string, keychain: Keychain): Identity {
    const file = join(this.folder, 'device-key.bin')
    if (existsSync(file)) {
      const secret = keychain.open(readFileSync(file))
      if (secret?.length === 32) return identityFrom(secret, name)
    }
    const { identity, secret } = newIdentity(name)
    const sealed = keychain.seal(secret)
    if (sealed) writeFileSync(file, sealed)
    return identity
  }

  private get peersFile() { return join(this.folder, 'peers.json') }
  private loadPeers(): Peer[] {
    try { return JSON.parse(readFileSync(this.peersFile, 'utf8')) } catch { return [] }
  }
  private savePeers(peers: Peer[]) {
    const tmp = this.peersFile + '.tmp'
    writeFileSync(tmp, JSON.stringify(peers, null, 2))
    renameSync(tmp, this.peersFile)
  }
}
