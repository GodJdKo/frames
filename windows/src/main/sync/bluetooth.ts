// Bluetooth LE between Frames devices (docs/sync.md, "Bluetooth"). Electron can't be a GATT server, so a
// small helper (windows/ble, frames-ble.exe) does the Bluetooth part; this side drives it with one JSON
// object per line and gets each link as a byte stream, which carries the same channel as TCP.

import { ChildProcess, spawn } from 'node:child_process'
import { existsSync } from 'node:fs'
import { createInterface } from 'node:readline'
import { Duplex } from 'node:stream'

/** One link's bytes over Bluetooth. Files don't travel this way (Channel.carriesFiles). */
export class BluetoothStream extends Duplex {
  readonly bluetooth = true
  constructor(private readonly sendBytes: (data: Buffer) => void, private readonly closeLink: () => void) { super() }
  override _read() {}
  override _write(chunk: Buffer, _encoding: BufferEncoding, done: (error?: Error | null) => void) {
    this.sendBytes(Buffer.from(chunk))
    done()
  }
  override _destroy(error: Error | null, done: (error?: Error | null) => void) {
    this.closeLink()
    done(error)
  }
}

export interface BluetoothEvents {
  /** The devices in range changed. */
  changed(): void
  /** Another device connected to this one. */
  incoming(stream: BluetoothStream): void
}

type HelperEvent =
  | { ev: 'ready' }
  | { ev: 'off'; reason: string }
  | { ev: 'seen'; id: string; name: string }
  | { ev: 'incoming'; link: number }
  | { ev: 'open'; link: number }
  | { ev: 'data'; link: number; data: string }
  | { ev: 'closed'; link: number }

/** Devices not heard from for this long leave the list. */
const FORGET_AFTER = 30_000

export class Bluetooth {
  /** Frames devices in Bluetooth range, by device id. */
  readonly seen = new Map<string, { name: string; time: number }>()
  /** Why Bluetooth isn't working, if it isn't. */
  off?: string
  private child?: ChildProcess
  private readonly links = new Map<number, BluetoothStream>()
  private next = 1

  constructor(private readonly helper: string, private readonly events: BluetoothEvents) {}

  start(id: string, name: string) {
    if (this.child || !existsSync(this.helper)) return
    const child = spawn(this.helper, [], { stdio: ['pipe', 'pipe', 'ignore'], windowsHide: true })
    this.child = child
    child.on('error', () => this.ended(child))
    child.on('exit', () => this.ended(child))
    child.stdin?.on('error', () => {})
    createInterface({ input: child.stdout! }).on('line', line => {
      try { this.event(JSON.parse(line) as HelperEvent) } catch { /* not a line from the helper */ }
    })
    this.command({ cmd: 'start', id, name })
  }

  stop() {
    const child = this.child
    this.child = undefined
    for (const stream of [...this.links.values()]) stream.destroy()
    this.links.clear()
    child?.stdin?.end()
    child?.kill()
    this.seen.clear()
  }

  /** Opens a link to a device in range. */
  connect(device: string): BluetoothStream | undefined {
    if (!this.child || !this.seen.has(device)) return undefined
    const link = this.next++
    const stream = this.stream(link)
    this.command({ cmd: 'connect', link, device })
    return stream
  }

  /** Forgets devices not heard from for a while, except those in `keep` (connected: they may stop advertising). */
  prune(keep: Set<string>) {
    const now = Date.now()
    let changed = false
    for (const [id, device] of this.seen) {
      if (!keep.has(id) && now - device.time > FORGET_AFTER) { this.seen.delete(id); changed = true }
    }
    if (changed) this.events.changed()
  }

  private stream(link: number) {
    const stream = new BluetoothStream(
      data => this.command({ cmd: 'send', link, data: data.toString('base64') }),
      () => { if (this.links.delete(link)) this.command({ cmd: 'close', link }) },
    )
    this.links.set(link, stream)
    return stream
  }

  private event(message: HelperEvent) {
    switch (message.ev) {
      case 'ready': this.off = undefined; break
      case 'off': this.off = message.reason; break
      case 'seen': {
        const before = this.seen.get(message.id)
        this.seen.set(message.id, { name: message.name, time: Date.now() })
        if (before?.name !== message.name) this.events.changed()
        break
      }
      case 'incoming': this.events.incoming(this.stream(message.link)); break
      case 'data': this.links.get(message.link)?.push(Buffer.from(message.data, 'base64')); break
      case 'closed': {
        const stream = this.links.get(message.link)
        this.links.delete(message.link)
        stream?.destroy()
        break
      }
      // 'open': the helper holds what is sent before the link opens, so nothing to do.
    }
  }

  private command(message: object) {
    const input = this.child?.stdin
    if (input?.writable) input.write(JSON.stringify(message) + '\n')
  }

  private ended(child: ChildProcess) {
    if (this.child !== child) return
    this.child = undefined
    this.off ??= 'stopped'
    for (const stream of [...this.links.values()]) stream.destroy()
    this.links.clear()
    this.seen.clear()
    this.events.changed()
  }
}
