// The window's areas, as on the Mac: one area, or a split into two smaller layouts. Any area can
// show any kind: a board, the notes, or Research. Named layouts (presets) switch between them.
// Kept with the app's settings, in the same shape the Mac keeps them (AreaLayout.swift).

export type AreaKind = 'board' | 'browse' | 'notes'
/** `locked` keeps Research where it is: it can't be dragged, and layouts leave it on its side. */
export interface Area { id: string; kind: AreaKind; sectionID?: string; locked?: boolean }
export type AreaAxis = 'horizontal' | 'vertical'
/** `fraction` is the share of the first part, left or top. */
export type AreaNode =
  | { leaf: { _0: Area } }
  | { split: { id: string; axis: AreaAxis; fraction: number; first: AreaNode; second: AreaNode } }
export interface LayoutPreset { id: string; name: string; root: AreaNode }

const newID = () => crypto.randomUUID().toUpperCase()
export const leaf = (kind: AreaKind, sectionID?: string): AreaNode => ({ leaf: { _0: { id: newID(), kind, ...(sectionID ? { sectionID } : {}) } } })
export const split = (axis: AreaAxis, fraction: number, first: AreaNode, second: AreaNode): AreaNode =>
  ({ split: { id: newID(), axis, fraction, first, second } })

export function leaves(n: AreaNode): Area[] {
  return 'leaf' in n ? [n.leaf._0] : [...leaves(n.split.first), ...leaves(n.split.second)]
}

/** Replaces the area `id` with `node`. */
export function replacing(n: AreaNode, id: string, node: AreaNode): AreaNode {
  if ('leaf' in n) return n.leaf._0.id === id ? node : n
  return { split: { ...n.split, first: replacing(n.split.first, id, node), second: replacing(n.split.second, id, node) } }
}

/** Without the area `id`: its neighbour takes its room. Undefined when this is that area. */
export function removing(n: AreaNode, id: string): AreaNode | undefined {
  if ('leaf' in n) return n.leaf._0.id === id ? undefined : n
  const a = removing(n.split.first, id)
  if (!a) return n.split.second
  const b = removing(n.split.second, id)
  if (!b) return n.split.first
  return { split: { ...n.split, first: a, second: b } }
}

export function settingFraction(n: AreaNode, id: string, value: number): AreaNode {
  if ('leaf' in n) return n
  return { split: { ...n.split, fraction: n.split.id === id ? value : n.split.fraction,
    first: settingFraction(n.split.first, id, value), second: settingFraction(n.split.second, id, value) } }
}

export function updating(n: AreaNode, id: string, change: (a: Area) => Area): AreaNode {
  if ('leaf' in n) return n.leaf._0.id === id ? { leaf: { _0: change({ ...n.leaf._0 }) } } : n
  return { split: { ...n.split, first: updating(n.split.first, id, change), second: updating(n.split.second, id, change) } }
}

/** The same layout with new ids, for a copy that changes on its own. */
export function renewed(n: AreaNode): AreaNode {
  if ('leaf' in n) return { leaf: { _0: { ...n.leaf._0, id: newID() } } }
  return { split: { ...n.split, id: newID(), first: renewed(n.split.first), second: renewed(n.split.second) } }
}

// MARK: Layouts

/** The layouts every window can use, in the order of their shortcuts. */
export const basicLayouts: { name: string; root: AreaNode }[] = [
  { name: 'Single', root: leaf('board') },
  { name: 'Side by Side', root: split('horizontal', 0.5, leaf('board'), leaf('board')) },
  { name: 'Stacked', root: split('vertical', 0.5, leaf('board'), leaf('board')) },
  { name: 'One Large, Two Small', root: split('horizontal', 0.62, leaf('board'), split('vertical', 0.5, leaf('board'), leaf('board'))) },
  { name: 'Grid of Four', root: split('vertical', 0.5, split('horizontal', 0.5, leaf('board'), leaf('board')), split('horizontal', 0.5, leaf('board'), leaf('board'))) },
]

/** The layout without its locked areas, which stay put whatever layout is picked. */
export function unlocked(n: AreaNode): AreaNode | undefined {
  return leaves(n).filter(a => a.locked).reduce<AreaNode | undefined>((node, a) => node && removing(node, a.id), n)
}

type Content = Pick<Area, 'kind' | 'sectionID'>
const sameContent = (a: Content, b: Content) => a.kind === b.kind && a.sectionID === b.sectionID

/** The slots of `shape` filled with `contents` in order, then from `spare`. An area already showing
 *  the same thing moves to its new place with its id, so what is in it is not loaded again. */
function fill(shape: AreaNode, contents: Content[], spare: Content[], old: Area[]): AreaNode {
  const unused = [...old]
  let next = 0, extra = 0
  const walk = (n: AreaNode): AreaNode => {
    if ('split' in n) return split(n.split.axis, n.split.fraction, walk(n.split.first), walk(n.split.second))
    const want = contents[next++] ?? spare[extra++] ?? { kind: 'board' as const }
    const i = unused.findIndex(a => sameContent(a, want))
    if (i >= 0) return { leaf: { _0: unused.splice(i, 1)[0] } }
    return leaf(want.kind, want.sectionID)
  }
  return walk(shape)
}

/** Where the area is in a window of size one by one. */
export function areaRects(n: AreaNode, x = 0, y = 0, w = 1, h = 1): { id: string; x: number; y: number; w: number; h: number }[] {
  if ('leaf' in n) return [{ id: n.leaf._0.id, x, y, w, h }]
  const { axis, fraction: f, first, second } = n.split
  return axis === 'horizontal'
    ? [...areaRects(first, x, y, w * f, h), ...areaRects(second, x + w * f, y, w * (1 - f), h)]
    : [...areaRects(first, x, y, w, h * f), ...areaRects(second, x, y + h * f, w, h * (1 - f))]
}

/** The window rearranged as `layout`. With `keeping`, the layout shows what is on screen now (Research
 *  last, so it lands on the right); without, it shows what was saved in it. A locked area keeps its side. */
export function arranged(current: AreaNode, layout: AreaNode, keeping: boolean, spare: Content[] = []): AreaNode {
  const all = leaves(current), locked = all.find(a => a.locked), free = all.filter(a => !a.locked)
  const contents = keeping ? [...free.filter(a => a.kind !== 'browse'), ...free.filter(a => a.kind === 'browse')] : leaves(layout)
  const tree = fill(layout, contents, spare, free)
  if (!locked) return tree
  // A locked Research replaces whatever Research the layout has.
  const rest = leaves(tree).filter(a => a.kind === 'browse').reduce<AreaNode | undefined>((n, a) => n && removing(n, a.id), tree)
  const kept: AreaNode = { leaf: { _0: locked } }
  if (!rest) return kept
  const r = areaRects(current).find(a => a.id === locked.id)!
  const tall = r.h > 0.99, wide = r.w > 0.99
  const axis: AreaAxis = wide && !tall ? 'vertical' : 'horizontal'
  const before = axis === 'vertical' ? r.y + r.h / 2 < 0.5 : r.x + r.w / 2 < 0.5
  const size = axis === 'vertical' ? r.h : r.w
  const share = size > 0.99 ? 0.38 : Math.min(Math.max(size, 0.2), 0.6)
  return before ? split(axis, share, kept, rest) : split(axis, 1 - share, rest, kept)
}

/** Two areas in each other's place. A locked one stays where it is. */
export function swapped(n: AreaNode, one: string, two: string): AreaNode {
  const a = leaves(n).find(x => x.id === one), b = leaves(n).find(x => x.id === two)
  if (!a || !b || a.locked || b.locked) return n
  const walk = (m: AreaNode): AreaNode => {
    if ('leaf' in m) return m.leaf._0.id === one ? { leaf: { _0: b } } : m.leaf._0.id === two ? { leaf: { _0: a } } : m
    return { split: { ...m.split, first: walk(m.split.first), second: walk(m.split.second) } }
  }
  return walk(n)
}

/** A layout read back from storage, or undefined when it doesn't hold together. */
export function validNode(n: unknown, depth = 0): n is AreaNode {
  if (!n || typeof n !== 'object' || depth > 32) return false
  const o = n as Record<string, any>
  if (o.leaf) { const a = o.leaf._0; return !!a && typeof a.id === 'string' && ['board', 'browse', 'notes'].includes(a.kind) }
  if (o.split) {
    const s = o.split
    return typeof s.id === 'string' && (s.axis === 'horizontal' || s.axis === 'vertical') && typeof s.fraction === 'number'
      && validNode(s.first, depth + 1) && validNode(s.second, depth + 1)
  }
  return false
}
