import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import {
  BoardSection, CanvasItem, FontSpecimen, Moodboard, Point, Project, Rect, Stroke, TextSize, UUID, isVideo, moodboardOf, projectAddToPalette, textPoints, uuid,
} from '../shared/model'
import {
  Alignment, Corner, addSpecimens, addSwatches, align, arrangeLines, autoArrange, bringToFront, contentAspect, corners, distribute, drawStroke, eraseAt, expandGroups,
  fitting, group, intersects, itemAsset, itemBounds, itemRotation, offsetRect, openSpot, placement, recolor, removeItems, resizeFromCorner, resizeTurned, rect, rh, rw, rx, ry,
  scaleRange, sendToBack, snapRect, toCanvas, toScreen, ungroup, unionRects, updateItem, zoomed, midX, midY,
} from '../shared/board'
import { pinterestCandidates } from '../shared/web'
import { announce, edit, navigate } from './store'
import { Icon, IconButton, MenuItem, MenuButton, useContextMenu, setUI, FloatingBar, ColorRow } from './ui'
import { Imported, assetUrl, chooseAndImport, importDrop, importFiles, importWeb } from './media'
import { DrawBar, eraserRadius, getTools, useTools } from './DrawBar'
import { paintStrokes } from './strokes'
import { measureText, useFont } from './fonts'
import { pickFromScreen } from './colours'
import { exportSection } from './exporting'

type Gesture =
  | { kind: 'pan'; start: Point; offset: Point }
  | { kind: 'marquee'; start: Point; base: Set<UUID> }
  | { kind: 'move'; start: Point; ids: UUID[]; frames: Map<UUID, Rect>; moved: boolean }
  | { kind: 'resize'; id: UUID; corner: Corner; start: Point; frame: Rect }
  | { kind: 'rotate'; id: UUID }
  | { kind: 'draw'; stroke: Stroke; start: Point }
type Override = { frame: Rect; rotation?: number }

const sampleText = 'The quick brown fox jumps over the lazy dog'
const textFont = 'var(--font)'

function findBoard(lib: { projects: Project[] }, projectID: UUID, sectionID: UUID): Moodboard | undefined {
  const s = lib.projects.find(p => p.id === projectID)?.sections.find(x => x.id === sectionID)
  return s ? moodboardOf(s) : undefined
}

/** Adds font specimens to a typography board, from the sheets that pick fonts. */
export function addFonts(projectID: UUID, sectionID: UUID, faces: { postScript: string; family: string; style: string; path?: string }[]) {
  edit(lib => {
    const m = findBoard(lib, projectID, sectionID)
    if (!m) return
    const list: FontSpecimen[] = faces.map(f => ({ ...f, sample: sampleText, points: 36 }))
    const known = new Set(m.items.flatMap(i => ('font' in i.content ? [i.content.font._0.postScript] : [])))
    const fresh = list.filter(f => !known.has(f.postScript))
    const lowest = m.items.reduce((y, i) => Math.max(y, ry(i.frame) + rh(i.frame)), 0)
    const origin: Point = m.items.length ? [Math.min(...m.items.map(i => rx(i.frame))), lowest + 24] : openSpot(m)
    addSpecimens(m, fresh, origin)
  })
  announce(`Added ${faces.length} font${faces.length === 1 ? '' : 's'}`)
}

export function MoodboardView({ project, section, board }: { project: Project; section: BoardSection; board: Moodboard }) {
  const typography = board.purpose === 'typography'
  const root = useRef<HTMLDivElement>(null)
  const [size, setSize] = useState<[number, number]>([800, 600])
  const [view, setView] = useState(board.viewport)
  const [sel, setSel] = useState<Set<UUID>>(new Set())
  const [over, setOverState] = useState<Map<UUID, Override>>(new Map())
  const overRef = useRef<Map<UUID, Override>>(new Map())
  const setOver = (m: Map<UUID, Override>) => { overRef.current = m; setOverState(m) }
  const [marquee, setMarquee] = useState<Rect>()
  const [guides, setGuides] = useState<{ v?: number; h?: number }>({})
  const [editing, setEditing] = useState<{ kind: 'text' | 'note'; id: UUID }>()
  const [dropping, setDropping] = useState(false)
  const [drawing, setDrawing] = useState(false)
  const [live, setLive] = useState<Stroke>()
  const gesture = useRef<Gesture | undefined>(undefined)
  const sketch = useRef<UUID | undefined>(undefined)
  const space = useRef(false)
  const viewTimer = useRef<number | undefined>(undefined)
  const tools = useTools()
  const menu = useContextMenu()

  const mutate = useCallback((fn: (m: Moodboard) => void, coalesce?: string) =>
    edit(lib => { const m = findBoard(lib, project.id, section.id); if (m) fn(m) }, { coalesce }), [project.id, section.id])

  useLayoutEffect(() => {
    const el = root.current!
    const measure = () => setSize([el.clientWidth, el.clientHeight])
    measure()
    const ro = new ResizeObserver(measure)
    ro.observe(el)
    return () => ro.disconnect()
  }, [])

  const commitView = (v: typeof view) => {
    setView(v)
    window.clearTimeout(viewTimer.current)
    viewTimer.current = window.setTimeout(() => navigate(lib => { const m = findBoard(lib, project.id, section.id); if (m) m.viewport = v }), 350)
  }

  const items = board.items
  const byId = new Map(items.map(i => [i.id, i]))
  const shown = (i: CanvasItem): CanvasItem => { const o = over.get(i.id); return o ? { ...i, frame: o.frame, rotation: o.rotation ?? i.rotation } : i }
  const local = (e: { clientX: number; clientY: number }): Point => { const r = root.current!.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top] }
  const canvasPoint = (e: { clientX: number; clientY: number }) => toCanvas(view, local(e))
  const centre = (): Point => toCanvas(view, [size[0] / 2, size[1] / 2])
  const latest = useRef({ view, sel, items, editing, drawing })
  latest.current = { view, sel, items, editing, drawing }

  // Wheel: scroll to pan, pinch (or Ctrl) to zoom.
  useEffect(() => {
    const el = root.current!
    const wheel = (e: WheelEvent) => {
      e.preventDefault()
      const { view: v } = latest.current
      const r = el.getBoundingClientRect()
      if (e.ctrlKey || e.metaKey) commitView(zoomed(v, v.scale * Math.exp(-e.deltaY * 0.01), [e.clientX - r.left, e.clientY - r.top]))
      else commitView({ ...v, offset: [v.offset[0] - e.deltaX, v.offset[1] - e.deltaY] })
    }
    el.addEventListener('wheel', wheel, { passive: false })
    return () => el.removeEventListener('wheel', wheel)
  }, [])

  // MARK: Adding things

  const addImported = (list: Imported[], at: Point) => {
    if (!list.length) return
    const frames = placement(list.map(i => i.asset), at)
    const ids = new Set<UUID>()
    mutate(m => list.forEach((it, k) => { const id = uuid(); ids.add(id); m.items.push({ id, content: { image: { _0: it.asset } }, frame: frames[k], note: '' }) }))
    setSel(ids)
  }
  const addText = (at: Point, text = '') => {
    const id = uuid()
    const width = 240
    mutate(m => m.items.push({ id, content: { text: { _0: text, _1: 'medium' } }, frame: rect(at[0] - width / 2, at[1] - 16, width, measureText(text, textPoints.medium, width)), note: '' }))
    setSel(new Set([id])); setEditing({ kind: 'text', id })
  }
  const addMedia = async () => addImported(await chooseAndImport('media'), centre())
  const pickColour = async () => {
    const hex = await pickFromScreen()
    if (hex) { mutate(m => { addSwatches(m, [hex], centre()) }); announce(`Added ${hex}`) }
    else if (!window.EyeDropper) announce('The colour picker is not available here')
  }

  // Paste, and the keyboard.
  useEffect(() => {
    const typing = (t: EventTarget | null) => t instanceof HTMLInputElement || t instanceof HTMLTextAreaElement || (t as HTMLElement)?.isContentEditable
    const paste = async (e: ClipboardEvent) => {
      if (typing(e.target) || document.querySelector('.scrim')) return
      const files = [...(e.clipboardData?.files ?? [])]
      const text = e.clipboardData?.getData('text/plain')?.trim()
      if (files.length) { e.preventDefault(); addImported(await importFiles(files), centre()) }
      else if (text && /^https:\/\/\S+$/.test(text) && /\.(png|jpe?g|gif|webp|avif|mp4|webm)(\?|$)/i.test(text)) { e.preventDefault(); addImported(await importWeb([{ urls: pinterestCandidates(text), info: { source: text } }]), centre()) }
      else if (text) { e.preventDefault(); addText(centre(), text) }
    }
    const down = (e: KeyboardEvent) => {
      if (e.code === 'Space' && !typing(e.target)) { space.current = true; if (e.target === document.body) e.preventDefault() }
      if (typing(e.target) || document.querySelector('.scrim')) return
      const { sel: s, items: all } = latest.current
      const mod = e.ctrlKey || e.metaKey
      const key = e.key.toLowerCase()
      if (key === 'escape') { if (latest.current.drawing) setDrawing(false); else setSel(new Set()) }
      else if ((key === 'delete' || key === 'backspace') && s.size) { e.preventDefault(); mutate(m => removeItems(m, expandGroups(m, s))); setSel(new Set()) }
      else if (mod && key === 'a') { e.preventDefault(); setSel(new Set(all.map(i => i.id))) }
      else if (mod && key === 'g' && s.size) { e.preventDefault(); mutate(m => (e.shiftKey ? ungroup(m, s) : group(m, s))) }
      else if (mod && key === '0') { e.preventDefault(); fit() }
      else if (mod && (key === '=' || key === '+')) { e.preventDefault(); zoomBy(1.25) }
      else if (mod && key === '-') { e.preventDefault(); zoomBy(0.8) }
      else if (e.key.startsWith('Arrow') && s.size) {
        e.preventDefault()
        const step = e.shiftKey ? 10 : 1
        const d: Point = [e.key === 'ArrowLeft' ? -step : e.key === 'ArrowRight' ? step : 0, e.key === 'ArrowUp' ? -step : e.key === 'ArrowDown' ? step : 0]
        mutate(m => { for (const id of expandGroups(m, s)) updateItem(m, id, i => { i.frame = offsetRect(i.frame, d[0], d[1]) }) }, 'nudge')
      }
    }
    const up = (e: KeyboardEvent) => { if (e.code === 'Space') space.current = false }
    addEventListener('paste', paste); addEventListener('keydown', down); addEventListener('keyup', up)
    return () => { removeEventListener('paste', paste); removeEventListener('keydown', down); removeEventListener('keyup', up) }
  }, [mutate])

  const fit = () => {
    const { items: all } = latest.current
    commitView(all.length ? fitting(unionRects(all.map(itemBounds)), [root.current!.clientWidth, root.current!.clientHeight]) : { offset: [0, 0], scale: 1 })
  }
  const zoomBy = (factor: number) => { const { view: v } = latest.current; commitView(zoomed(v, v.scale * factor, [size[0] / 2, size[1] / 2])) }

  // MARK: Pointer gestures

  const onPointerDown = (e: React.PointerEvent) => {
    const target = e.target as HTMLElement
    if (target.closest('.floating-bar, .draw-bar, .menu, .popover, textarea, input')) return
    try { root.current!.setPointerCapture(e.pointerId) } catch { /* not an active pointer */ }
    const p = local(e), cp = toCanvas(view, p)
    if (e.button === 1 || space.current) { gesture.current = { kind: 'pan', start: p, offset: view.offset }; return }
    if (e.button !== 0) return
    if (drawing) {
      const t = getTools()
      if (t.mode === 'eraser') { gesture.current = { kind: 'draw', stroke: { id: uuid(), tool: 'pen', color: '', width: 0, points: [] }, start: cp }; mutate(m => eraseAt(m, cp, eraserRadius / view.scale), 'erase'); return }
      const stroke: Stroke = { id: uuid(), tool: t.mode, color: t.color, width: t.width / view.scale, points: [cp] }
      gesture.current = { kind: 'draw', stroke, start: cp }; setLive(stroke); return
    }
    const handle = target.closest<HTMLElement>('[data-handle]')?.dataset.handle
    if (handle && sel.size === 1) {
      const id = [...sel][0], item = byId.get(id)!
      gesture.current = handle === 'rotate' ? { kind: 'rotate', id } : { kind: 'resize', id, corner: handle as Corner, start: cp, frame: item.frame }
      return
    }
    const id = target.closest<HTMLElement>('[data-item]')?.dataset.item
    if (id) {
      let next = sel
      if (e.shiftKey) { next = new Set(sel); if (next.has(id)) next.delete(id); else next.add(id) }
      else if (!sel.has(id)) next = new Set([id])
      setSel(next)
      const ids = [...expandGroups({ items } as Moodboard, next)]
      gesture.current = { kind: 'move', start: cp, ids, frames: new Map(ids.map(i => [i, byId.get(i)!.frame])), moved: false }
      return
    }
    if (!e.shiftKey) setSel(new Set())
    setEditing(undefined)
    gesture.current = { kind: 'marquee', start: p, base: e.shiftKey ? sel : new Set() }
  }

  const onPointerMove = (e: React.PointerEvent) => {
    const g = gesture.current
    if (!g) return
    const p = local(e), cp = toCanvas(view, p)
    if (g.kind === 'pan') commitView({ ...view, offset: [g.offset[0] + p[0] - g.start[0], g.offset[1] + p[1] - g.start[1]] })
    else if (g.kind === 'marquee') {
      const r = rect(Math.min(p[0], g.start[0]), Math.min(p[1], g.start[1]), Math.abs(p[0] - g.start[0]), Math.abs(p[1] - g.start[1]))
      setMarquee(r)
      const tl = toCanvas(view, [rx(r), ry(r)])
      const area = rect(tl[0], tl[1], rw(r) / view.scale, rh(r) / view.scale)
      const hit = items.filter(i => intersects(itemBounds(i), area)).map(i => i.id)
      setSel(new Set([...g.base, ...hit]))
    } else if (g.kind === 'move') {
      let dx = cp[0] - g.start[0], dy = cp[1] - g.start[1]
      if (!g.moved && Math.hypot(dx, dy) * view.scale < 3) return
      g.moved = true
      const moving = unionRects(g.ids.map(id => itemBounds({ ...byId.get(id)!, frame: g.frames.get(id)! })))
      const others = items.filter(i => !g.ids.includes(i.id)).map(itemBounds)
      if (!e.altKey) {
        const snap = snapRect(offsetRect(moving, dx, dy), others, 6 / view.scale)
        dx += snap.dx; dy += snap.dy; setGuides({ v: snap.vertical, h: snap.horizontal })
      }
      setOver(new Map(g.ids.map(id => [id, { frame: offsetRect(g.frames.get(id)!, dx, dy) }])))
    } else if (g.kind === 'resize') {
      const item = byId.get(g.id)!
      const delta: [number, number] = [cp[0] - g.start[0], cp[1] - g.start[1]]
      let f = itemRotation(item) ? resizeTurned(g.frame, g.corner, delta, itemRotation(item)) : resizeFromCorner(g.frame, g.corner, delta)
      if ('text' in item.content) {
        const w = Math.max(rw(f), 60)
        f = rect(g.corner.endsWith('Left') ? rx(g.frame) + rw(g.frame) - w : rx(f), ry(g.frame), w, measureText(item.content.text._0, textPoints[item.content.text._1], w))
      }
      setOver(new Map([[g.id, { frame: f }]]))
    } else if (g.kind === 'rotate') {
      const item = byId.get(g.id)!
      let deg = (Math.atan2(cp[1] - midY(item.frame), cp[0] - midX(item.frame)) * 180) / Math.PI + 90
      if (e.shiftKey) deg = Math.round(deg / 15) * 15
      deg = ((deg % 360) + 360) % 360
      setOver(new Map([[g.id, { frame: item.frame, rotation: deg }]]))
    } else if (g.kind === 'draw') {
      if (getTools().mode === 'eraser') { mutate(m => eraseAt(m, cp, eraserRadius / view.scale), 'erase'); return }
      const pts = g.stroke.points
      const last = pts[pts.length - 1]
      if (g.stroke.tool === 'line' || g.stroke.tool === 'arrow') g.stroke = { ...g.stroke, points: [pts[0], cp] }
      else if (Math.hypot(cp[0] - last[0], cp[1] - last[1]) * view.scale >= 1.5) g.stroke = { ...g.stroke, points: [...pts, cp] }
      setLive(g.stroke)
    }
  }

  const onPointerUp = () => {
    const g = gesture.current
    gesture.current = undefined
    setMarquee(undefined); setGuides({})
    if (!g) return
    if (g.kind === 'move' && g.moved) {
      const o = overRef.current
      mutate(m => { for (const [id, v] of o) updateItem(m, id, i => { i.frame = v.frame }) })
    } else if (g.kind === 'resize' || g.kind === 'rotate') {
      const o = overRef.current
      mutate(m => { for (const [id, v] of o) updateItem(m, id, i => {
        i.frame = v.frame
        if (g.kind === 'rotate') { if (Math.round(v.rotation ?? 0) % 360 === 0) delete i.rotation; else i.rotation = Math.round((v.rotation ?? 0) * 10) / 10 }
        if (g.kind === 'resize' && 'text' in i.content) i.content = { text: { _0: i.content.text._0, _1: i.content.text._1 } }
      }) })
    } else if (g.kind === 'draw') {
      const stroke = g.stroke
      if (stroke.points.length) {
        if (stroke.points.length === 1) stroke.points = [stroke.points[0], [stroke.points[0][0] + 0.01, stroke.points[0][1]]]
        mutate(m => { sketch.current = drawStroke(m, stroke, sketch.current) })
      }
      setLive(undefined)
    }
    setOver(new Map())
  }

  const onDoubleClick = (e: React.MouseEvent) => {
    if (drawing || (e.target as HTMLElement).closest('.floating-bar, textarea, input')) return
    const id = (e.target as HTMLElement).closest<HTMLElement>('[data-item]')?.dataset.item
    const item = id ? byId.get(id) : undefined
    if (item && 'text' in item.content) setEditing({ kind: 'text', id: item.id })
    else if (item) setEditing({ kind: 'note', id: item.id })
    else addText(canvasPoint(e))
  }

  // MARK: Drops

  const onDragOver = (e: React.DragEvent) => { e.preventDefault(); setDropping(true) }
  const onDrop = async (e: React.DragEvent) => {
    e.preventDefault(); setDropping(false)
    const at = canvasPoint(e)
    addImported(await importDrop(e.dataTransfer), at)
  }

  // MARK: Context menu

  const contextFor = (e: React.MouseEvent) => {
    const id = (e.target as HTMLElement).closest<HTMLElement>('[data-item]')?.dataset.item
    if (!id) return menu.open(e, [
      { label: 'Add Images or Videos…', onClick: addMedia }, { label: 'Add Text', onClick: () => addText(canvasPoint(e)) },
      { label: 'Pick Colour from Screen…', onClick: pickColour }, { label: '', divider: true },
      { label: 'Select All', onClick: () => setSel(new Set(items.map(i => i.id))) }, { label: 'Fit All', onClick: fit },
    ])
    const ids = sel.has(id) ? sel : new Set([id])
    if (!sel.has(id)) setSel(ids)
    const all = expandGroups({ items } as Moodboard, ids)
    const one = ids.size === 1 ? byId.get(id)! : undefined
    const asset = one && itemAsset(one)
    const swatch = one && 'swatch' in one.content ? one.content.swatch._0 : undefined
    const aligns: [string, Alignment][] = [['Left', 'left'], ['Centre Horizontally', 'centerX'], ['Right', 'right'], ['Top', 'top'], ['Centre Vertically', 'centerY'], ['Bottom', 'bottom']]
    const items2: MenuItem[] = [
      ...(asset ? [
        { label: 'Colours from Image…', onClick: () => setUI({ palette: { asset, sectionID: section.id, itemID: id } }) },
        ...(!isVideo(asset) ? [{ label: 'Crop…', onClick: () => setUI({ crop: { sectionID: section.id, itemID: id } }) }] : []),
        { label: 'Info & Tags…', onClick: () => setUI({ info: asset }) }, { label: '', divider: true },
      ] : []),
      ...(swatch ? [{ label: 'Add to Palette', onClick: () => { edit(l => { const p = l.projects.find(x => x.id === project.id); if (p) projectAddToPalette(p, [swatch]) }); announce(`Added ${swatch} to the palette`) } }, { label: '', divider: true }] : []),
      { label: one?.note ? 'Edit Note' : 'Add Note', onClick: () => setEditing({ kind: 'note', id }) },
      { label: 'Bring to Front', onClick: () => mutate(m => bringToFront(m, all)) }, { label: 'Send to Back', onClick: () => mutate(m => sendToBack(m, all)) },
      { label: 'Rotate 90°', onClick: () => mutate(m => { for (const i of m.items) if (all.has(i.id)) { const r = ((i.rotation ?? 0) + 90) % 360; if (r) i.rotation = r; else delete i.rotation } }) },
      { label: 'Reset Rotation', disabled: ![...all].some(i => itemRotation(byId.get(i)!)), onClick: () => mutate(m => { for (const i of m.items) if (all.has(i.id)) delete i.rotation }) },
      { label: '', divider: true },
      { label: 'Group', disabled: ids.size < 2, onClick: () => mutate(m => group(m, ids)) },
      { label: 'Ungroup', disabled: ![...all].some(i => byId.get(i)?.groupID), onClick: () => mutate(m => ungroup(m, all)) },
      { label: 'Align', disabled: all.size < 2, items: aligns.map(([label, edge]) => ({ label, onClick: () => mutate(m => align(m, all, edge)) })) },
      { label: 'Distribute', disabled: all.size < 3, items: [{ label: 'Horizontally', onClick: () => mutate(m => distribute(m, all, 'horizontal')) }, { label: 'Vertically', onClick: () => mutate(m => distribute(m, all, 'vertical')) }] },
      { label: 'Arrange in Rows', disabled: all.size < 2, onClick: () => mutate(m => autoArrange(m, all)) },
      { label: '', divider: true },
      { label: 'Delete', danger: true, onClick: () => { mutate(m => removeItems(m, all)); setSel(new Set()) } },
    ]
    menu.open(e, items2)
  }

  // MARK: Rendering

  const selected = items.filter(i => sel.has(i.id)).map(shown)
  const single = selected.length === 1 && !drawing ? selected[0] : undefined
  const textSel = selected.filter(i => 'text' in i.content)
  const colourable = selected.filter(i => 'text' in i.content || 'drawing' in i.content)
  const dots = view.scale > 0.3 ? 24 * view.scale : 0

  return (
    <div ref={root} className={`mood ${drawing ? 'drawing' : ''}`} tabIndex={-1}
      style={{ backgroundImage: dots ? 'radial-gradient(circle, var(--dot) 1px, transparent 1.3px)' : 'none', backgroundSize: `${dots}px ${dots}px`, backgroundPosition: `${view.offset[0]}px ${view.offset[1]}px` }}
      onPointerDown={onPointerDown} onPointerMove={onPointerMove} onPointerUp={onPointerUp} onPointerCancel={onPointerUp}
      onDoubleClick={onDoubleClick} onContextMenu={contextFor}
      onDragOver={onDragOver} onDragLeave={() => setDropping(false)} onDrop={onDrop}>
      <div className="mood-world" style={{ transform: `translate(${view.offset[0]}px, ${view.offset[1]}px) scale(${view.scale})` }}>
        {items.map(raw => {
          const item = shown(raw)
          return <ItemView key={item.id} item={item} scale={view.scale} picked={sel.has(item.id)}
            editing={editing?.kind === 'text' && editing.id === item.id}
            onText={text => mutate(m => updateItem(m, item.id, i => {
              if (!('text' in i.content)) return
              i.content = { text: { _0: text, _1: i.content.text._1 } }
              i.frame = rect(rx(i.frame), ry(i.frame), rw(i.frame), measureText(text, textPoints[i.content.text._1], rw(i.frame)))
            }), `text-${item.id}`)}
            onDone={() => {
              setEditing(undefined)
              const t = 'text' in raw.content ? raw.content.text._0 : undefined
              if (t !== undefined && !t.trim()) { mutate(m => removeItems(m, new Set([raw.id]))); setSel(new Set()) }
            }} />
        })}
      </div>

      <div className="mood-over">
        {guides.v !== undefined && <i className="guide v" style={{ left: guides.v * view.scale + view.offset[0] }} />}
        {guides.h !== undefined && <i className="guide h" style={{ top: guides.h * view.scale + view.offset[1] }} />}
        {selected.map(item => <Outline key={item.id} item={item} view={view} handles={item === single} />)}
        {items.filter(i => i.note || (editing?.kind === 'note' && editing.id === i.id)).map(raw => {
          const item = shown(raw)
          const r = toScreen(view, item.frame)
          const isEditing = editing?.kind === 'note' && editing.id === item.id
          if (!isEditing && view.scale < 0.35) return null
          return (
            <div key={item.id} className="item-note" style={{ left: rx(r), top: ry(r) + rh(r) + 6, width: Math.max(rw(r), 140) }}>
              {isEditing
                ? <input autoFocus placeholder="Note" defaultValue={item.note} onBlur={e => { setEditing(undefined); const v = e.target.value; mutate(m => updateItem(m, item.id, i => { i.note = v })) }}
                    onKeyDown={e => { if (e.key === 'Enter' || e.key === 'Escape') e.currentTarget.blur() }} />
                : <span>{item.note}</span>}
            </div>
          )
        })}
        {marquee && <div className="marquee" style={{ left: rx(marquee), top: ry(marquee), width: rw(marquee), height: rh(marquee) }} />}
        <LiveStroke stroke={live} view={view} size={size} />
      </div>

      {!items.length && !drawing && (
        <div className="empty-hint">{typography ? 'Add fonts from a folder, your files, or the ones installed' : 'Drop images or videos here'}
          <small>{typography ? 'Then drag, arrange and compare them' : 'Paste, double-click to write, or use the bar below'}</small></div>
      )}
      {dropping && <div className="drop-ring" />}

      {drawing && <div className="floating-bar top draw"><DrawBar done={() => setDrawing(false)} /></div>}
      {!drawing && selected.length > 0 && (textSel.length > 0 || colourable.length > 0) && (
        <FloatingBar className="top">
          {textSel.length > 0 && (['small', 'medium', 'large'] as TextSize[]).map(s => {
            const on = textSel.every(i => 'text' in i.content && i.content.text._1 === s)
            return <button key={s} className={`bar-pill ${on ? 'sel' : ''}`} onClick={() => mutate(m => { for (const i of m.items) if (sel.has(i.id) && 'text' in i.content) {
              i.content = { text: { _0: i.content.text._0, _1: s } }
              i.frame = rect(rx(i.frame), ry(i.frame), rw(i.frame), measureText(i.content.text._0, textPoints[s], rw(i.frame))) } })}>{s === 'small' ? 'S' : s === 'medium' ? 'M' : 'L'}</button>
          })}
          {textSel.length > 0 && <span className="sep" />}
          <ColorRow selected={colourable[0]?.color ?? (colourable[0] && 'drawing' in colourable[0].content ? colourable[0].content.drawing._0.strokes[0]?.color : undefined)} onPick={hex => mutate(m => recolor(m, sel, hex))} />
        </FloatingBar>
      )}

      <FloatingBar className="bottom">
        <MenuButton className="bar-pill" title="Add" items={[
          { label: 'Images or Videos…', onClick: addMedia }, { label: 'Text', onClick: () => addText(centre()) }, { label: 'Colour from Screen…', onClick: pickColour },
        ]}><Icon name="plus" size={14} /> Add</MenuButton>
        {typography && <>
          <MenuButton className="bar-pill" title="Fonts" items={[
            { label: 'Fonts from a Folder…', onClick: async () => {
              const folder = await window.studio.chooseFolder()
              if (folder) { const faces = await window.studio.scanFonts(folder); faces.length ? addFonts(project.id, section.id, faces) : announce('No fonts found in that folder') }
            } },
            { label: 'Font Files…', onClick: async () => { const paths = await window.studio.chooseFiles('font'); if (paths.length) addFonts(project.id, section.id, await window.studio.fontFaces(paths)) } },
            { label: 'Installed Fonts…', onClick: () => setUI({ installedFonts: { sectionID: section.id } }) },
          ]}><Icon name="text" size={14} /> Fonts</MenuButton>
          <button className={`bar-pill ${board.lineMode ? 'sel' : ''}`} title="Keep the typefaces in neat lines" onClick={() => mutate(m => { m.lineMode = !m.lineMode; if (m.lineMode) arrangeLines(m) })}>Lines</button>
        </>}
        <button className={`bar-pill ${drawing ? 'sel' : ''}`} title="Sketch on the board" onClick={() => { sketch.current = undefined; setDrawing(d => !d) }}><Icon name="scribble" size={14} /> Sketch</button>
        <MenuButton className="bar-pill" title="Export" items={[{ label: 'Export as PNG…', onClick: () => void exportSection('png') }, { label: 'Export as PDF…', onClick: () => void exportSection('pdf') }]}><Icon name="share" size={14} /></MenuButton>
        <span className="sep" />
        <IconButton name="down" title="Zoom out" onClick={() => zoomBy(0.8)} size={13} className="zoom-out" />
        <button className="bar-pill" title="Fit everything" onClick={fit}>{Math.round(view.scale * 100)}%</button>
        <IconButton name="plus" title="Zoom in" onClick={() => zoomBy(1.25)} size={13} />
      </FloatingBar>
      {menu.element}
      <span hidden>{tools.mode}{scaleRange[0]}</span>
    </div>
  )
}

function Outline({ item, view, handles }: { item: CanvasItem; view: { offset: Point; scale: number }; handles: boolean }) {
  const r = toScreen(view, item.frame)
  return (
    <div className="outline" style={{ left: rx(r), top: ry(r), width: rw(r), height: rh(r), transform: `rotate(${itemRotation(item)}deg)` }}>
      {handles && <>
        {corners.map(c => <b key={c} className={`handle ${c}`} data-handle={c} />)}
        <b className="handle rotate" data-handle="rotate" title="Drag to rotate" />
      </>}
    </div>
  )
}

function LiveStroke({ stroke, view, size }: { stroke?: Stroke; view: { offset: Point; scale: number }; size: [number, number] }) {
  const ref = useRef<HTMLCanvasElement>(null)
  const dpr = window.devicePixelRatio || 1
  useEffect(() => {
    const c = ref.current!, ctx = c.getContext('2d')!
    ctx.setTransform(1, 0, 0, 1, 0, 0)
    ctx.clearRect(0, 0, c.width, c.height)
    if (!stroke) return
    ctx.setTransform(dpr, 0, 0, dpr, view.offset[0] * dpr, view.offset[1] * dpr)
    paintStrokes(ctx, [stroke], view.scale, view.scale)
  }, [stroke, view, dpr])
  return <canvas ref={ref} className="live" width={Math.round(size[0] * dpr)} height={Math.round(size[1] * dpr)} style={{ width: size[0], height: size[1] }} />
}

function ItemView({ item, scale, picked, editing, onText, onDone }: {
  item: CanvasItem; scale: number; picked: boolean; editing: boolean; onText: (t: string) => void; onDone: () => void
}) {
  const [w, h] = item.frame[1]
  return (
    <div className={`mood-item ${picked ? 'picked' : ''}`} data-item={item.id}
      style={{ left: rx(item.frame), top: ry(item.frame), width: w, height: h, transform: item.rotation ? `rotate(${item.rotation}deg)` : undefined }}>
      <Content item={item} scale={scale} editing={editing} onText={onText} onDone={onDone} />
    </div>
  )
}

function Content({ item, scale, editing, onText, onDone }: { item: CanvasItem; scale: number; editing: boolean; onText: (t: string) => void; onDone: () => void }) {
  const [w, h] = item.frame[1]
  const c = item.content
  if ('image' in c) {
    const asset = c.image._0
    const crop = item.crop && rw(item.crop) > 0 && rh(item.crop) > 0 ? item.crop : undefined
    const style: React.CSSProperties = crop
      ? { position: 'absolute', width: w / rw(crop), height: h / rh(crop), left: -rx(crop) * (w / rw(crop)), top: -ry(crop) * (h / rh(crop)), objectFit: 'cover' }
      : { width: '100%', height: '100%', objectFit: 'cover' }
    return (
      <div className="media" style={{ width: w, height: h, aspectRatio: String(contentAspect(item) ?? 1) }}>
        {isVideo(asset)
          ? <video src={assetUrl(asset.fileName)} muted loop playsInline preload="metadata" style={style} draggable={false}
              onMouseEnter={e => void e.currentTarget.play().catch(() => undefined)} onMouseLeave={e => e.currentTarget.pause()} />
          : <img src={assetUrl(asset.fileName)} style={style} draggable={false} alt="" />}
        {isVideo(asset) && <i className="video-badge">▶</i>}
      </div>
    )
  }
  if ('swatch' in c) {
    const hex = c.swatch._0
    const light = (() => { const n = parseInt(hex.slice(1), 16); return 0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255) > 153 })()
    return <div className="swatch" style={{ background: hex, color: light ? '#000' : '#fff' }}>{11 * scale >= 5 && <span style={{ fontSize: 11, padding: 6 }}>{hex}</span>}</div>
  }
  if ('drawing' in c) return <DrawingView drawing={c.drawing._0} w={w} h={h} scale={scale} />
  if ('font' in c) return <SpecimenView specimen={c.font._0} />
  const [text, size] = [c.text._0, c.text._1]
  const style: React.CSSProperties = { fontSize: textPoints[size], color: item.color ?? 'var(--text)' }
  return editing
    ? <textarea className="text-edit" autoFocus style={style} value={text} placeholder="Write something"
        onFocus={e => e.target.setSelectionRange(text.length, text.length)} onChange={e => onText(e.target.value)} onBlur={onDone} onKeyDown={e => { if (e.key === 'Escape') e.currentTarget.blur() }} />
    : <div className="text-item" style={style}>{text}</div>
}

function DrawingView({ drawing, w, h, scale }: { drawing: { size: [number, number]; strokes: Stroke[] }; w: number; h: number; scale: number }) {
  const ref = useRef<HTMLCanvasElement>(null)
  const dpr = window.devicePixelRatio || 1
  const px = Math.max(1, Math.min(4096, Math.round(w * scale * dpr))), py = Math.max(1, Math.min(4096, Math.round(h * scale * dpr)))
  useEffect(() => {
    const ctx = ref.current!.getContext('2d')!
    ctx.clearRect(0, 0, px, py)
    paintStrokes(ctx, drawing.strokes, px / Math.max(drawing.size[0], 1), py / Math.max(drawing.size[1], 1))
  }, [drawing, px, py])
  return <canvas ref={ref} width={px} height={py} style={{ width: w, height: h, display: 'block' }} />
}

function SpecimenView({ specimen }: { specimen: FontSpecimen }) {
  const family = useFont(specimen)
  return (
    <div className="specimen">
      <small>{specimen.family} · {specimen.style}</small>
      <div style={{ fontFamily: family, fontSize: specimen.points, lineHeight: 1.3 }}>{specimen.sample}</div>
    </div>
  )
}
void textFont
