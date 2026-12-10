// Finds paired devices on the local network with Bonjour and keeps them in step (docs/sync.md).

import { Bonjour, Service } from 'bonjour-service'
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { Identity, identityFrom, newIdentity } from './channel'
import { EngineEvents, FileStore, Library, Peer, PairingRequest, SyncEngine } from './engine'

export const SERVICE_TYPE = 'frames-sync'

export interface NearbyDevice { id: string; name: string; paired: boolean; connected: boolean }
export interface SyncStatus { device: string; nearby: NearbyDevice[]; paired: Peer[] }

export interface Keychain {
  /** Encrypts the device key for disk, or returns undefined when this computer can't. */
  seal(data: Buffer): Buffer | undefined
  open(data: Buffer): Buffer | undefined
}

export interface ServiceEvents {
  status(status: SyncStatus): void
  pairing(request: PairingRequest): void
  pairingEnded(id: string, paired: boolean): void
  fileArrived(name: string): void
}

export class SyncService {
  private readonly engine: SyncEngine
  private readonly identity: Identity
  private bonjour?: Bonjour
  private readonly seen = new Map<string, { name: string; host: string; port: number }>()
  private retry?: ReturnType<typeof setInterval>

  constructor(private readonly folder: string, deviceName: string, keychain: Keychain, library: Library, private readonly events: ServiceEvents,
    files?: FileStore) {
    mkdirSync(folder, { recursive: true })
    this.identity = this.loadIdentity(deviceName, keychain)
    const engineEvents: EngineEvents = {
      pairing: r => events.pairing(r),
      pairingEnded: (id, paired) => { events.pairingEnded(id, paired); this.publishStatus() },
      connections: () => this.publishStatus(),
      peers: peers => { this.savePeers(peers); this.publishStatus() },
      fileArrived: name => events.fileArrived(name),
    }
    this.engine = new SyncEngine(this.identity, library, this.loadPeers(), engineEvents, files)
  }

  get id() { return this.identity.id }

  async start() {
    const port = await this.engine.listen()
    this.bonjour = new Bonjour()
    this.bonjour.publish({ name: this.identity.id, type: SERVICE_TYPE, port, txt: { id: this.identity.id, name: this.identity.name, v: '1' } })
    const browser = this.bonjour.find({ type: SERVICE_TYPE })
    browser.on('up', (s: Service) => this.found(s))
    browser.on('down', (s: Service) => { const id = s.txt?.id; if (id) { this.seen.delete(id); this.publishStatus() } })
    // Bonjour doesn't always tell when a device's connection drops and it comes back: try again now and then.
    this.retry = setInterval(() => this.reconnect(), 5000)
    this.retry.unref?.()
  }

  stop() {
    // Say goodbye before closing, so other devices stop listing this one at once.
    const bonjour = this.bonjour
    bonjour?.unpublishAll(() => bonjour.destroy())
    this.bonjour = undefined
    clearInterval(this.retry)
    this.retry = undefined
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
    for (const [id, s] of this.seen) if (this.engine.isPaired(id) && this.identity.id < id) this.engine.connect(s.host, s.port, id)
  }

  /** The person chose a device nearby to pair with. */
  pair(id: string) {
    const s = this.seen.get(id)
    if (s) this.engine.connect(s.host, s.port, id, true)
  }
  confirm(id: string, yes: boolean) { this.engine.confirm(id, yes) }
  forget(id: string) { this.engine.forget(id) }
  localChange() { this.engine.localChange() }
  fetchFiles() { this.engine.fetchFiles() }

  status(): SyncStatus {
    const connected = new Set(this.engine.connected)
    return {
      device: this.identity.name,
      nearby: [...this.seen.entries()].map(([id, s]) => ({ id, name: s.name, paired: this.engine.isPaired(id), connected: connected.has(id) })),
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
