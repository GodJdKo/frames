// The library as the sync layer sees it. docs/sync.md describes this shape; the Mac app
// (SyncTree.swift) builds exactly the same tree, operations and order keys.
//
// - Lists of things with an `id` become maps keyed by that id, each element carrying its place in `~order`.
// - What only matters to one device (the selected project and section, where each moodboard is scrolled)
//   is left out and kept in a DeviceState instead.
// - Everything else keeps the JSON shape that library.json has.

import { assignOrder } from './order'

export type Json = null | boolean | number | string | Json[] | { [key: string]: Json }
export type Tree = { [key: string]: Json }

export const ORDER = '~order'
/** Fields that hold a list of elements with ids. They become maps keyed by id. */
export const KEYED = new Set(['projects', 'sections', 'frames', 'items', 'templates', 'categories', 'colors', 'strokes'])
/** Words people type. Two devices editing one of these at once are merged letter by letter; any other value is taken whole. */
export const TEXT_FIELDS = new Set(['name', 'note', 'title', 'author', 'sample', 'scene'])
export const isTextPath = (path: string[]) => {
  const last = path[path.length - 1]
  return TEXT_FIELDS.has(last) || (last === '_0' && path[path.length - 2] === 'text')
}

export interface Viewport { offset: [number, number]; scale: number }
export interface DeviceState {
  selectedProjectID?: string
  /** Section open in each project. */
  sections: Record<string, string>
  /** Where each moodboard is scrolled and zoomed, by section. */
  viewports: Record<string, Viewport>
}
export const emptyDevice = (): DeviceState => ({ sections: {}, viewports: {} })

/** Parts of the document the library itself doesn't hold. They are carried over untouched. */
export const DOCUMENT_ONLY = ['assets']

const isObject = (v: unknown): v is { [key: string]: Json } => typeof v === 'object' && v !== null && !Array.isArray(v)
const clone = <T>(v: T): T => (v === undefined ? v : JSON.parse(JSON.stringify(v)))

// MARK: Library <-> tree

/** The library as a tree, reusing the order keys of `base` (the tree as it was) wherever the order still holds. */
export function toTree(library: unknown, base?: Tree): Tree {
  const lib = clone(library) as { [key: string]: Json }
  delete lib.selectedProjectID
  for (const p of (lib.projects as Json[] | undefined) ?? []) {
    if (!isObject(p)) continue
    delete p.selectedSectionID
    for (const s of (p.sections as Json[] | undefined) ?? []) {
      const board = isObject(s) && isObject(s.content) && isObject(s.content.moodboard) ? s.content.moodboard._0 : undefined
      if (isObject(board)) delete board.viewport
    }
  }
  const tree = keyLists(lib, base) as Tree
  for (const key of DOCUMENT_ONLY) if (base && base[key] !== undefined) tree[key] = clone(base[key])
  return tree
}

function keyLists(value: Json, base: Json | undefined): Json {
  if (Array.isArray(value)) return value.map(v => keyLists(v, undefined))
  if (!isObject(value)) return value
  const out: { [key: string]: Json } = {}
  const old = isObject(base) ? base : {}
  for (const [key, v] of Object.entries(value)) {
    if (KEYED.has(key) && Array.isArray(v)) out[key] = keyedMap(v, old[key])
    else out[key] = keyLists(v, old[key])
  }
  return out
}

function keyedMap(list: Json[], base: Json | undefined): Json {
  const old = isObject(base) ? base : {}
  const previous = new Map<string, string>()
  for (const [id, el] of Object.entries(old)) if (isObject(el) && typeof el[ORDER] === 'string') previous.set(id, el[ORDER] as string)
  const elements = list.filter((el): el is { [key: string]: Json } => isObject(el) && typeof el.id === 'string')
  const seen = new Set<string>()
  const unique = elements.filter(el => !seen.has(el.id as string) && !!seen.add(el.id as string))
  const keys = assignOrder(unique.map(el => el.id as string), previous)
  const out: { [key: string]: Json } = {}
  unique.forEach((el, i) => {
    const id = el.id as string
    const { id: _, ...rest } = el
    out[id] = { ...(keyLists(rest, old[id]) as object), [ORDER]: keys[i] }
  })
  return out
}

/** Back to the library's JSON, with this device's own view state put back in. */
export function fromTree(tree: Tree, device: DeviceState = emptyDevice()): any {
  const lib = unkeyLists(clone(tree)) as any
  for (const key of DOCUMENT_ONLY) delete lib[key]
  const projects: any[] = lib.projects ?? []
  for (const p of projects) {
    const sections: any[] = p.sections ?? []
    const wanted = device.sections[p.id]
    p.selectedSectionID = sections.some(s => s.id === wanted) ? wanted : sections[0]?.id
    for (const s of sections) {
      const board = s.content?.moodboard?._0
      if (board) board.viewport = clone(device.viewports[s.id]) ?? { offset: [0, 0], scale: 1 }
    }
  }
  lib.projects = projects
  if (lib.version === undefined) lib.version = 1
  const selected = projects.some(p => p.id === device.selectedProjectID) ? device.selectedProjectID : projects[0]?.id
  if (selected !== undefined) lib.selectedProjectID = selected
  return lib
}

function unkeyLists(value: Json): Json {
  if (Array.isArray(value)) return value.map(unkeyLists)
  if (!isObject(value)) return value
  const out: { [key: string]: Json } = {}
  for (const [key, v] of Object.entries(value)) {
    if (KEYED.has(key) && isObject(v)) {
      out[key] = Object.entries(v)
        .filter(([, el]) => isObject(el))
        .sort(([ia, a], [ib, b]) => compareOrder(a as Tree, ia, b as Tree, ib))
        .map(([id, el]) => {
          const { [ORDER]: _, ...rest } = el as { [key: string]: Json }
          return { id, ...(unkeyLists(rest) as object) }
        })
    } else out[key] = unkeyLists(v)
  }
  return out
}

/** By order key, then by id when two devices picked the same key. Plain code-unit order, as Swift compares them. */
function compareOrder(a: Tree, ia: string, b: Tree, ib: string): number {
  const ka = String(a[ORDER] ?? ''), kb = String(b[ORDER] ?? '')
  if (ka !== kb) return ka < kb ? -1 : 1
  return ia < ib ? -1 : ia > ib ? 1 : 0
}

/** Device state as the library holds it now. */
export function deviceState(library: any, previous: DeviceState = emptyDevice()): DeviceState {
  const out: DeviceState = { sections: { ...previous.sections }, viewports: { ...previous.viewports } }
  if (library.selectedProjectID) out.selectedProjectID = library.selectedProjectID
  for (const p of library.projects ?? []) {
    if (p.selectedSectionID) out.sections[p.id] = p.selectedSectionID
    for (const s of p.sections ?? []) {
      const board = s.content?.moodboard?._0
      if (board?.viewport) out.viewports[s.id] = clone(board.viewport)
    }
  }
  return out
}

// MARK: Operations

/** A change to one place in the tree. `text` changes a string that already exists there. */
export type Op =
  | { op: 'put'; path: string[]; value: Json }
  | { op: 'del'; path: string[] }
  | { op: 'text'; path: string[]; value: string }

export function equal(a: Json | undefined, b: Json | undefined): boolean {
  if (a === b) return true
  if (typeof a === 'number' && typeof b === 'number') return a === b
  if (Array.isArray(a) && Array.isArray(b)) return a.length === b.length && a.every((v, i) => equal(v, b[i]))
  if (isObject(a) && isObject(b)) {
    const ka = Object.keys(a), kb = Object.keys(b)
    return ka.length === kb.length && ka.every(k => k in b && equal(a[k], b[k]))
  }
  return false
}

/** The operations that turn `from` into `to`, in a stable order (keys sorted). */
export function diff(from: Json | undefined, to: Json | undefined, path: string[] = []): Op[] {
  if (isObject(from) && isObject(to)) {
    const ops: Op[] = []
    for (const key of [...new Set([...Object.keys(from), ...Object.keys(to)])].sort()) {
      if (!(key in to)) ops.push({ op: 'del', path: [...path, key] })
      else if (!(key in from)) ops.push({ op: 'put', path: [...path, key], value: clone(to[key]) })
      else ops.push(...diff(from[key], to[key], [...path, key]))
    }
    return ops
  }
  if (equal(from, to)) return []
  if (to === undefined) return [{ op: 'del', path }]
  if (typeof from === 'string' && typeof to === 'string' && isTextPath(path)) return [{ op: 'text', path, value: to }]
  return [{ op: 'put', path, value: clone(to) }]
}

/** Applies operations to a plain tree. A place whose parent is gone (deleted elsewhere) is skipped. */
export function apply(tree: Tree, ops: Op[]): Tree {
  const out = clone(tree)
  for (const op of ops) {
    let parent: Json = out
    for (const key of op.path.slice(0, -1)) {
      parent = isObject(parent) ? parent[key] : undefined as any
      if (!isObject(parent)) break
    }
    if (!isObject(parent)) continue
    const last = op.path[op.path.length - 1]
    if (op.op === 'del') delete parent[last]
    else parent[last] = clone(op.value)
  }
  return out
}

/**
 * `current` with the change from `from` to `to` replayed on it, but only where `current` still holds what
 * `from` had. Undo uses it so that undoing a step never takes back what another device changed since.
 */
export function rebase(current: Json | undefined, from: Json | undefined, to: Json | undefined): Json | undefined {
  if (equal(from, to)) return current
  if (equal(current, from)) return clone(to)
  if (isObject(current) && isObject(from) && isObject(to)) {
    const out = { ...current }
    for (const key of new Set([...Object.keys(from), ...Object.keys(to)])) {
      const value = rebase(current[key], from[key], to[key])
      if (value === undefined) delete out[key]
      else out[key] = value
    }
    return out
  }
  return current
}
