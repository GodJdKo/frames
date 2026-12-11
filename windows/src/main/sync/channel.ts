// An encrypted connection between two Frames devices (docs/sync.md, "Talking to another device").
// The Mac app (SyncChannel.swift) speaks exactly the same protocol.

import {
  KeyObject, createCipheriv, createDecipheriv, createHash, createHmac, createPrivateKey, createPublicKey, diffieHellman,
  generateKeyPairSync, hkdfSync, randomInt, sign, timingSafeEqual, verify,
} from 'node:crypto'
import type { Duplex } from 'node:stream'

export const PROTOCOL = 'frames-sync-1'

// MARK: Keys

const ED_PREFIX = Buffer.from('302a300506032b6570032100', 'hex') // DER header of a raw Ed25519 public key
const X_PREFIX = Buffer.from('302a300506032b656e032100', 'hex') // same for X25519

const rawPublic = (key: KeyObject) => (key.export({ format: 'der', type: 'spki' }) as Buffer).subarray(12)
const edPublic = (raw: Buffer) => createPublicKey({ key: Buffer.concat([ED_PREFIX, raw]), format: 'der', type: 'spki' })
const xPublic = (raw: Buffer) => createPublicKey({ key: Buffer.concat([X_PREFIX, raw]), format: 'der', type: 'spki' })

/** This device's lasting key. Its public half identifies it to the devices it is paired with. */
export interface Identity { id: string; name: string; publicKey: Buffer; privateKey: KeyObject }

/** A short, stable id for a public key: the first 16 bytes of its SHA-256, in hex. */
export const deviceID = (publicKey: Buffer) => createHash('sha256').update(publicKey).digest('hex').slice(0, 32).toUpperCase()

export function newIdentity(name: string): { identity: Identity; secret: Buffer } {
  const { publicKey, privateKey } = generateKeyPairSync('ed25519')
  const pub = rawPublic(publicKey)
  const secret = (privateKey.export({ format: 'der', type: 'pkcs8' }) as Buffer).subarray(16) // raw 32-byte seed
  return { identity: { id: deviceID(pub), name, publicKey: pub, privateKey }, secret }
}

export function identityFrom(secret: Buffer, name: string): Identity {
  const der = Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), secret])
  const privateKey = createPrivateKey({ key: der, format: 'der', type: 'pkcs8' })
  const pub = rawPublic(createPublicKey(privateKey))
  return { id: deviceID(pub), name, publicKey: pub, privateKey }
}

// MARK: Framing

/** Reads length-prefixed frames (4-byte big-endian length) from a byte stream. */
export class FrameReader {
  private buffer = Buffer.alloc(0)
  constructor(private readonly onFrame: (frame: Buffer) => void, private readonly limit = 64 * 1024 * 1024) {}
  push(chunk: Buffer) {
    this.buffer = Buffer.concat([this.buffer, chunk])
    while (this.buffer.length >= 4) {
      const length = this.buffer.readUInt32BE(0)
      if (length > this.limit) throw new Error('frame too large')
      if (this.buffer.length < 4 + length) return
      const frame = this.buffer.subarray(4, 4 + length)
      this.buffer = this.buffer.subarray(4 + length)
      this.onFrame(Buffer.from(frame))
    }
  }
}
export function frame(payload: Buffer): Buffer {
  const head = Buffer.alloc(4)
  head.writeUInt32BE(payload.length)
  return Buffer.concat([head, payload])
}

// MARK: Handshake

/** The first frame each side sends, in clear: who it is, and a fresh key for this connection only. */
export interface Hello { protocol: string; id: string; name: string; key: string; ephemeral: string; signature: string }

export function makeHello(identity: Identity) {
  const { publicKey, privateKey } = generateKeyPairSync('x25519')
  const ephemeral = rawPublic(publicKey)
  const signature = sign(null, Buffer.concat([Buffer.from(PROTOCOL), ephemeral]), identity.privateKey)
  const hello: Hello = {
    protocol: PROTOCOL, id: identity.id, name: identity.name, key: identity.publicKey.toString('base64'),
    ephemeral: ephemeral.toString('base64'), signature: signature.toString('base64'),
  }
  return { hello, ephemeralPrivate: privateKey, ephemeral }
}

/** Checks the other side's hello: its fresh key must be signed by the lasting key it names. */
export function checkHello(hello: Hello): { key: Buffer; ephemeral: Buffer } {
  if (hello.protocol !== PROTOCOL) throw new Error('other version of Frames')
  const key = Buffer.from(hello.key, 'base64'), ephemeral = Buffer.from(hello.ephemeral, 'base64')
  if (key.length !== 32 || ephemeral.length !== 32 || deviceID(key) !== hello.id) throw new Error('bad hello')
  if (!verify(null, Buffer.concat([Buffer.from(PROTOCOL), ephemeral]), edPublic(key), Buffer.from(hello.signature, 'base64'))) {
    throw new Error('bad signature')
  }
  return { key, ephemeral }
}

export interface SessionKeys { send: Buffer; receive: Buffer; code: string }

/** A code to show for pairing: six random digits, never sent; the other device's person types it. */
export const pairingCode = () => String(randomInt(0, 1_000_000)).padStart(6, '0')

/** Proof that the code was typed, tied to this connection (`binding`, its session code), so it can't be replayed. */
export const pairingProof = (code: string, binding: string) =>
  createHmac('sha256', Buffer.from(code, 'utf8')).update(`${PROTOCOL} pair ${binding}`).digest('hex')

export function proofMatches(proof: unknown, code: string, binding: string) {
  if (typeof proof !== 'string') return false
  const want = Buffer.from(pairingProof(code, binding), 'utf8'), got = Buffer.from(proof, 'utf8')
  return want.length === got.length && timingSafeEqual(want, got)
}

/**
 * Keys for this connection from both fresh keys. The side whose fresh key sorts first sends with the first
 * half. `code` is the six digits both screens show when pairing: equal on both only if nobody sits in between.
 */
export function sessionKeys(mine: KeyObject, myEphemeral: Buffer, theirEphemeral: Buffer): SessionKeys {
  const shared = diffieHellman({ privateKey: mine, publicKey: xPublic(theirEphemeral) })
  const first = Buffer.compare(myEphemeral, theirEphemeral) < 0
  const salt = first ? Buffer.concat([myEphemeral, theirEphemeral]) : Buffer.concat([theirEphemeral, myEphemeral])
  const keys = Buffer.from(hkdfSync('sha256', shared, salt, Buffer.from(`${PROTOCOL} keys`), 64))
  const pin = Buffer.from(hkdfSync('sha256', shared, salt, Buffer.from(`${PROTOCOL} code`), 4)).readUInt32BE(0) % 1_000_000
  return {
    send: first ? keys.subarray(0, 32) : keys.subarray(32),
    receive: first ? keys.subarray(32) : keys.subarray(0, 32),
    code: String(pin).padStart(6, '0'),
  }
}

// MARK: Sealed frames

/** ChaCha20-Poly1305, with a counter for nonce: 4 zero bytes, then the frame number, big-endian. */
export class Sealer {
  private count = 0n
  constructor(private readonly key: Buffer) {}
  private nonce() {
    const n = Buffer.alloc(12)
    n.writeBigUInt64BE(this.count++, 4)
    return n
  }
  seal(plain: Buffer): Buffer {
    const c = createCipheriv('chacha20-poly1305', this.key, this.nonce(), { authTagLength: 16 })
    return Buffer.concat([c.update(plain), c.final(), c.getAuthTag()])
  }
  open(sealed: Buffer): Buffer {
    if (sealed.length < 16) throw new Error('short frame')
    const d = createDecipheriv('chacha20-poly1305', this.key, this.nonce(), { authTagLength: 16 })
    d.setAuthTag(sealed.subarray(sealed.length - 16))
    return Buffer.concat([d.update(sealed.subarray(0, sealed.length - 16)), d.final()])
  }
}

/** What a sealed frame carries: its first byte says what the rest is. */
export const enum Kind { Sync = 1, Control = 2, Document = 3, File = 4, Thumbnail = 5 }

export type Control =
  // Pairing: the device that asked sends `proof` that the person typed the code the other device shows;
  // the other answers with a plain 'paired', or 'wrong-code' and hangs up.
  | { type: 'paired'; proof?: string }
  | { type: 'wrong-code' }
  | { type: 'send-document' } // the other side joins this library and wants all of it
  | { type: 'want'; name: string; offset: number } // the next part of a picture or video file
  | { type: 'missing'; name: string } // this side doesn't have that file
  | { type: 'want-thumbnail'; name: string } // a small picture of a file, over Bluetooth while the file can't come

/**
 * A connection after the hello. `onMessage` gets each opened frame. Until `trusted` is set, the other
 * device is only allowed to pair.
 */
export class Channel {
  readonly peer: { id: string; name: string; key: Buffer }
  readonly code: string
  private readonly out: Sealer
  private readonly in: Sealer
  private handler?: (kind: Kind, body: Buffer) => void
  /** Frames that came with the hello, before anyone listened: handed over once someone does. */
  private readonly early: [Kind, Buffer][] = []
  onClose: () => void = () => {}

  set onMessage(handler: (kind: Kind, body: Buffer) => void) {
    this.handler = handler
    for (const [kind, body] of this.early.splice(0)) handler(kind, body)
  }

  constructor(private readonly socket: Duplex, hello: Hello, keys: SessionKeys, peerKey: Buffer) {
    this.peer = { id: hello.id, name: hello.name, key: peerKey }
    this.code = keys.code
    this.out = new Sealer(keys.send)
    this.in = new Sealer(keys.receive)
  }

  receive(sealed: Buffer) {
    const plain = this.in.open(sealed)
    if (plain.length < 1) throw new Error('empty frame')
    if (this.handler) this.handler(plain[0] as Kind, plain.subarray(1))
    else this.early.push([plain[0] as Kind, plain.subarray(1)])
  }

  send(kind: Kind, body: Buffer | Uint8Array) {
    if (this.socket.destroyed) return
    this.socket.write(frame(this.out.seal(Buffer.concat([Buffer.from([kind]), Buffer.from(body)]))))
  }

  control(message: Control) { this.send(Kind.Control, Buffer.from(JSON.stringify(message))) }

  close() { this.socket.destroy() }

  /** Whole files travel only over the local network, not over Bluetooth. */
  get carriesFiles() { return !(this.socket as { bluetooth?: boolean }).bluetooth }
}

/**
 * Runs the handshake on a fresh connection (TCP socket or Bluetooth stream), from either end. Resolves once
 * both hellos are checked.
 */
export function handshake(socket: Duplex, identity: Identity): Promise<Channel> {
  return new Promise((resolve, reject) => {
    const { hello, ephemeralPrivate, ephemeral } = makeHello(identity)
    let channel: Channel | undefined
    const reader = new FrameReader(data => {
      try {
        if (!channel) {
          const theirs = JSON.parse(data.toString('utf8')) as Hello
          const { key, ephemeral: theirEphemeral } = checkHello(theirs)
          if (theirs.id === identity.id) throw new Error('talking to itself')
          channel = new Channel(socket, theirs, sessionKeys(ephemeralPrivate, ephemeral, theirEphemeral), key)
          resolve(channel)
        } else {
          channel.receive(data)
        }
      } catch (e) {
        socket.destroy()
        reject(e)
      }
    })
    socket.on('data', chunk => { try { reader.push(Buffer.from(chunk)) } catch (e) { socket.destroy(); reject(e) } })
    socket.on('close', () => { channel?.onClose(); reject(new Error('closed')) })
    socket.on('error', () => socket.destroy())
    socket.write(frame(Buffer.from(JSON.stringify(hello))))
  })
}

/** A piece of a file: a 2-byte length, a JSON header `{ name, offset, total }`, then the bytes. */
export function filePart(name: string, offset: number, total: number, data: Buffer): Buffer {
  const head = Buffer.from(JSON.stringify({ name, offset, total }))
  const size = Buffer.alloc(2)
  size.writeUInt16BE(head.length)
  return Buffer.concat([size, head, data])
}
export function readFilePart(body: Buffer): { name: string; offset: number; total: number; data: Buffer } {
  const size = body.readUInt16BE(0)
  const head = JSON.parse(body.subarray(2, 2 + size).toString('utf8'))
  if (typeof head.name !== 'string' || !Number.isSafeInteger(head.offset) || !Number.isSafeInteger(head.total)) throw new Error('bad file part')
  return { name: head.name, offset: head.offset, total: head.total, data: body.subarray(2 + size) }
}
