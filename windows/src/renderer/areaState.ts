import { tr } from '../shared/i18n'
import { useSyncExternalStore } from 'react'
import {
  Area, AreaAxis, AreaKind, AreaNode, LayoutPreset, arranged, basicLayouts, leaf, leaves, removing, renewed, replacing, settingFraction, split, swapped,
  unlocked, updating, validNode,
} from '../shared/areas'
import { BoardSection, Project, selectSection, selectedSection } from '../shared/model'
import { navigate } from './store'

// The window's areas and saved layouts, kept between launches, like AreaStore on the Mac.

interface State { root: AreaNode; saved: LayoutPreset[]; maximized?: string; lastBoard?: string }
const rootKey = 'frames.areas', savedKey = 'frames.layoutPresets', currentKey = 'frames.layoutPreset'

function load(): State {
  let presets: LayoutPreset[] = [], root: AreaNode | undefined
  try {
    const stored = JSON.parse(localStorage.getItem(savedKey) ?? '[]')
    if (Array.isArray(stored)) presets = stored.filter(p => p && typeof p.id === 'string' && typeof p.name === 'string' && validNode(p.root))
  } catch { /* unreadable: start again */ }
  try { const stored = JSON.parse(localStorage.getItem(rootKey) ?? 'null'); if (validNode(stored)) root = stored } catch { /* as above */ }
  if (root) return { root, saved: presets }
  if (presets.length) {
    // From the layout tabs of earlier versions: the one showing stays on screen, and each becomes a saved layout.
    const current = presets.find(p => p.id === localStorage.getItem(currentKey)) ?? presets[0]
    const plain = (n: AreaNode) => 'leaf' in n && n.leaf._0.kind === 'board' && !n.leaf._0.sectionID
    return { root: current.root, saved: presets.filter(p => !plain(p.root)) }
  }
  root = leaf('board')
  // Research used to be a panel on the right: keep it open if it was.
  try { if (JSON.parse(localStorage.getItem('frames.settings') ?? '{}').showsBrowser) root = split('horizontal', 0.62, root, leaf('browse')) } catch { /* no settings yet */ }
  return { root, saved: [] }
}

let state = load()
const listeners = new Set<() => void>()
function set(next: Partial<State>) {
  state = { ...state, ...next }
  localStorage.setItem(rootKey, JSON.stringify(state.root))
  localStorage.setItem(savedKey, JSON.stringify(state.saved))
  listeners.forEach(l => l())
}
set({})

export const getAreas = () => state
export function useAreas(): State { return useSyncExternalStore(cb => { listeners.add(cb); return () => listeners.delete(cb) }, () => state) }

const root = () => state.root
const setRoot = (node: AreaNode) => set({ root: node })

// MARK: Layouts

/** The section a board area shows: its own, or the one picked in the sidebar. */
export const areaSection = (area: Area, project: Project): BoardSection =>
  project.sections.find(s => s.id === area.sectionID) ?? selectedSection(project)

/** Arranges the window as one of the basic layouts, filling new places with sections not on screen. */
export function applyBasicLayout(index: number, project: Project) {
  const layout = basicLayouts[index]
  if (!layout) return
  const onScreen = new Set(leaves(root()).filter(a => a.kind === 'board').map(a => areaSection(a, project).id))
  const spare: { kind: AreaKind; sectionID?: string }[] = project.sections.filter(s => !onScreen.has(s.id)).map(s => ({ kind: 'board', sectionID: s.id }))
  if (!leaves(root()).some(a => a.kind === 'notes')) spare.push({ kind: 'notes' })
  set({ root: arranged(root(), layout.root, true, spare), maximized: undefined })
}
export function applySavedLayout(id: string) {
  const layout = state.saved.find(p => p.id === id)
  if (layout) set({ root: arranged(root(), layout.root, false), maximized: undefined })
}
/** Ctrl+1 to Ctrl+5 pick a basic layout, Ctrl+6 to Ctrl+9 the first saved ones. */
export function applyLayoutAt(index: number, project: Project) {
  if (index < basicLayouts.length) applyBasicLayout(index, project)
  else applySavedLayout(state.saved[index - basicLayouts.length]?.id ?? '')
}
/** Keeps what is on screen under a name, replacing a saved layout of the same name. False when
 *  there is nothing to keep, because all there is is locked. */
export function saveLayout(name: string): boolean {
  const tree = unlocked(root()), trimmed = name.trim()
  if (!tree || !trimmed) return false
  const old = state.saved.find(p => p.name === trimmed)
  const preset: LayoutPreset = { id: old?.id ?? crypto.randomUUID().toUpperCase(), name: trimmed, root: renewed(tree) }
  set({ saved: old ? state.saved.map(p => (p.id === old.id ? preset : p)) : [...state.saved, preset] })
  return true
}
export const deleteLayout = (id: string) => set({ saved: state.saved.filter(p => p.id !== id) })
export function suggestedLayoutName(): string {
  const names = new Set(state.saved.map(p => p.name))
  let n = state.saved.length + 1
  while (names.has(tr('Layout {0}', n))) n++
  return tr('Layout {0}', n)
}

// MARK: Areas

export const isSingle = () => leaves(root()).length === 1
export const swapAreas = (one: string, two: string) => setRoot(swapped(root(), one, two))
export const toggleLock = (id: string) => setRoot(updating(root(), id, a => { const next: Area = { ...a, locked: !a.locked }; if (!next.locked) delete next.locked; return next }))

/** Halves the area: the new half, right or below, shows the same thing. */
export function splitArea(id: string, axis: AreaAxis) {
  const area = leaves(root()).find(a => a.id === id)
  if (!area) return
  const copy: AreaNode = { leaf: { _0: { ...area, id: crypto.randomUUID().toUpperCase(), locked: undefined } } }
  state = { ...state, maximized: undefined }
  setRoot(replacing(root(), id, split(axis, 0.5, { leaf: { _0: area } }, copy)))
}
/** Joins the area into its neighbour. The last area stays. */
export function closeArea(id: string) {
  const rest = removing(root(), id)
  if (!rest) return
  if (state.maximized === id) state = { ...state, maximized: undefined }
  setRoot(rest)
}
export function setAreaKind(id: string, kind: AreaKind) {
  setRoot(updating(root(), id, a => { const next: Area = { ...a, kind }; if (kind !== 'board') delete next.sectionID; if (kind !== 'browse') delete next.locked; return next }))
}
/** Shows a section in an area, or with no section, whatever the sidebar picks. */
export function setAreaSection(id: string, sectionID?: string) {
  setRoot(updating(root(), id, a => { const next: Area = { ...a, kind: 'board' }; delete next.locked; if (sectionID) next.sectionID = sectionID; else delete next.sectionID; return next }))
}
export function setFraction(splitID: string, fraction: number) { setRoot(settingFraction(root(), splitID, fraction)) }
export function toggleMaximized(id: string) { set({ maximized: state.maximized === id ? undefined : id }) }

function toggleKind(kind: AreaKind, fraction: number) {
  state = { ...state, maximized: undefined }
  const found = leaves(root()).filter(a => a.kind === kind)
  if (!found.length) { setRoot(split('horizontal', fraction, root(), leaf(kind))); return }
  let node = root()
  for (const a of found) node = removing(node, a.id) ?? updating(node, a.id, x => ({ id: x.id, kind: 'board' }))
  setRoot(node)
}
/** Ctrl+Shift+A: closes every Research area, or opens one on the right. */
export const toggleBrowse = () => toggleKind('browse', 0.62)
/** Ctrl+Shift+N: closes every Notes area, or opens one on the right. */
export const toggleNotes = () => toggleKind('notes', 0.62)
/** Makes sure a Notes area is on screen, opening one on the right when there is none. */
export function showNotes() {
  state = { ...state, maximized: undefined }
  if (!leaves(root()).some(a => a.kind === 'notes')) setRoot(split('horizontal', 0.62, root(), leaf('notes')))
  else set({})
}
/** Shows a section in a new area on the right, keeping what is on screen. */
export function openInNewArea(sectionID: string) {
  state = { ...state, maximized: undefined }
  setRoot(split('horizontal', 0.5, root(), leaf('board', sectionID)))
}

/** Makes sure a section picked in the sidebar is on screen: the areas following the sidebar show it already; with none, the first board area switches to it. */
export function reveal(sectionID: string) {
  // Picked in the sidebar: what the browser adds goes there now.
  const last = state.lastBoard
  if (last) set({ lastBoard: undefined })
  const all = leaves(root())
  const showing = (a: Area) => a.kind === 'board' && (!a.sectionID || a.sectionID === sectionID)
  if (all.some(showing)) {
    const max = all.find(a => a.id === state.maximized)
    if (max && !showing(max)) set({ maximized: undefined })
    return
  }
  const target = all.find(a => a.id === active && a.kind === 'board') ?? all.find(a => a.id === last && a.kind === 'board') ?? all.find(a => a.kind === 'board') ?? all.find(a => a.kind !== 'browse') ?? all[0]
  state = { ...state, maximized: undefined }
  setRoot(updating(root(), target.id, a => ({ id: a.id, kind: 'board' })))
}

// MARK: The area being worked in

let active: string | undefined
/** Called when an area is clicked or focused: it takes the keyboard. A board also becomes the one
 *  that follows the sidebar, so its section is the one marked there and the next pick there lands in it;
 *  the other boards keep what they show. */
export function setActiveArea(id: string, project?: Project) {
  active = id
  const all = leaves(root()), area = all.find(a => a.id === id)
  if (!area || area.kind !== 'board') return
  if (id !== state.lastBoard) set({ lastBoard: id })
  if (!project) return
  const shown = areaSection(area, project)
  const others = all.filter(a => a.kind === 'board' && a.id !== id && !project.sections.some(s => s.id === a.sectionID))
  if (area.sectionID || others.length) {
    let tree = root()
    for (const other of others) tree = updating(tree, other.id, a => ({ ...a, sectionID: areaSection(a, project).id }))
    setRoot(updating(tree, id, a => ({ id: a.id, kind: 'board' })))
  }
  if (project.selectedSectionID !== shown.id) navigate(l => { const p = l.projects.find(x => x.id === project.id); if (p) selectSection(p, shown.id) })
}

/** Shows a section in an area picked from its menu. */
export function showInArea(id: string, sectionID: string, project: Project) {
  setAreaSection(id, sectionID)
  setActiveArea(id, project)
}

/** Where the browser adds a pin, block or video: the board area clicked last, else the section open in the sidebar. */
export function addTarget(project: Project, s = state): BoardSection {
  const area = leaves(s.root).find(a => a.id === s.lastBoard && a.kind === 'board')
  return project.sections.find(x => x.id === area?.sectionID) ?? selectedSection(project)
}
/** Whether the board in this area should answer the keyboard: the area last clicked, or with none, the first board. */
export function isActiveArea(id: string | undefined): boolean {
  if (!id) return true
  if (state.maximized) return id === state.maximized
  const all = leaves(root())
  if (all.some(a => a.id === active)) return active === id
  return (all.find(a => a.kind === 'board') ?? all[0])?.id === id
}
