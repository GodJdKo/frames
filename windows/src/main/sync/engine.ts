// Keeps the synced document in step with paired devices, over the local network or Bluetooth (docs/sync.md).
// It knows nothing of Electron: main.ts gives it the document and is told when another device changed it.

import * as A from '@automerge/automerge'
import { Server, createServer, connect } from 'node:net'
import type { Duplex } from 'node:stream'
import { Channel, Control, Identity, Kind, filePart, handshake, pairingCode, pairingProof, proofMatches, readFilePart } from './channel'
import type { SyncDoc } from '../syncDoc'

export interface Peer { id: string; name: string; key: string }

export interface Library {
  /** The document as it is now. */
  doc(): SyncDoc
  /** The document after a message from another device; `changed` says whether that device changed anything. */
  update(doc: SyncDoc, changed: boolean): void
  /** This device joins another device's library: `doc` is theirs, this device's own projects go into it. */
  join(doc: SyncDoc): void
}

/** The picture, video, sound and font files, as the engine needs them (docs/sync.md, "Files"). */
export interface FileStore {
  /** Files the library refers to and this device lacks, the most wanted first. Each has a known size and hash. */
  wanted(): string[]
  /** Bytes of a file this device has, or undefined when it hasn't. */
  read(name: string, offset: number, length: number): { data: Buffer; total: number } | undefined
  /** How much of a file has already arrived. */
  received(name: string): number
  /** Stores a piece. 'done' once the whole file is in and matches its hash; 'bad' when it doesn't (it is thrown away). */
  write(name: string, offset: number, total: number, data: Buffer): 'more' | 'done' | 'bad'
  /** A small JPEG of a file this device has, for a device that can't fetch the file yet (over Bluetooth). */
  thumbnail?(name: string): Promise<Buffer | undefined>
  hasThumbnail?(name: string): boolean
  /** Keeps a thumbnail from another device until the file arrives. False if it isn't a picture. */
  saveThumbnail?(name: string, data: Buffer): boolean
}

/** Each request asks for this much of a file. */
export const FILE_PART = 512 * 1024
/** Thumbnails are about 5 KB; larger ones are refused. */
export const THUMBNAIL_LIMIT = 64 * 1024

/** `code`: the six digits to show, on the device that was asked; empty on the device that asked, whose person types them. */
export interface PairingRequest { id: string; name: string; code: string; outgoing: boolean }

export interface EngineEvents {
  /** Someone wants to pair, or this device asked to: show the code and ask the person to confirm. */
  pairing(request: PairingRequest): void
  /** A pairing finished (paired true) or was given up; `wrongCode` when the typed code didn't match. */
  pairingEnded(id: string, paired: boolean, wrongCode?: boolean): void
  /** The list of connected devices changed. */
  connections(ids: string[]): void
  /** The list of paired devices changed: save it. */
  peers(peers: Peer[]): void
  /** A file, or its thumbnail, arrived. */
  fileArrived?(name: string): void
}

interface Link {
  channel: Channel
  state: A.SyncState
  trusted: boolean
  /** Pairing: what each side confirmed, and whether this side asked (and so joins the other's library). */
  confirmedHere?: boolean
  confirmedThere?: boolean
  outgoing?: boolean
  /** The code this device shows, when the other device asked to pair. */
  code?: string
  /** Waiting for the other device's whole library, after pairing from this side. */
  joining?: boolean
  /** The file being fetched from this device, and those it said it doesn't have. */
  fetching?: string
  lacks: Set<string>
  /** The same for thumbnails, asked over Bluetooth while the files can't come. */
  fetchingThumbnail?: string
  noThumbnail: Set<string>
  timer?: ReturnType<typeof setTimeout>
}

export class SyncEngine {
  private server?: Server
  private readonly links = new Map<string, Link>()
  /** Devices this one is connecting to. */
  private readonly dialing = new Set<string>()
  private peers: Peer[]

  constructor(private readonly identity: Identity, private readonly library: Library, peers: Peer[], private readonly events: EngineEvents,
    private readonly files?: FileStore) {
    this.peers = peers
  }

  /**
   * Asks connected devices for the files this one lacks, one file per device at a time: whole files over the
   * local network, thumbnails over Bluetooth.
   */
  fetchFiles() {
    if (!this.files) return
    const all = this.files.wanted()
    this.fetchThumbnails(all)
    const busy = new Set([...this.links.values()].map(l => l.fetching).filter(Boolean))
    const wanted = all.filter(name => !busy.has(name))
    for (const link of this.links.values()) {
      if (!link.trusted || link.joining || link.fetching || !link.channel.carriesFiles) continue
      const name = wanted.find(n => !link.lacks.has(n))
      if (!name) continue
      wanted.splice(wanted.indexOf(name), 1)
      link.fetching = name
      link.channel.control({ type: 'want', name, offset: this.files.received(name) })
    }
  }

  private fetchThumbnails(all: string[]) {
    const files = this.files
    if (!files?.hasThumbnail) return
    const busy = new Set([...this.links.values()].map(l => l.fetchingThumbnail).filter(Boolean))
    const wanted = all.filter(name => !files.hasThumbnail!(name))
    for (const link of this.links.values()) {
      if (!link.trusted || link.joining || link.fetchingThumbnail || link.channel.carriesFiles) continue
      const name = wanted.find(n => !busy.has(n) && !link.noThumbnail.has(n))
      if (!name) continue
      busy.add(name)
      link.fetchingThumbnail = name
      link.channel.control({ type: 'want-thumbnail', name })
    }
  }

  /** Whether the link to a device is over Bluetooth (so files wait). */
  overBluetooth(id: string) { const link = this.links.get(id); return !!link && !link.channel.carriesFiles }
  /** Whether a device is connected, and whether that link may be replaced by a network one. */
  linkState(id: string): 'none' | 'network' | 'bluetooth' | 'busy' {
    const link = this.links.get(id)
    if (!link) return this.dialing.has(id) ? 'busy' : 'none'
    if (link.channel.carriesFiles) return 'network'
    return link.joining || !link.trusted || this.dialing.has(id) ? 'busy' : 'bluetooth'
  }

  get port() { const a = this.server?.address(); return typeof a === 'object' && a ? a.port : 0 }
  get paired(): Peer[] { return this.peers }
  get connected(): string[] { return [...this.links.entries()].filter(([, l]) => l.trusted).map(([id]) => id) }
  isPaired(id: string) { return this.peers.some(p => p.id === id) }

  /** Starts listening for other devices. */
  listen(port = 0): Promise<number> {
    return new Promise((resolve, reject) => {
      this.server = createServer(socket => this.accept(socket, false))
      this.server.once('error', reject)
      this.server.listen(port, () => resolve(this.port))
    })
  }

  stop() {
    this.server?.close()
    for (const link of this.links.values()) link.channel.close()
    this.links.clear()
  }

  /**
   * Connects to a device seen on the network. `pairing` asks to pair with it; otherwise it must be paired
   * already. A network connection may replace a Bluetooth one.
   */
  connect(host: string, port: number, id: string, pairing = false) {
    const state = this.linkState(id)
    if (state !== 'none' && state !== 'bluetooth') return
    if (!pairing && !this.isPaired(id)) return
    const socket = connect({ host, port })
    socket.on('error', () => socket.destroy())
    this.dial(socket, id, pairing)
  }

  /** Connects over another kind of link, such as Bluetooth, opened by the caller. */
  connectStream(stream: Duplex, id: string, pairing = false) {
    if (this.links.has(id) || this.dialing.has(id) || (!pairing && !this.isPaired(id))) return void stream.destroy()
    this.dial(stream, id, pairing)
  }

  /** A connection another device opened (for TCP, the server does this). */
  incoming(stream: Duplex) { void this.accept(stream, false) }

  private dial(stream: Duplex, id: string, pairing: boolean) {
    this.dialing.add(id)
    void this.accept(stream, pairing).finally(() => this.dialing.delete(id))
  }

  /** On the device that asked to pair: the code the person typed, or cancel (`code` undefined).
   *  On the other device, only cancelling does anything: it pairs once the right code is typed over there. */
  confirm(id: string, code?: string) {
    const link = this.links.get(id)
    if (!link || link.trusted) return
    if (code === undefined || !link.outgoing) return this.endPairing(id, link, false)
    if (link.confirmedHere) return
    link.confirmedHere = true
    link.channel.control({ type: 'paired', proof: pairingProof(code.replace(/\D/g, ''), link.channel.code) })
  }

  forget(id: string) {
    this.peers = this.peers.filter(p => p.id !== id)
    this.events.peers(this.peers)
    this.links.get(id)?.channel.close()
  }

  /** This device changed the document: tell everyone connected. */
  localChange() {
    for (const link of this.links.values()) if (link.trusted && !link.joining) this.sendSync(link)
  }

  // MARK: Connections

  private async accept(socket: Duplex, pairing: boolean) {
    let channel: Channel
    // A connection that never gets through the hellos is closed.
    const timeout = setTimeout(() => socket.destroy(), 30_000)
    try { channel = await handshake(socket, this.identity) } catch { return } finally { clearTimeout(timeout) }
    const id = channel.peer.id
    const known = this.peers.find(p => p.id === id)
    if (known && known.key !== channel.peer.key.toString('base64')) return channel.close()
    const existing = this.links.get(id)
    if (existing) {
      // Only a network connection replacing a Bluetooth one, once both devices are on the same network.
      if (!known || !existing.trusted || existing.joining || !channel.carriesFiles || existing.channel.carriesFiles) return channel.close()
      this.links.delete(id)
      existing.channel.close()
    }
    const link: Link = { channel, state: A.initSyncState(), trusted: !!known, lacks: new Set(), noThumbnail: new Set() }
    this.links.set(id, link)
    channel.onClose = () => {
      if (this.links.get(id) !== link) return
      this.links.delete(id)
      if (!link.trusted) this.events.pairingEnded(id, false)
      this.events.connections(this.connected)
    }
    channel.onMessage = (kind, body) => { try { this.receive(id, link, kind, body) } catch { channel.close() } }
    if (link.trusted) {
      this.events.connections(this.connected)
      this.sendSync(link)
      this.fetchFiles()
    } else {
      // Someone this device doesn't know: they may only pair, and only with the person's say-so.
      link.outgoing = pairing
      if (!pairing) link.code = pairingCode()
      link.timer = setTimeout(() => this.endPairing(id, link, false), 3 * 60_000)
      this.events.pairing({ id, name: channel.peer.name, code: link.code ?? '', outgoing: pairing })
    }
  }

  private receive(id: string, link: Link, kind: Kind, body: Buffer) {
    if (kind === Kind.Control) {
      const message = JSON.parse(body.toString('utf8')) as Control
      if (message.type === 'paired' && !link.trusted) {
        if (!link.outgoing) {
          // Asked to pair: only the code shown here, typed over there, lets the other device in. One try.
          if (!link.code || !proofMatches(message.proof, link.code, link.channel.code)) {
            link.channel.control({ type: 'wrong-code' })
            return this.endPairing(id, link, false, true)
          }
          link.confirmedHere = true
          link.channel.control({ type: 'paired' })
        } else if (!link.confirmedHere) return
        link.confirmedThere = true
        this.maybePaired(id, link)
      } else if (message.type === 'wrong-code' && !link.trusted) {
        this.endPairing(id, link, false, true)
      } else if (message.type === 'want' && link.trusted) {
        const part = link.channel.carriesFiles ? this.files?.read(message.name, message.offset, FILE_PART) : undefined
        if (part) link.channel.send(Kind.File, filePart(message.name, message.offset, part.total, part.data))
        else link.channel.control({ type: 'missing', name: message.name })
      } else if (message.type === 'want-thumbnail' && link.trusted) {
        const name = message.name
        void (this.files?.thumbnail?.(name) ?? Promise.resolve(undefined)).catch(() => undefined).then(data => {
          const bytes = data ?? Buffer.alloc(0)
          link.channel.send(Kind.Thumbnail, filePart(name, 0, bytes.length, bytes))
        })
      } else if (message.type === 'missing' && link.fetching === message.name) {
        link.lacks.add(message.name)
        link.fetching = undefined
        this.fetchFiles()
      } else if (message.type === 'send-document' && link.trusted) {
        link.state = A.initSyncState()
        link.channel.send(Kind.Document, A.save(this.library.doc()))
      }
      return
    }
    if (!link.trusted) throw new Error('not paired')
    if (kind === Kind.File) {
      const part = readFilePart(body)
      if (!this.files || part.name !== link.fetching) return
      const result = this.files.write(part.name, part.offset, part.total, part.data)
      if (result === 'more') return link.channel.control({ type: 'want', name: part.name, offset: part.offset + part.data.length })
      link.fetching = undefined
      if (result === 'done') this.events.fileArrived?.(part.name)
      else link.lacks.add(part.name)
      this.fetchFiles()
    } else if (kind === Kind.Thumbnail) {
      const part = readFilePart(body)
      if (part.name !== link.fetchingThumbnail) return
      link.fetchingThumbnail = undefined
      if (!part.data.length || part.data.length > THUMBNAIL_LIMIT || !this.files?.saveThumbnail?.(part.name, part.data)) link.noThumbnail.add(part.name)
      else this.events.fileArrived?.(part.name)
      this.fetchFiles()
    } else if (kind === Kind.Document) {
      if (!link.joining) return
      link.joining = false
      this.library.join(A.load(new Uint8Array(body)))
      link.state = A.initSyncState()
      this.sendSync(link)
      this.localChange()
      this.fetchFiles()
    } else if (kind === Kind.Sync && !link.joining) {
      const before = A.getHeads(this.library.doc())
      const [doc, state] = A.receiveSyncMessage(this.library.doc(), link.state, new Uint8Array(body))
      link.state = state
      const changed = A.getHeads(doc).join() !== before.join()
      this.library.update(doc, changed)
      this.sendSync(link)
      if (changed) this.fetchFiles()
      if (changed) for (const other of this.links.values()) if (other !== link && other.trusted && !other.joining) this.sendSync(other)
    }
  }

  private sendSync(link: Link) {
    const [state, message] = A.generateSyncMessage(this.library.doc(), link.state)
    link.state = state
    if (message) link.channel.send(Kind.Sync, message)
  }

  // MARK: Pairing

  private maybePaired(id: string, link: Link) {
    if (!link.confirmedHere || !link.confirmedThere || link.trusted) return
    clearTimeout(link.timer)
    link.trusted = true
    this.peers = [...this.peers.filter(p => p.id !== id), { id, name: link.channel.peer.name, key: link.channel.peer.key.toString('base64') }]
    this.events.peers(this.peers)
    this.events.pairingEnded(id, true)
    this.events.connections(this.connected)
    this.fetchFiles()
    // The device that asked joins the other's library; the other just starts syncing.
    if (link.outgoing) {
      link.joining = true
      link.channel.control({ type: 'send-document' })
    }
  }

  private endPairing(id: string, link: Link, paired: boolean, wrongCode = false) {
    clearTimeout(link.timer)
    if (this.links.get(id) === link && !paired) this.links.delete(id)
    this.events.pairingEnded(id, paired, wrongCode)
    // Closed after the event, so the hang-up isn't reported as a second ending; the last message goes out first.
    if (!paired) setTimeout(() => link.channel.close(), 50)
  }
}
