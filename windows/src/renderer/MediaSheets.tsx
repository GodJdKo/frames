import { useEffect, useMemo, useRef, useState } from 'react'
import {
  AssetRef, Stroke, StoryboardFrame, UUID, aspectRatio, frameDuration, infoFor, isVideo, moodboardOf, parseTags, projectAddToPalette, setInfo, shotIsEmpty, storyboardOf,
  uuid, ShotDetails, Library, Project, BoardSection,
} from '../shared/model'
import { addSwatches, rect, rh, rw, rx, ry, strokeTouches } from '../shared/board'
import { announce, edit, useApp } from './store'
import { Sheet, setUI, ColorRow } from './ui'
import { assetUrl } from './media'
import { DrawBar, eraserRadius, getTools } from './DrawBar'
import { paintStrokes } from './strokes'
import { dominantColours } from './colours'

function find(lib: Library, sectionID: UUID): { project: Project; section: BoardSection } | undefined {
  for (const project of lib.projects) { const section = project.sections.find(s => s.id === sectionID); if (section) return { project, section } }
  return undefined
}
const frameOf = (lib: Library, sectionID: UUID, frameID: UUID) => {
  const f = find(lib, sectionID)
  const b = f && storyboardOf(f.section)
  return b?.frames.find(x => x.id === frameID)
}
function editFrame(sectionID: UUID, frameID: UUID, change: (f: StoryboardFrame) => void) {
  edit(lib => { const f = frameOf(lib, sectionID, frameID); if (f) change(f) })
}

// MARK: Information

export function InfoSheet({ asset }: { asset: AssetRef }) {
  const lib = useApp(s => s.lib)
  const current = infoFor(lib, asset)
  const [d, setD] = useState({ source: current.source ?? '', author: current.author ?? '', title: current.title ?? '', tags: (current.tags ?? []).join(', ') })
  const close = () => setUI({ info: undefined })
  const save = () => {
    edit(l => setInfo(l, asset.fileName, { source: d.source.trim() || undefined, author: d.author.trim() || undefined, title: d.title.trim() || undefined, tags: parseTags(d.tags).length ? parseTags(d.tags) : undefined }))
    close()
  }
  const field = (key: keyof typeof d, label: string, placeholder = '') => (
    <label className="field">{label}<input value={d[key]} placeholder={placeholder} onChange={e => setD({ ...d, [key]: e.target.value })} onKeyDown={e => { if (e.key === 'Enter') save() }} /></label>
  )
  return (
    <Sheet title="Info & Tags" onClose={close} width={420} footer={<><button className="btn" onClick={close}>Cancel</button><button className="btn primary" onClick={save}>Save</button></>}>
      {field('title', 'Title')}{field('author', 'Author or credit')}{field('source', 'Source address', 'https://')}{field('tags', 'Tags, separated by commas', 'light, mood, location')}
    </Sheet>
  )
}

// MARK: Shot details

export function ShotSheet({ sectionID, frameID }: { sectionID: UUID; frameID: UUID }) {
  const frame = useApp(s => frameOf(s.lib, sectionID, frameID))
  const [d, setD] = useState({ size: frame?.shot?.size ?? '', lens: frame?.shot?.lens ?? '', movement: frame?.shot?.movement ?? '', duration: frame?.shot?.duration?.toString() ?? '' })
  const close = () => setUI({ shot: undefined })
  const save = () => {
    const seconds = parseFloat(d.duration.replace(',', '.'))
    const shot: ShotDetails = { size: d.size.trim(), lens: d.lens.trim(), movement: d.movement.trim(), duration: Number.isFinite(seconds) && seconds > 0 ? seconds : undefined }
    if (shot.duration === undefined) delete shot.duration
    editFrame(sectionID, frameID, f => { if (shotIsEmpty(shot)) delete f.shot; else f.shot = shot })
    close()
  }
  const text = (key: 'size' | 'lens' | 'movement', label: string, hints: string[]) => (
    <label className="field">{label}<input list={`hint-${key}`} value={d[key]} onChange={e => setD({ ...d, [key]: e.target.value })} />
      <datalist id={`hint-${key}`}>{hints.map(h => <option key={h} value={h} />)}</datalist></label>
  )
  return (
    <Sheet title="Shot Details" onClose={close} width={380} footer={<><button className="btn" onClick={close}>Cancel</button><button className="btn primary" onClick={save}>Save</button></>}>
      {text('size', 'Shot size', ['Wide', 'Medium', 'Close-up', 'Extreme close-up', 'Over the shoulder'])}
      {text('lens', 'Lens', ['24mm', '35mm', '50mm', '85mm', '135mm'])}
      {text('movement', 'Movement', ['Static', 'Pan', 'Tilt', 'Dolly in', 'Dolly out', 'Handheld', 'Tracking'])}
      <label className="field">Duration in seconds<input inputMode="decimal" value={d.duration} placeholder="3" onChange={e => setD({ ...d, duration: e.target.value })} onKeyDown={e => { if (e.key === 'Enter') save() }} /></label>
    </Sheet>
  )
}

// MARK: Colours from a picture

export function PaletteSheet({ asset, sectionID, itemID }: { asset: AssetRef; sectionID: UUID; itemID?: UUID }) {
  const lib = useApp(s => s.lib)
  const [colours, setColours] = useState<string[]>()
  const [chosen, setChosen] = useState<Set<string>>(new Set())
  const [problem, setProblem] = useState<string>()
  const close = () => setUI({ palette: undefined })
  useEffect(() => {
    dominantColours(assetUrl(asset.fileName), 8).then(c => { setColours(c); setChosen(new Set(c)) }).catch(() => setProblem('This file’s colours couldn’t be read.'))
  }, [asset.fileName])
  const where = find(lib, sectionID)
  const picked = (colours ?? []).filter(c => chosen.has(c))
  const toPalette = () => {
    edit(l => { const p = l.projects.find(x => x.id === where?.project.id); if (p) projectAddToPalette(p, picked) })
    announce(`Added ${picked.length} colour${picked.length === 1 ? '' : 's'} to the palette`); close()
  }
  const onBoard = where && moodboardOf(where.section)
  const toBoard = () => {
    edit(l => {
      const s = l.projects.find(p => p.id === where?.project.id)?.sections.find(x => x.id === sectionID)
      const m = s && moodboardOf(s)
      if (!m) return
      const item = itemID ? m.items.find(i => i.id === itemID) : undefined
      const at: [number, number] = item ? [rx(item.frame) + rw(item.frame) + 24 + (picked.length * 96) / 2, ry(item.frame) + 48] : [-m.viewport.offset[0] / m.viewport.scale + 300, -m.viewport.offset[1] / m.viewport.scale + 200]
      addSwatches(m, picked, at)
    })
    close()
  }
  return (
    <Sheet title="Colours from this picture" onClose={close} width={420}
      footer={<><button className="btn" onClick={close}>Cancel</button>
        {onBoard && <button className="btn" disabled={!picked.length} onClick={toBoard}>Put on this board</button>}
        <button className="btn primary" disabled={!picked.length} onClick={toPalette}>Add to palette</button></>}>
      {isVideo(asset) ? <p>Colours can be taken from pictures, not videos.</p> : problem ? <p>{problem}</p> : !colours ? <p>Reading colours…</p> : (
        <div className="chips">
          {colours.map(c => (
            <button key={c} className={`chip ${chosen.has(c) ? 'on' : ''}`} style={{ background: c }} title={c}
              onClick={() => setChosen(s => { const n = new Set(s); n.has(c) ? n.delete(c) : n.add(c); return n })}><span>{c}</span></button>
          ))}
        </div>
      )}
    </Sheet>
  )
}

// MARK: Crop

export function CropSheet({ sectionID, itemID }: { sectionID: UUID; itemID: UUID }) {
  const lib = useApp(s => s.lib)
  const found = find(lib, sectionID)
  const board = found && moodboardOf(found.section)
  const item = board?.items.find(i => i.id === itemID)
  const asset = item && 'image' in item.content ? item.content.image._0 : undefined
  const [crop, setCrop] = useState(item?.crop ?? rect(0, 0, 1, 1))
  const box = useRef<HTMLDivElement>(null)
  const drag = useRef<{ x: number; y: number } | undefined>(undefined)
  const close = () => setUI({ crop: undefined })
  if (!asset || !item) return null
  const pos = (e: React.PointerEvent): [number, number] => {
    const r = box.current!.getBoundingClientRect()
    return [Math.min(Math.max((e.clientX - r.left) / r.width, 0), 1), Math.min(Math.max((e.clientY - r.top) / r.height, 0), 1)]
  }
  const apply = () => {
    const full = rw(crop) > 0.999 && rh(crop) > 0.999
    edit(l => {
      const s = find(l, sectionID)?.section
      const m = s && moodboardOf(s)
      const i = m?.items.find(x => x.id === itemID)
      if (!i) return
      if (full) delete i.crop; else i.crop = crop
      const aspect = (aspectRatio(asset) * rw(crop)) / rh(crop)
      i.frame = rect(rx(i.frame), ry(i.frame), rw(i.frame), rw(i.frame) / aspect)
    })
    close()
  }
  return (
    <Sheet title="Crop" onClose={close} width={560} footer={<><button className="btn" onClick={() => setCrop(rect(0, 0, 1, 1))}>Reset</button><button className="btn" onClick={close}>Cancel</button><button className="btn primary" onClick={apply}>Apply</button></>}>
      <p style={{ margin: '0 0 10px', color: 'var(--text2)' }}>Drag over the picture to choose the part to keep.</p>
      <div ref={box} className="crop-box" style={{ aspectRatio: String(aspectRatio(asset)) }}
        onPointerDown={e => { e.currentTarget.setPointerCapture(e.pointerId); const p = pos(e); drag.current = { x: p[0], y: p[1] }; setCrop(rect(p[0], p[1], 0, 0)) }}
        onPointerMove={e => { const d = drag.current; if (!d) return; const p = pos(e); setCrop(rect(Math.min(d.x, p[0]), Math.min(d.y, p[1]), Math.abs(p[0] - d.x), Math.abs(p[1] - d.y))) }}
        onPointerUp={() => { drag.current = undefined; setCrop(c => (rw(c) < 0.03 || rh(c) < 0.03 ? rect(0, 0, 1, 1) : c)) }}>
        <img src={assetUrl(asset.fileName)} alt="" draggable={false} />
        <div className="crop-shade" style={{ clipPath: `polygon(evenodd, 0 0, 100% 0, 100% 100%, 0 100%, 0 0, ${rx(crop) * 100}% ${ry(crop) * 100}%, ${rx(crop) * 100}% ${(ry(crop) + rh(crop)) * 100}%, ${(rx(crop) + rw(crop)) * 100}% ${(ry(crop) + rh(crop)) * 100}%, ${(rx(crop) + rw(crop)) * 100}% ${ry(crop) * 100}%, ${rx(crop) * 100}% ${ry(crop) * 100}%)` }} />
        <div className="crop-rect" style={{ left: `${rx(crop) * 100}%`, top: `${ry(crop) * 100}%`, width: `${rw(crop) * 100}%`, height: `${rh(crop) * 100}%` }} />
      </div>
    </Sheet>
  )
}

// MARK: Sketch on a frame

export function SketchSheet({ sectionID, frameID }: { sectionID: UUID; frameID: UUID }) {
  const frame = useApp(s => frameOf(s.lib, sectionID, frameID))
  const [strokes, setStrokes] = useState<Stroke[]>(frame?.strokes ?? [])
  const [live, setLive] = useState<Stroke>()
  const canvas = useRef<HTMLCanvasElement>(null)
  const drawing = useRef(false)
  const found = useApp(s => find(s.lib, sectionID))
  const board = found && storyboardOf(found.section)
  const aspect = board ? { widescreen: 16 / 9, scope: 2.39, classic: 4 / 3, square: 1, vertical: 9 / 16 }[board.aspect] : 16 / 9
  const w = aspect >= 1 ? 720 : Math.round(520 * aspect), h = Math.round(w / aspect)
  const dpr = window.devicePixelRatio || 1
  const save = () => { editFrame(sectionID, frameID, f => { if (strokes.length) f.strokes = strokes; else delete f.strokes }); setUI({ sketch: undefined }) }
  useEffect(() => {
    const c = canvas.current!, ctx = c.getContext('2d')!
    ctx.clearRect(0, 0, c.width, c.height)
    paintStrokes(ctx, live ? [...strokes, live] : strokes, c.width, c.height)
  }, [strokes, live, dpr])
  if (!frame) return null
  const pt = (e: React.PointerEvent): [number, number] => { const r = e.currentTarget.getBoundingClientRect(); return [(e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height] }
  const erase = (p: [number, number]) => setStrokes(list => list.filter(s => !strokeTouches(s, [p[0] * w, p[1] * h], eraserRadius, w, h)))
  const down = (e: React.PointerEvent) => {
    e.currentTarget.setPointerCapture(e.pointerId); drawing.current = true
    const t = getTools(), p = pt(e)
    if (t.mode === 'eraser') return erase(p)
    setLive({ id: uuid(), tool: t.mode, color: t.color, width: t.width / w, points: [p] })
  }
  const move = (e: React.PointerEvent) => {
    if (!drawing.current) return
    const t = getTools(), p = pt(e)
    if (t.mode === 'eraser') return erase(p)
    setLive(s => (s ? { ...s, points: s.tool === 'line' || s.tool === 'arrow' ? [s.points[0], p] : [...s.points, p] } : s))
  }
  const up = () => {
    drawing.current = false
    if (live) setStrokes(l => [...l, live.points.length < 2 ? { ...live, points: [live.points[0], [live.points[0][0] + 0.0005, live.points[0][1]]] } : live])
    setLive(undefined)
  }
  return (
    <Sheet title="Sketch on this frame" onClose={save} width={w + 40}>
      <div className="sketch-stage" style={{ width: w, height: h }}>
        {isVideo(frame.asset) ? <video src={assetUrl(frame.asset.fileName)} muted preload="metadata" /> : <img src={assetUrl(frame.asset.fileName)} alt="" draggable={false} style={{ objectFit: frame.showsWholeImage ? 'contain' : 'cover' }} />}
        <canvas ref={canvas} width={Math.round(w * dpr)} height={Math.round(h * dpr)} style={{ width: w, height: h }} onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={up} />
      </div>
      <div style={{ marginTop: 12 }}><DrawBar done={save} extra={<button className="btn" disabled={!strokes.length} onClick={() => setStrokes([])}>Clear</button>} /></div>
    </Sheet>
  )
}

// MARK: Present

export function PresentView({ from, sectionID }: { from: number; sectionID: UUID }) {
  const lib = useApp(s => s.lib)
  const project = lib.projects.find(p => p.id === lib.selectedProjectID)
  const section = project?.sections.find(s => (sectionID ? s.id === sectionID : s.id === project.selectedSectionID))
  const board = section && storyboardOf(section)
  const [index, setIndex] = useState(Math.max(0, from))
  const [playing, setPlaying] = useState(false)
  const audio = useRef<HTMLAudioElement>(null)
  const frames = board?.frames ?? []
  const frame = frames[Math.min(index, frames.length - 1)]
  const close = () => { setUI({ present: undefined }); if (document.fullscreenElement) void document.exitFullscreen() }
  useEffect(() => { void document.documentElement.requestFullscreen?.().catch(() => undefined); return () => { if (document.fullscreenElement) void document.exitFullscreen() } }, [])
  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if (e.key === 'Escape') close()
      else if (e.key === 'ArrowRight' || e.key === 'PageDown') setIndex(i => Math.min(i + 1, frames.length - 1))
      else if (e.key === 'ArrowLeft' || e.key === 'PageUp') setIndex(i => Math.max(i - 1, 0))
      else if (e.key === ' ') { e.preventDefault(); setPlaying(p => !p) }
    }
    addEventListener('keydown', key)
    return () => removeEventListener('keydown', key)
  }, [frames.length])
  useEffect(() => {
    if (!playing || !frame) { audio.current?.pause(); return }
    const t = window.setTimeout(() => { if (index + 1 < frames.length) setIndex(index + 1); else setPlaying(false) }, frameDuration(frame) * 1000)
    return () => window.clearTimeout(t)
  }, [playing, index, frame])
  useEffect(() => { if (playing) void audio.current?.play().catch(() => undefined) }, [playing])
  const canvas = useRef<HTMLCanvasElement>(null)
  useEffect(() => {
    const c = canvas.current
    if (!c) return
    const ctx = c.getContext('2d')!
    ctx.clearRect(0, 0, c.width, c.height)
    if (frame?.strokes?.length) paintStrokes(ctx, frame.strokes, c.width, c.height)
  }, [frame])
  if (!frame) return <div className="present" onClick={close}><p>No frames to present.</p></div>
  return (
    <div className="present" onClick={() => setIndex(i => Math.min(i + 1, frames.length - 1))} onContextMenu={e => { e.preventDefault(); close() }}>
      <div className="present-frame">
        {isVideo(frame.asset)
          ? <video key={frame.id} src={assetUrl(frame.asset.fileName)} autoPlay muted loop style={{ objectFit: 'contain' }} />
          : <img key={frame.id} src={assetUrl(frame.asset.fileName)} alt="" style={{ objectFit: 'contain' }} />}
        {!!frame.strokes?.length && <canvas ref={canvas} width={1920} height={1080} className="present-strokes" />}
      </div>
      <div className="present-caption" onClick={e => e.stopPropagation()}>
        <span>{String(index + 1).padStart(2, '0')} / {String(frames.length).padStart(2, '0')}</span>
        {frame.note && <span className="note">{frame.note}</span>}
        <span className="spacer" />
        <button className="btn" onClick={() => setPlaying(p => !p)}>{playing ? 'Pause' : 'Play'}</button>
        <button className="btn" onClick={close}>Close</button>
      </div>
      {board?.soundtrack && <audio ref={audio} src={assetUrl(board.soundtrack.fileName)} />}
    </div>
  )
}
void ColorRow; void useMemo
