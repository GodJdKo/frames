// Keeps the synced document in step with paired devices over the local network (docs/sync.md).
// It knows nothing of Electron: main.ts gives it the document and is told when another device changed it.

import * as A from '@automerge/automerge'
import { Server, Socket, createServer, connect } from 'node:net'
import { Channel, Control, Identity, Kind, handshake } from './channel'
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

export interface PairingRequest { id: string; name: string; code: string; outgoing: boolean }

export interface EngineEvents {
  /** Someone wants to pair, or this device asked to: show the code and ask the person to confirm. */
  pairing(request: PairingRequest): void
  /** A pairing finished (paired true) or was given up. */
  pairingEnded(id: string, paired: boolean): void
  /** The list of connected devices changed. */
  connections(ids: string[]): void
  /** The list of paired devices changed: save it. */
  peers(peers: Peer[]): void
}

interface Link {
  channel: Channel
  state: A.SyncState
  trusted: boolean
  /** Pairing: what each side confirmed, and whether this side asked (and so joins the other's library). */
  confirmedHere?: boolean
  confirmedThere?: boolean
  outgoing?: boolean
  /** Waiting for the other device's whole library, after pairing from this side. */
  joining?: boolean
  timer?: ReturnType<typeof setTimeout>
}

export class SyncEngine {
  private server?: Server
  private readonly links = new Map<string, Link>()
  private peers: Peer[]

  constructor(private readonly identity: Identity, private readonly library: Library, peers: Peer[], private readonly events: EngineEvents) {
    this.peers = peers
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

  /** Connects to a device seen on the network. `pairing` asks to pair with it; otherwise it must be paired already. */
  connect(host: string, port: number, id: string, pairing = false) {
    if (this.links.has(id)) return
    if (!pairing && !this.isPaired(id)) return
    const socket = connect({ host, port })
    socket.on('error', () => socket.destroy())
    this.accept(socket, pairing)
  }

  /** The person confirmed (or refused) the code shown for a pairing. */
  confirm(id: string, yes: boolean) {
    const link = this.links.get(id)
    if (!link || link.trusted) return
    if (!yes) return this.endPairing(id, link, false)
    link.confirmedHere = true
    link.channel.control({ type: 'paired' })
    this.maybePaired(id, link)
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

  private async accept(socket: Socket, pairing: boolean) {
    let channel: Channel
    try { channel = await handshake(socket, this.identity) } catch { return }
    const id = channel.peer.id
    const known = this.peers.find(p => p.id === id)
    if (this.links.has(id) || (known && known.key !== channel.peer.key.toString('base64'))) return channel.close()
    const link: Link = { channel, state: A.initSyncState(), trusted: !!known }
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
    } else {
      // Someone this device doesn't know: they may only pair, and only with the person's say-so.
      link.outgoing = pairing
      link.timer = setTimeout(() => this.endPairing(id, link, false), 3 * 60_000)
      this.events.pairing({ id, name: channel.peer.name, code: channel.code, outgoing: pairing })
    }
  }

  private receive(id: string, link: Link, kind: Kind, body: Buffer) {
    if (kind === Kind.Control) {
      const message = JSON.parse(body.toString('utf8')) as Control
      if (message.type === 'paired' && !link.trusted) {
        link.confirmedThere = true
        this.maybePaired(id, link)
      } else if (message.type === 'send-document' && link.trusted) {
        link.state = A.initSyncState()
        link.channel.send(Kind.Document, A.save(this.library.doc()))
      }
      return
    }
    if (!link.trusted) throw new Error('not paired')
    if (kind === Kind.Document) {
      if (!link.joining) return
      link.joining = false
      this.library.join(A.load(new Uint8Array(body)))
      link.state = A.initSyncState()
      this.sendSync(link)
      this.localChange()
    } else if (kind === Kind.Sync && !link.joining) {
      const before = A.getHeads(this.library.doc())
      const [doc, state] = A.receiveSyncMessage(this.library.doc(), link.state, new Uint8Array(body))
      link.state = state
      const changed = A.getHeads(doc).join() !== before.join()
      this.library.update(doc, changed)
      this.sendSync(link)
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
    // The device that asked joins the other's library; the other just starts syncing.
    if (link.outgoing) {
      link.joining = true
      link.channel.control({ type: 'send-document' })
    }
  }

  private endPairing(id: string, link: Link, paired: boolean) {
    clearTimeout(link.timer)
    if (!paired) link.channel.close()
    if (this.links.get(id) === link && !paired) this.links.delete(id)
    this.events.pairingEnded(id, paired)
  }
}
