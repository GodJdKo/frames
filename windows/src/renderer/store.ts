import { tr } from '../shared/i18n'
import { useSyncExternalStore } from 'react'
import {
  Library, Project, BoardSection, addProject, edit as editCopy, emptyLibrary, selectedProject, selectedSection,
} from '../shared/model'
import { Tree, apply, deviceState, diff, fromTree, rebase, toTree } from '../shared/sync/tree'

/** One undoable change: the library just before and just after it. */
interface Step { before: Library; after: Library }

export interface AppState {
  lib: Library
  ready: boolean
  past: Step[]
  future: Step[]
  warning?: string
  notice?: string
  activity?: string
}

let state: AppState = { lib: emptyLibrary(), ready: false, past: [], future: [] }
const listeners = new Set<() => void>()
let coalesceKey: string | undefined
let saveTimer: ReturnType<typeof setTimeout> | undefined
let dirty = false
const historyLimit = 100
/** The library as the synced document last received it (docs/sync.md). */
let savedTree: Tree = {}

function set(next: Partial<AppState>) { state = { ...state, ...next }; listeners.forEach(l => l()) }
export function useApp<T>(select: (s: AppState) => T): T { return useSyncExternalStore(cb => { listeners.add(cb); return () => listeners.delete(cb) }, () => select(state)) }
export const getState = () => state

const same = (a: Library, b: Library) => JSON.stringify(a) === JSON.stringify(b)

function scheduleSave() {
  dirty = true
  clearTimeout(saveTimer)
  saveTimer = setTimeout(flush, 400)
}
export async function flush() {
  clearTimeout(saveTimer)
  if (!dirty || !state.ready) return
  dirty = false
  const tree = toTree(state.lib, savedTree)
  const ops = diff(savedTree, tree)
  savedTree = tree
  try { await window.studio.saveLibrary(state.lib, ops) } catch (e) { warn(tr('Changes could not be saved: {0}', (e as Error).message)) }
}
window.addEventListener('beforeunload', () => { void flush() })
window.addEventListener('blur', () => { void flush() })

export async function boot() {
  const { library, warning, tree: stored } = await window.studio.loadLibrary()
  savedTree = stored ?? {}
  let lib = library ?? emptyLibrary()
  if (!lib.projects.length && !warning) addProject(lib, 'Untitled Project')
  if (!lib.selectedProjectID || !lib.projects.some(p => p.id === lib.selectedProjectID)) lib.selectedProjectID = lib.projects[0]?.id
  set({ lib, ready: true, warning })
  if (!library || diff(savedTree, toTree(lib, savedTree)).length) scheduleSave()
}

/** An undoable change. Consecutive changes with the same `coalesce` key (typing into one field) become one step. */
export function edit(change: (lib: Library) => void, opts: { coalesce?: string } = {}) {
  const next = editCopy(state.lib, change)
  if (same(next, state.lib)) return
  const last = state.past[state.past.length - 1]
  const past = opts.coalesce && opts.coalesce === coalesceKey && last
    ? [...state.past.slice(0, -1), { before: last.before, after: next }]
    : [...state.past, { before: state.lib, after: next }].slice(-historyLimit)
  coalesceKey = opts.coalesce
  set({ lib: next, past, future: [] })
  scheduleSave()
}
/** A change to view state (selection, pan, zoom): saved but not undoable. */
export function navigate(change: (lib: Library) => void) {
  const next = editCopy(state.lib, change)
  if (same(next, state.lib)) return
  coalesceKey = undefined
  set({ lib: next })
  scheduleSave()
}
export function endCoalescing() { coalesceKey = undefined }

/**
 * Replays a step backwards or forwards on the library as it is now. Only what that step changed is
 * touched, so a change that arrived from another device since stays. Where the user is looking stays too.
 */
function replay(from: Library, to: Library): Library {
  const current = toTree(state.lib, savedTree)
  const result = (rebase(current, toTree(from, current), toTree(to, current)) ?? current) as Tree
  return fromTree(result, deviceState(state.lib)) as Library
}
export function undo() {
  const step = state.past[state.past.length - 1]
  if (!step) return
  coalesceKey = undefined
  const lib = replay(step.after, step.before)
  set({ lib, past: state.past.slice(0, -1), future: [...state.future, step] })
  scheduleSave()
}
export function redo() {
  const step = state.future[state.future.length - 1]
  if (!step) return
  coalesceKey = undefined
  const lib = replay(step.before, step.after)
  set({ lib, future: state.future.slice(0, -1), past: [...state.past, step] })
  scheduleSave()
}

/**
 * Another device changed the library. Changes made here and not yet saved are replayed on top, so
 * nothing typed in the last moment is lost; undo history stays and only ever touches its own changes.
 */
export function receiveRemote(remote: Tree) {
  if (!state.ready) return
  const pending = diff(savedTree, toTree(state.lib, savedTree))
  savedTree = remote
  const lib = fromTree(apply(remote, pending), deviceState(state.lib)) as Library
  set({ lib })
  if (pending.length) scheduleSave()
}

export const warn = (text?: string) => set({ warning: text })
let noticeTimer: ReturnType<typeof setTimeout> | undefined
export function announce(text: string) {
  set({ notice: text })
  clearTimeout(noticeTimer)
  noticeTimer = setTimeout(() => set({ notice: undefined }), 2800)
}
export const setActivity = (text?: string) => set({ activity: text })

// Selectors
export const useLibrary = () => useApp(s => s.lib)
export function useProject(): Project | undefined { return useApp(s => selectedProject(s.lib)) }
export function useSection(): { project: Project; section: BoardSection } | undefined {
  return useApp(s => { const p = selectedProject(s.lib); return p ? { project: p, section: selectedSection(p) } : undefined })
}
