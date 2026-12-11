import * as A from '@automerge/automerge'
import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import { FrameReader, Hello, Kind, Sealer, checkHello, deviceID, frame, handshake, identityFrom, makeHello, newIdentity, sessionKeys } from '../src/main/sync/channel'
import { connect, createServer } from 'node:net'
import { PairingRequest, Peer, SyncEngine } from '../src/main/sync/engine'
import { SyncDoc, absorb, applyOps, joinLibrary, newDoc, readTree } from '../src/main/syncDoc'
import { deviceState, diff, fromTree, toTree } from '../src/shared/sync/tree'
import { createHash, generateKeyPairSync, randomBytes } from 'node:crypto'
import { mkdirSync, mkdtempSync, writeFileSync, existsSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { AssetFiles, listOwnFiles } from '../src/main/sync/files'
import { BluetoothStream } from '../src/main/sync/bluetooth'

/** A JPEG as far as a device checks: it starts FF D8 FF. */
const fakeJPEG = (path: string) => Promise.resolve(Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), Buffer.from(path)]))

const library = () => JSON.parse(readFileSync('tests/fixtures/mac-library.json', 'utf8'))
const until = async (test: () => boolean, ms = 3000) => {
  const end = Date.now() + ms
  while (!test()) { if (Date.now() > end) throw new Error('timed out'); await new Promise(r => setTimeout(r, 10)) }
}

/** One device: its document, its engine, and what it was asked. */
function device(name: string, lib: any) {
  const { identity } = newIdentity(name)
  const root = mkdtempSync(join(tmpdir(), 'frames-sync-'))
  const assets = join(root, 'Assets')
  mkdirSync(assets)
  const d = {
    root,
    assets,
    arrived: [] as string[],
    doc: absorb(newDoc(), lib) as SyncDoc,
    lib,
    requests: [] as PairingRequest[],
    peers: [] as Peer[],
    engine: undefined as unknown as SyncEngine,
    edit(change: (lib: any) => void) {
      const base = readTree(d.doc)
      const next = fromTree(base, deviceState(d.lib))
      change(next)
      d.doc = applyOps(d.doc, diff(base, toTree(next, base)))
      d.engine.localChange()
    },
    names: () => fromTree(readTree(d.doc)).projects.map((p: any) => p.name),
  }
  d.engine = new SyncEngine(identity, {
    doc: () => d.doc,
    update: doc => { d.doc = doc },
    join: theirs => { d.doc = joinLibrary(theirs, fromTree(readTree(d.doc))) },
  }, [], {
    pairing: r => d.requests.push(r),
    pairingEnded: () => {},
    connections: () => {},
    peers: p => { d.peers = p },
    fileArrived: n => d.arrived.push(n),
  }, new AssetFiles(assets, join(root, 'incoming'), () => readTree(d.doc), () => undefined, join(root, 'thumbnails'), fakeJPEG))
  return { d, identity }
}

describe('sync protocol', () => {
  it('keeps a device key across launches', () => {
    const { identity, secret } = newIdentity('Mac')
    expect(identityFrom(secret, 'Mac').publicKey.equals(identity.publicKey)).toBe(true)
    expect(identity.id).toBe(deviceID(identity.publicKey))
  })
  it('agrees on keys and on the pairing code from both ends', () => {
    const a = generateKeyPairSync('x25519'), b = generateKeyPairSync('x25519')
    const raw = (k: any) => (k.export({ format: 'der', type: 'spki' }) as Buffer).subarray(12)
    const ka = sessionKeys(a.privateKey, raw(a.publicKey), raw(b.publicKey))
    const kb = sessionKeys(b.privateKey, raw(b.publicKey), raw(a.publicKey))
    expect(ka.code).toBe(kb.code)
    expect(ka.code).toMatch(/^\d{6}$/)
    const sealed = new Sealer(ka.send).seal(Buffer.from('hello'))
    expect(new Sealer(kb.receive).open(sealed).toString()).toBe('hello')
    expect(() => new Sealer(kb.send).open(sealed)).toThrow()
  })
})

describe('handshake', () => {
  it('keeps a message that comes in the same packet as the hello', async () => {
    const server = createServer()
    await new Promise<void>(r => server.listen(0, '127.0.0.1', () => r()))
    const port = (server.address() as any).port
    // A peer that writes its hello and a first message at once, as a fast device on the network may.
    server.on('connection', socket => {
      const { hello, ephemeralPrivate, ephemeral } = makeHello(newIdentity('Fast').identity)
      const reader = new FrameReader(data => {
        const theirs = checkHello(JSON.parse(data.toString('utf8')) as Hello)
        const keys = sessionKeys(ephemeralPrivate, ephemeral, theirs.ephemeral)
        const message = new Sealer(keys.send).seal(Buffer.concat([Buffer.from([Kind.Control]), Buffer.from('{"type":"paired"}')]))
        socket.write(Buffer.concat([frame(Buffer.from(JSON.stringify(hello))), frame(message)]))
      })
      socket.on('data', chunk => reader.push(Buffer.from(chunk)))
    })
    const socket = connect({ host: '127.0.0.1', port })
    try {
      const channel = await handshake(socket, newIdentity('Slow').identity)
      const got: string[] = []
      channel.onMessage = (kind, body) => got.push(`${kind} ${body}`)
      expect(got).toEqual(['2 {"type":"paired"}'])
    } finally { socket.destroy(); server.close() }
  })
})

describe('two devices on one network', () => {
  it('pair, join one library, then follow each other', async () => {
    const lib = library()
    const mac = device('Mac', lib).d
    const other = structuredClone(lib)
    other.projects = [{ ...other.projects[0], id: 'C0FFEE00-0000-4000-8000-000000000001', name: 'Only on the PC' }]
    const pc = device('PC', other).d
    const port = await mac.engine.listen()
    await pc.engine.listen()
    try {
      // The PC asks to pair with the Mac; the Mac shows a code and the person types it on the PC.
      pc.engine.connect('127.0.0.1', port, 'unknown', true)
      await until(() => mac.requests.length === 1 && pc.requests.length === 1)
      expect(mac.requests[0].code).toMatch(/^\d{6}$/)
      expect(pc.requests[0].code).toBe('')
      pc.engine.confirm(pc.requests[0].id, mac.requests[0].code)
      await until(() => mac.peers.length === 1 && pc.peers.length === 1)

      // The PC joined the Mac's library and brought its own project; the Mac gets it too.
      await until(() => mac.names().includes('Only on the PC'))
      expect(pc.names()).toEqual(mac.names())
      expect(mac.names().length).toBe(lib.projects.length + 1)

      // From now on, edits go both ways.
      mac.edit(l => { l.projects[0].name = 'Renamed on the Mac' })
      pc.edit(l => { l.projects[1].color = '#123456' })
      await until(() => pc.names()[0] === 'Renamed on the Mac' && fromTree(readTree(mac.doc)).projects[1].color === '#123456')
      expect(A.getHeads(mac.doc).sort()).toEqual(A.getHeads(pc.doc).sort())
    } finally {
      mac.engine.stop(); pc.engine.stop()
    }
  })
  it('refuses a device that was not paired', async () => {
    const mac = device('Mac', library()).d
    const stranger = device('Stranger', library()).d
    const port = await mac.engine.listen()
    try {
      stranger.engine.connect('127.0.0.1', port, 'x', true)
      await until(() => mac.requests.length === 1)
      mac.engine.confirm(mac.requests[0].id)
      await until(() => mac.engine.connected.length === 0 && stranger.requests.length === 1)
      expect(mac.peers).toEqual([])
    } finally { mac.engine.stop(); stranger.engine.stop() }
  })
})


describe('files', () => {
  it('fetches the files a device lacks, in pieces, and keeps them once they match', async () => {
    const lib = library()
    const mac = device('Mac', lib).d
    const pc = device('PC', lib).d
    // Every file the library uses exists on the Mac: two of them big enough to come in several pieces.
    const names = [...new Set(lib.projects.flatMap((p: any) => p.sections.flatMap((s: any) =>
      (s.content.moodboard?._0.items ?? []).flatMap((i: any) => i.content.image ? [i.content.image._0.fileName] : [])
        .concat((s.content.storyboard?._0.frames ?? []).map((f: any) => f.asset.fileName)))))] as string[]
    expect(names.length).toBeGreaterThan(2)
    names.forEach((n, i) => writeFileSync(join(mac.assets, n), randomBytes(i < 2 ? 1_300_000 : 2000)))
    mac.doc = applyOps(mac.doc, await listOwnFiles(readTree(mac.doc), mac.assets))
    const port = await mac.engine.listen()
    try {
      pc.engine.connect('127.0.0.1', port, 'x', true)
      await until(() => mac.requests.length === 1 && pc.requests.length === 1)
      pc.engine.confirm(pc.requests[0].id, mac.requests[0].code)
      await until(() => names.every(n => existsSync(join(pc.assets, n))), 8000)
      expect(pc.arrived.sort()).toEqual([...names].sort())
    } finally { mac.engine.stop(); pc.engine.stop() }
  }, 20000)
})

describe('file pieces', () => {
  it('throws away a file that does not match its hash, and resumes one cut short', () => {
    const root = mkdtempSync(join(tmpdir(), 'frames-files-'))
    mkdirSync(join(root, 'Assets'))
    const good = randomBytes(1000)
    const sha256 = createHash('sha256').update(good).digest('hex')
    const tree: any = { projects: { P: { sections: { S: { content: { storyboard: { _0: { frames: { F: { asset: { fileName: 'A.png' } } } } } } } } } }, assets: { 'A.png': { sha256, bytes: 1000 } } }
    const files = new AssetFiles(join(root, 'Assets'), join(root, 'incoming'), () => tree, () => undefined)
    expect(files.wanted()).toEqual(['A.png'])
    expect(files.write('A.png', 0, 1000, randomBytes(400))).toBe('more')
    expect(files.received('A.png')).toBe(400)
    expect(files.write('A.png', 400, 1000, randomBytes(600))).toBe('bad')
    expect(files.received('A.png')).toBe(0)
    expect(files.write('A.png', 0, 1000, good.subarray(0, 300))).toBe('more')
    expect(files.write('A.png', 300, 1000, good.subarray(300))).toBe('done')
    expect(files.wanted()).toEqual([])
    expect(files.read('A.png', 0, 10)?.total).toBe(1000)
  })
})

/** Two ends of a Bluetooth link: bytes go across in pieces of 20, later, like over the air. */
function bluetoothLink(): [BluetoothStream, BluetoothStream] {
  const ends: BluetoothStream[] = []
  const across = (to: number) => (data: Buffer) => {
    for (let i = 0; i < data.length; i += 20) {
      const piece = data.subarray(i, i + 20)
      setImmediate(() => ends[to].push(piece))
    }
  }
  ends.push(new BluetoothStream(across(1), () => setImmediate(() => ends[1].destroy())))
  ends.push(new BluetoothStream(across(0), () => setImmediate(() => ends[0].destroy())))
  return [ends[0], ends[1]]
}

describe('two devices over Bluetooth', () => {
  it('pair and sync changes and thumbnails, then fetch the files once on the same network', async () => {
    const lib = library()
    const { d: mac, identity: macIdentity } = device('Mac', lib)
    const pc = device('PC', lib).d
    const names = [...new Set(lib.projects.flatMap((p: any) => p.sections.flatMap((s: any) =>
      (s.content.storyboard?._0.frames ?? []).map((f: any) => f.asset.fileName))))] as string[]
    expect(names.length).toBeGreaterThan(1)
    names.forEach(n => writeFileSync(join(mac.assets, n), randomBytes(3000)))
    mac.doc = applyOps(mac.doc, await listOwnFiles(readTree(mac.doc), mac.assets))
    const [macEnd, pcEnd] = bluetoothLink()
    try {
      mac.engine.incoming(macEnd)
      pc.engine.connectStream(pcEnd, macIdentity.id, true)
      await until(() => mac.requests.length === 1 && pc.requests.length === 1)
      pc.engine.confirm(pc.requests[0].id, mac.requests[0].code)
      await until(() => mac.peers.length === 1 && pc.peers.length === 1)
      expect(pc.engine.overBluetooth(macIdentity.id)).toBe(true)

      mac.edit(l => { l.projects[0].name = 'Renamed over Bluetooth' })
      await until(() => pc.names()[0] === 'Renamed over Bluetooth')

      // Files wait for the network; their thumbnails come over Bluetooth.
      await until(() => names.every(n => existsSync(join(pc.root, 'thumbnails', n + '.jpg'))), 8000)
      expect(names.filter(n => existsSync(join(pc.assets, n)))).toEqual([])

      // Now on the same network: the network connection takes over, and the files come.
      const port = await mac.engine.listen()
      pc.engine.connect('127.0.0.1', port, macIdentity.id)
      await until(() => names.every(n => existsSync(join(pc.assets, n))), 8000)
      expect(pc.engine.overBluetooth(macIdentity.id)).toBe(false)
      expect(names.filter(n => existsSync(join(pc.root, 'thumbnails', n + '.jpg')))).toEqual([])
    } finally { mac.engine.stop(); pc.engine.stop() }
  }, 20000)

  it('closes on the empty frame a Bluetooth server sends to hang up', async () => {
    const [a, b] = bluetoothLink()
    const closed = new Promise<boolean>(r => a.on('close', () => r(true)))
    void handshake(a, newIdentity('Left').identity).catch(() => {})
    b.write(Buffer.alloc(4))
    expect(await closed).toBe(true)
  })
})

describe('pairing code', () => {
  it('a wrong code ends the pairing on both devices', async () => {
    const mac = device('Mac', library()).d
    const pc = device('PC', library()).d
    const port = await mac.engine.listen()
    try {
      pc.engine.connect('127.0.0.1', port, 'x', true)
      await until(() => mac.requests.length === 1 && pc.requests.length === 1)
      const wrong = mac.requests[0].code === '000000' ? '111111' : '000000'
      pc.engine.confirm(pc.requests[0].id, wrong)
      await until(() => mac.engine.connected.length === 0 && pc.engine.connected.length === 0)
      expect(mac.peers).toEqual([])
      expect(pc.peers).toEqual([])
    } finally { mac.engine.stop(); pc.engine.stop() }
  })
})
