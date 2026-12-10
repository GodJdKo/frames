// The Automerge document that holds the synced library, next to library.json. library.json stays the
// file both apps read; this document is what devices exchange and merge. docs/sync.md describes it.

import * as A from '@automerge/automerge'
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { DeviceState, Json, Op, Tree, diff, emptyDevice, fromTree, isTextPath, toTree } from '../shared/sync/tree'

export type SyncDoc = A.Doc<Tree>

const isObject = (v: unknown): v is Record<string, any> => typeof v === 'object' && v !== null && !Array.isArray(v)

/** Applies operations made on this device. A place whose parent another device deleted is skipped. */
export function applyOps(doc: SyncDoc, ops: Op[]): SyncDoc {
  if (!ops.length) return doc
  return A.change(doc, d => {
    for (const op of ops) {
      let parent: any = d
      for (const key of op.path.slice(0, -1)) {
        parent = isObject(parent) ? parent[key] : undefined
        if (!isObject(parent)) break
      }
      if (!isObject(parent)) continue
      const last = op.path[op.path.length - 1]
      if (op.op === 'del') delete parent[last]
      else if (op.op === 'text' && typeof parent[last] === 'string' && !A.isImmutableString(parent[last])) A.updateText(d, op.path, op.value)
      else parent[last] = toDoc(op.value, op.path)
    }
  })
}

/** A value as Automerge stores it: typed words become collaborative text, every other string a plain value. */
function toDoc(value: Json, path: string[]): any {
  if (typeof value === 'string') return isTextPath(path) ? value : new A.ImmutableString(value)
  if (Array.isArray(value)) return value.map(v => toDoc(v, [...path, '']))
  if (isObject(value)) return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, toDoc(v, [...path, k])]))
  return value
}

function plain(value: any): Json {
  if (A.isImmutableString(value)) return value.toString()
  if (Array.isArray(value)) return value.map(plain)
  if (isObject(value)) return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, plain(v)]))
  return value
}

/** The document as a plain tree. */
export const readTree = (doc: SyncDoc): Tree => plain(A.toJS(doc)) as Tree

/** Brings the document in line with a library read from library.json, as edits made on this device. */
export function absorb(doc: SyncDoc, library: unknown): SyncDoc {
  const current = readTree(doc)
  return applyOps(doc, diff(current, toTree(library, current)))
}

/** Reads and writes Sync/library.automerge and device.json in the data folder. */
export class SyncFiles {
  constructor(private readonly root: string) {}

  get docFile() { return join(this.root, 'Sync', 'library.automerge') }
  get deviceFile() { return join(this.root, 'device.json') }

  loadDoc(): SyncDoc | undefined {
    if (!existsSync(this.docFile)) return undefined
    return A.load<Tree>(new Uint8Array(readFileSync(this.docFile)))
  }

  saveDoc(doc: SyncDoc) {
    mkdirSync(join(this.root, 'Sync'), { recursive: true })
    const tmp = this.docFile + '.tmp'
    writeFileSync(tmp, A.save(doc))
    renameSync(tmp, this.docFile)
  }

  loadDevice(): DeviceState {
    try {
      const raw = JSON.parse(readFileSync(this.deviceFile, 'utf8'))
      return { ...emptyDevice(), ...raw }
    } catch { return emptyDevice() }
  }

  saveDevice(state: DeviceState) {
    const tmp = this.deviceFile + '.tmp'
    writeFileSync(tmp, JSON.stringify(state, null, 2))
    renameSync(tmp, this.deviceFile)
  }
}

export const newDoc = (): SyncDoc => A.init<Tree>()
export const mergeDocs = (a: SyncDoc, b: SyncDoc): SyncDoc => A.merge(A.clone(a), b)

/**
 * This device joins another device's library: `theirs` is that library's document. What this device had
 * is added to it, never taken away from it: projects, templates and file details that the other library
 * lacks are added, and where both have the same project this device's version is written over theirs.
 */
export function joinLibrary(theirs: SyncDoc, mine: any): SyncDoc {
  const combined = fromTree(readTree(theirs)) as any
  const byID = <T extends { id: string }>(list: T[] | undefined, extra: T[] | undefined) => {
    const out = [...(list ?? [])]
    for (const item of extra ?? []) {
      const i = out.findIndex(x => x.id === item.id)
      if (i >= 0) out[i] = item; else out.push(item)
    }
    return out
  }
  combined.projects = byID(combined.projects, mine?.projects)
  const templates = byID(combined.templates, mine?.templates)
  if (templates.length) combined.templates = templates
  const info = { ...(combined.info ?? {}), ...(mine?.info ?? {}) }
  if (Object.keys(info).length) combined.info = info
  return absorb(theirs, combined)
}
