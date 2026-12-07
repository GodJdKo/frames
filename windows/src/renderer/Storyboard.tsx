import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import {
  BoardSection, FrameAspect, FrameSize, Project, Storyboard, StoryboardFrame, UUID, aspectLabel, boardInsert, boardMove, boardRemove, frameWidth, isVideo, scenes,
  shotSummary, storyboardOf, timelineTotal,
} from '../shared/model'
import { BoardLayout, boardLayout, frameAspectValue, gridMetrics, headerHeight, layoutInsertion, noteHeight } from '../shared/board'
import { edit } from './store'
import { Icon, FloatingBar, MenuButton, useContextMenu, setUI } from './ui'
import { assetUrl, chooseAndImport, importDrop } from './media'
import { paintStrokes } from './strokes'
import type { Imported } from './media'
import { exportSection } from './exporting'

const pad = 28

function mutateBoard(projectID: UUID, sectionID: UUID, fn: (b: Storyboard) => void, coalesce?: string) {
  edit(lib => {
    const s = lib.projects.find(p => p.id === projectID)?.sections.find(x => x.id === sectionID)
    const b = s && storyboardOf(s)
    if (b) fn(b)
  }, { coalesce })
}
const duration = (s: number) => `${Math.floor(s / 60)}:${String(Math.round(s % 60)).padStart(2, '0')}`

export function StoryboardView({ project, section, board }: { project: Project; section: BoardSection; board: Storyboard }) {
  const scroller = useRef<HTMLDivElement>(null)
  const [width, setWidth] = useState(900)
  const [sel, setSel] = useState<Set<UUID>>(new Set())
  const [insertAt, setInsertAt] = useState<number>()
  const [dropping, setDropping] = useState(false)
  const menu = useContextMenu()
  const mutate = (fn: (b: Storyboard) => void, coalesce?: string) => mutateBoard(project.id, section.id, fn, coalesce)

  useLayoutEffect(() => {
    const el = scroller.current!
    const measure = () => setWidth(el.clientWidth)
    measure()
    const ro = new ResizeObserver(measure)
    ro.observe(el)
    return () => ro.disconnect()
  }, [])

  const aspect = frameAspectValue(board)
  const grid = gridMetrics(width - pad * 2, frameWidth[board.frameSize], aspect, board.showsNotes ? noteHeight(board) : 0)
  const layout: BoardLayout = boardLayout(grid, board)
  const total = board.frames.length

  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      const t = e.target as HTMLElement
      if (t instanceof HTMLInputElement || t instanceof HTMLTextAreaElement || document.querySelector('.scrim')) return
      if ((e.key === 'Delete' || e.key === 'Backspace') && sel.size) { e.preventDefault(); mutate(b => boardRemove(b, sel)); setSel(new Set()) }
      else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'a') { e.preventDefault(); setSel(new Set(board.frames.map(f => f.id))) }
      else if (e.key === 'Escape') setSel(new Set())
    }
    addEventListener('keydown', key)
    return () => removeEventListener('keydown', key)
  })

  const add = (list: Imported[], at?: number) => {
    if (!list.length) return
    const fresh = list.map(i => i.asset)
    mutate(b => boardInsert(b, fresh, at))
  }
  const point = (e: React.DragEvent): [number, number] => {
    const r = scroller.current!.getBoundingClientRect()
    return [e.clientX - r.left - pad + scroller.current!.scrollLeft, e.clientY - r.top - pad + scroller.current!.scrollTop]
  }
  const onDrop = async (e: React.DragEvent) => {
    e.preventDefault(); setDropping(false)
    const at = layoutInsertion(layout, point(e)); setInsertAt(undefined)
    const text = e.dataTransfer.getData('text/plain')
    if (text.startsWith('frame:')) {
      const id = text.slice(6), from = board.frames.findIndex(f => f.id === id)
      if (from >= 0) mutate(b => boardMove(b, id, from < at ? at - 1 : at))
      return
    }
    add(await importDrop(e.dataTransfer), at)
  }

  const contextFor = (e: React.MouseEvent, frame: StoryboardFrame, index: number) => {
    const ids = sel.has(frame.id) ? sel : new Set([frame.id])
    if (!sel.has(frame.id)) setSel(ids)
    const on = (fn: (f: StoryboardFrame) => void) => mutate(b => { for (const f of b.frames) if (ids.has(f.id)) fn(f) })
    menu.open(e, [
      { label: 'Shot Details…', onClick: () => setUI({ shot: { sectionID: section.id, frameID: frame.id } }) },
      { label: 'Sketch on Frame…', onClick: () => setUI({ sketch: { sectionID: section.id, frameID: frame.id } }) },
      { label: 'Info & Tags…', onClick: () => setUI({ info: frame.asset }) },
      ...(!isVideo(frame.asset) ? [{ label: 'Colours from Image…', onClick: () => setUI({ palette: { asset: frame.asset, sectionID: section.id } }) }] : []),
      { label: '', divider: true },
      frame.scene === undefined
        ? { label: 'Start a New Scene Here', onClick: () => mutate(b => { b.frames[index].scene = `Scene ${scenes(b).length + 1}` }) }
        : { label: 'Remove Scene Heading', onClick: () => mutate(b => { delete b.frames[index].scene }) },
      { label: frame.showsWholeImage ? 'Fill the Frame' : 'Show Whole Image', onClick: () => on(f => { f.showsWholeImage = !f.showsWholeImage }) },
      { label: 'Clear Sketch', disabled: !frame.strokes?.length, onClick: () => on(f => { delete f.strokes }) },
      { label: '', divider: true },
      { label: 'Move to Start', disabled: index === 0, onClick: () => mutate(b => boardMove(b, frame.id, 0)) },
      { label: 'Move to End', disabled: index === total - 1, onClick: () => mutate(b => boardMove(b, frame.id, total - 1)) },
      { label: '', divider: true },
      { label: ids.size > 1 ? `Delete ${ids.size} Frames` : 'Delete Frame', danger: true, onClick: () => { mutate(b => boardRemove(b, ids)); setSel(new Set()) } },
    ])
  }

  const chooseSoundtrack = async () => {
    const [path] = await window.studio.chooseFiles('audio')
    if (!path) return
    const stored = await window.studio.storeFile(path)
    const title = (stored.original || path).split(/[\\/]/).pop()!.replace(/\.[^.]+$/, '')
    mutate(b => { b.soundtrack = { fileName: stored.fileName, title } })
  }
  const sizes: [FrameSize, string][] = [['small', 'Small'], ['medium', 'Medium'], ['large', 'Large']]

  return (
    <div className="storyboard">
      <div ref={scroller} className="sb-scroll" onDragOver={e => { e.preventDefault(); setDropping(true); setInsertAt(layoutInsertion(layout, point(e))) }}
        onDragLeave={e => { if (e.currentTarget === e.target) { setDropping(false); setInsertAt(undefined) } }} onDrop={onDrop}
        onPointerDown={e => { if (e.target === e.currentTarget || (e.target as HTMLElement).classList.contains('sb-grid')) setSel(new Set()) }}
        onContextMenu={e => { if (e.target === e.currentTarget || (e.target as HTMLElement).classList.contains('sb-grid')) menu.open(e, [{ label: 'Add Images or Videos…', onClick: async () => add(await chooseAndImport('media')) }]) }}>
        <div className="sb-grid" style={{ margin: pad, height: layout.contentHeight + 90 }}>
          {board.frames.map((frame, index) => {
            const [x, y] = layout.origins[index]
            const header = layout.headers.get(index)
            return (
              <div key={frame.id}>
                {header !== undefined && (
                  <input className="scene-title" style={{ left: 0, top: header, width: width - pad * 2 }} defaultValue={frame.scene} placeholder="Scene"
                    onBlur={e => mutate(b => { b.frames[index].scene = e.target.value })} onKeyDown={e => { if (e.key === 'Enter') e.currentTarget.blur() }} />
                )}
                <Cell frame={frame} index={index} x={x} y={y} grid={grid} showsNotes={board.showsNotes} selected={sel.has(frame.id)}
                  onSelect={shift => setSel(s => { if (!shift) return new Set([frame.id]); const n = new Set(s); n.has(frame.id) ? n.delete(frame.id) : n.add(frame.id); return n })}
                  onNote={note => mutate(b => { b.frames[index].note = note }, `note-${frame.id}`)}
                  onContext={e => contextFor(e, frame, index)}
                  onOpen={() => setUI({ present: { from: index, sectionID: section.id } })} />
              </div>
            )
          })}
          {insertAt !== undefined && total > 0 && (() => {
            const i = Math.min(insertAt, total)
            const [ox, oy] = i < total ? layout.origins[i] : [layout.origins[total - 1][0] + grid.cellWidth + grid.spacing, layout.origins[total - 1][1]]
            return <i className="insert-mark" style={{ left: ox - grid.spacing / 2 - 1, top: oy, height: grid.imageHeight }} />
          })()}
        </div>
        {!total && <div className="empty-hint">Drop images or videos here<small>They become frames, in order</small></div>}
      </div>
      {dropping && <div className="drop-ring" />}

      <FloatingBar className="bottom">
        <button className="bar-pill" onClick={async () => add(await chooseAndImport('media'))}><Icon name="plus" size={14} /> Add</button>
        <MenuButton className="bar-pill" title="Frame shape" items={(Object.keys(aspectLabel) as FrameAspect[]).map(a => ({ label: aspectLabel[a], checked: board.aspect === a, onClick: () => mutate(b => { b.aspect = a }) }))}>{aspectLabel[board.aspect]}</MenuButton>
        <MenuButton className="bar-pill" title="Frame size" items={sizes.map(([k, label]) => ({ label, checked: board.frameSize === k, onClick: () => mutate(b => { b.frameSize = k }) }))}><Icon name="grid" size={14} /></MenuButton>
        <button className={`bar-pill ${board.showsNotes ? 'sel' : ''}`} title="Show notes under the frames" onClick={() => mutate(b => { b.showsNotes = !b.showsNotes })}>Notes</button>
        <MenuButton className="bar-pill" title="Soundtrack" items={board.soundtrack
          ? [{ label: board.soundtrack.title, disabled: true }, { label: 'Change…', onClick: chooseSoundtrack }, { label: 'Remove', danger: true, onClick: () => mutate(b => { delete b.soundtrack }) }]
          : [{ label: 'Choose a Soundtrack…', onClick: chooseSoundtrack }]}><Icon name="music" size={14} /></MenuButton>
        <MenuButton className="bar-pill" title="Export" items={[{ label: 'Export as PDF…', onClick: () => void exportSection('pdf') }, { label: 'Animatic video (MP4)…', onClick: () => void exportSection('mp4') }, { label: 'Shot list (CSV)…', onClick: () => void exportSection('csv') }]}><Icon name="share" size={14} /></MenuButton>
        <span className="sep" />
        <span className="bar-pill" title="Total running time">{total} frame{total === 1 ? '' : 's'} · {duration(timelineTotal(board))}</span>
        <button className="bar-pill" disabled={!total} title="Present full screen" onClick={() => setUI({ present: { from: Math.max(0, board.frames.findIndex(f => sel.has(f.id))), sectionID: section.id } })}><Icon name="play" size={13} /> Present</button>
      </FloatingBar>
      {menu.element}
    </div>
  )
}

function Cell({ frame, index, x, y, grid, showsNotes, selected, onSelect, onNote, onContext, onOpen }: {
  frame: StoryboardFrame; index: number; x: number; y: number; grid: ReturnType<typeof gridMetrics>; showsNotes: boolean; selected: boolean
  onSelect: (shift: boolean) => void; onNote: (n: string) => void; onContext: (e: React.MouseEvent) => void; onOpen: () => void
}) {
  const canvas = useRef<HTMLCanvasElement>(null)
  const dpr = window.devicePixelRatio || 1
  useEffect(() => {
    const c = canvas.current
    if (!c) return
    const ctx = c.getContext('2d')!
    ctx.clearRect(0, 0, c.width, c.height)
    if (frame.strokes?.length) paintStrokes(ctx, frame.strokes, c.width, c.height)
  }, [frame.strokes, grid.cellWidth, grid.imageHeight, dpr])
  const info = frame.shot ? shotSummary(frame.shot) : ''
  return (
    <div className={`cell ${selected ? 'picked' : ''}`} style={{ left: x, top: y, width: grid.cellWidth }} draggable
      onDragStart={e => { e.dataTransfer.setData('text/plain', `frame:${frame.id}`); e.dataTransfer.effectAllowed = 'move' }}
      onPointerDown={e => { if (!(e.target as HTMLElement).closest('textarea') && e.button === 0) onSelect(e.shiftKey || e.ctrlKey || e.metaKey) }}
      onDoubleClick={e => { if (!(e.target as HTMLElement).closest('textarea')) onOpen() }} onContextMenu={onContext}>
      <div className="frame-image" style={{ height: grid.imageHeight }}>
        {isVideo(frame.asset)
          ? <video src={assetUrl(frame.asset.fileName)} muted loop playsInline preload="metadata" draggable={false} style={{ objectFit: frame.showsWholeImage ? 'contain' : 'cover' }}
              onMouseEnter={e => void e.currentTarget.play().catch(() => undefined)} onMouseLeave={e => e.currentTarget.pause()} />
          : <img src={assetUrl(frame.asset.fileName)} draggable={false} alt="" style={{ objectFit: frame.showsWholeImage ? 'contain' : 'cover' }} />}
        {!!frame.strokes?.length && <canvas ref={canvas} width={Math.round(grid.cellWidth * dpr)} height={Math.round(grid.imageHeight * dpr)} style={{ width: '100%', height: '100%' }} />}
        <span className="frame-number">{String(index + 1).padStart(2, '0')}</span>
      </div>
      {showsNotes && (
        <div className="frame-note" style={{ height: grid.cellHeight - grid.imageHeight }}>
          <textarea placeholder="Note" defaultValue={frame.note} rows={2} onChange={e => onNote(e.target.value)} />
          {info && <small>{info}</small>}
        </div>
      )}
    </div>
  )
}
void headerHeight
