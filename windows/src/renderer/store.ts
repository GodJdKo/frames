import { tr } from '../shared/i18n'
import { useSyncExternalStore } from 'react'
import {
  Library, Project, BoardSection, addProject, edit as editCopy, emptyLibrary, moodboardOf, selectedProject, selectedSection,
} from '../shared/model'

export interface AppState {
  lib: Library
  ready: boolean
  past: Library[]
  future: Library[]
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
  try { await window.studio.saveLibrary(state.lib) } catch (e) { warn(tr('Changes could not be saved: {0}', (e as Error).message)) }
}
window.addEventListener('beforeunload', () => { void flush() })
window.addEventListener('blur', () => { void flush() })

export async function boot() {
  const { library, warning } = await window.studio.loadLibrary()
  let lib = library ?? emptyLibrary()
  if (!lib.projects.length && !warning) addProject(lib, 'Untitled Project')
  if (!lib.selectedProjectID || !lib.projects.some(p => p.id === lib.selectedProjectID)) lib.selectedProjectID = lib.projects[0]?.id
  set({ lib, ready: true, warning })
  if (!library) scheduleSave()
}

/** An undoable change. Consecutive changes with the same `coalesce` key (typing into one field) become one step. */
export function edit(change: (lib: Library) => void, opts: { coalesce?: string } = {}) {
  const next = editCopy(state.lib, change)
  if (same(next, state.lib)) return
  const past = opts.coalesce && opts.coalesce === coalesceKey ? state.past : [...state.past, state.lib].slice(-historyLimit)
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

function restore(snapshot: Library) {
  const now = state.lib
  const result = structuredClone(snapshot)
  for (const p of now.projects) {
    const q = result.projects.find(x => x.id === p.id)
    if (!q) continue
    if (q.sections.some(s => s.id === p.selectedSectionID)) q.selectedSectionID = p.selectedSectionID
    // Which tabs are open is not an edit, so undo leaves it as it is.
    const closed = (p.closedSectionIDs ?? []).filter(c => q.sections.some(s => s.id === c))
    if (closed.length) q.closedSectionIDs = closed; else delete q.closedSectionIDs
    for (const s of p.sections) {
      const m = moodboardOf(s), t = moodboardOf(q.sections.find(x => x.id === s.id) ?? s)
      if (m && t && q.sections.some(x => x.id === s.id)) t.viewport = m.viewport
    }
  }
  if (result.projects.some(p => p.id === now.selectedProjectID)) result.selectedProjectID = now.selectedProjectID
  return result
}
export function undo() {
  const previous = state.past[state.past.length - 1]
  if (!previous) return
  coalesceKey = undefined
  set({ lib: restore(previous), past: state.past.slice(0, -1), future: [...state.future, state.lib] })
  scheduleSave()
}
export function redo() {
  const next = state.future[state.future.length - 1]
  if (!next) return
  coalesceKey = undefined
  set({ lib: restore(next), future: state.future.slice(0, -1), past: [...state.past, state.lib] })
  scheduleSave()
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
