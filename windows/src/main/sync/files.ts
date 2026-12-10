// Picture, video, sound and font files between devices (docs/sync.md, "Files"). The document lists each
// file the library uses with its SHA-256 and size; a device that lacks one fetches it from any paired
// device that has it, a piece at a time, and keeps it only if it matches.

import { createHash } from 'node:crypto'
import { closeSync, createReadStream, existsSync, mkdirSync, openSync, readSync, renameSync, rmSync, statSync, writeFileSync, writeSync } from 'node:fs'
import { join } from 'node:path'
import type { FileStore } from './engine'
import type { Json, Op, Tree } from '../../shared/sync/tree'

export interface FileEntry { sha256: string; bytes: number }

const isObject = (v: any): v is Record<string, any> => typeof v === 'object' && v !== null && !Array.isArray(v)
const plainName = (n: string) => !!n && !/[\\/]/.test(n) && !n.startsWith('.') && n !== '..'

/** The file list in a document tree. */
export function fileList(tree: Tree): Record<string, FileEntry> {
  const out: Record<string, FileEntry> = {}
  const list: any = tree.assets
  if (!isObject(list)) return out
  for (const [name, entry] of Object.entries<any>(list)) {
    if (isObject(entry) && typeof entry.sha256 === 'string' && typeof entry.bytes === 'number') out[name] = { sha256: entry.sha256, bytes: entry.bytes }
  }
  return out
}

/** Every file the library refers to, those of `first` (a project id) first. */
export function referencedFiles(tree: Tree, first?: string): string[] {
  const names: string[] = []
  const walk = (v: Json | undefined) => {
    // Pictures shown in notes.
    if (typeof v === 'string' && v.includes('frames-asset:')) for (const m of v.matchAll(/\]\(frames-asset:([A-Za-z0-9][A-Za-z0-9._-]*)/g)) names.push(m[1])
    if (Array.isArray(v)) v.forEach(walk)
    else if (isObject(v)) {
      for (const [key, child] of Object.entries(v)) {
        if (key === 'fileName' && typeof child === 'string') names.push(child)
        else walk(child)
      }
    }
  }
  const projects: Record<string, any> = isObject(tree.projects) ? tree.projects : {}
  if (first && projects[first]) walk(projects[first])
  walk(tree.projects)
  walk(tree.templates)
  return [...new Set(names)]
}

export async function hashFile(path: string): Promise<FileEntry> {
  const hash = createHash('sha256')
  let bytes = 0
  await new Promise<void>((resolve, reject) => {
    createReadStream(path).on('data', chunk => { hash.update(chunk); bytes += chunk.length }).on('end', resolve).on('error', reject)
  })
  return { sha256: hash.digest('hex'), bytes }
}

/** Operations adding files this device has and the list lacks. */
export async function listOwnFiles(tree: Tree, assetsDir: string): Promise<Op[]> {
  const known = fileList(tree)
  const ops: Op[] = []
  if (!isObject(tree.assets)) ops.push({ op: 'put', path: ['assets'], value: {} })
  for (const name of referencedFiles(tree)) {
    const path = join(assetsDir, name)
    if (known[name] || !plainName(name) || !existsSync(path)) continue
    try { ops.push({ op: 'put', path: ['assets', name], value: { ...(await hashFile(path)) } }) } catch { /* unreadable: try again later */ }
  }
  return ops
}

/** Where the thumbnail of a file still to come is kept, in Sync/thumbnails/. */
export const thumbnailPath = (thumbnailsDir: string, name: string) => (plainName(name) ? join(thumbnailsDir, name + '.jpg') : undefined)

/**
 * Files in Assets/, pieces still arriving in Sync/incoming/, thumbnails of files still to come in
 * Sync/thumbnails/ (sent over Bluetooth). `makeThumbnail` makes a small JPEG of a file, when it can.
 */
export class AssetFiles implements FileStore {
  constructor(private readonly assetsDir: string, private readonly incomingDir: string, private readonly tree: () => Tree,
    private readonly selectedProject: () => string | undefined, private readonly thumbnailsDir?: string,
    private readonly makeThumbnail?: (path: string) => Promise<Buffer | undefined>) {}

  async thumbnail(name: string) {
    if (!this.has(name) || !this.makeThumbnail) return undefined
    return this.makeThumbnail(join(this.assetsDir, name))
  }

  hasThumbnail(name: string) {
    const path = this.thumbnailsDir && thumbnailPath(this.thumbnailsDir, name)
    return !path || existsSync(path)
  }

  saveThumbnail(name: string, data: Buffer) {
    const path = this.thumbnailsDir && thumbnailPath(this.thumbnailsDir, name)
    // A JPEG starts FF D8 FF.
    if (!path || data.length < 3 || data[0] !== 0xff || data[1] !== 0xd8 || data[2] !== 0xff) return false
    mkdirSync(this.thumbnailsDir!, { recursive: true })
    writeFileSync(path, data)
    return true
  }

  has(name: string) { return plainName(name) && existsSync(join(this.assetsDir, name)) }

  wanted(): string[] {
    const tree = this.tree()
    const list = fileList(tree)
    return referencedFiles(tree, this.selectedProject()).filter(name => list[name] && plainName(name) && !this.has(name))
  }

  read(name: string, offset: number, length: number) {
    if (!this.has(name)) return undefined
    const path = join(this.assetsDir, name)
    const total = statSync(path).size
    if (offset < 0 || offset > total) return undefined
    const data = Buffer.alloc(Math.min(length, total - offset))
    const fd = openSync(path, 'r')
    try { readSync(fd, data, 0, data.length, offset) } finally { closeSync(fd) }
    return { data, total }
  }

  received(name: string) {
    const path = join(this.incomingDir, name)
    return plainName(name) && existsSync(path) ? statSync(path).size : 0
  }

  write(name: string, offset: number, total: number, data: Buffer): 'more' | 'done' | 'bad' {
    const entry = fileList(this.tree())[name]
    if (!entry || !plainName(name) || entry.bytes !== total) return 'bad'
    mkdirSync(this.incomingDir, { recursive: true })
    const path = join(this.incomingDir, name)
    if (offset !== this.received(name)) { rmSync(path, { force: true }); return 'bad' }
    const fd = openSync(path, 'a')
    try { writeSync(fd, data) } finally { closeSync(fd) }
    const size = offset + data.length
    if (size < total) return 'more'
    const hash = createHash('sha256')
    const fd2 = openSync(path, 'r')
    try {
      const chunk = Buffer.alloc(1 << 20)
      let at = 0, n = 0
      while ((n = readSync(fd2, chunk, 0, chunk.length, at)) > 0) { hash.update(chunk.subarray(0, n)); at += n }
    } finally { closeSync(fd2) }
    if (size !== total || hash.digest('hex') !== entry.sha256) { rmSync(path, { force: true }); return 'bad' }
    renameSync(path, join(this.assetsDir, name))
    const thumbnail = this.thumbnailsDir && thumbnailPath(this.thumbnailsDir, name)
    if (thumbnail) rmSync(thumbnail, { force: true })
    return 'done'
  }
}
