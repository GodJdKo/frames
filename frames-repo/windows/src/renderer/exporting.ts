import {
  AssetRef, BoardSection, Library, Moodboard, Project, Storyboard, aspectLabel, isLight, isVideo, kindOf, kindTitle, moodboardOf, paletteOf, frameDuration, shotListCSV, shotSummary, storyboardOf, textPoints,
  ColourPalette,
} from '../shared/model'
import { frameAspectValue, itemBounds, itemRotation, rect, rh, rw, rx, ry, unionRects, midX, midY } from '../shared/board'
import { announce, getState, setActivity } from './store'
import { assetUrl } from './media'
import { paintStrokes } from './strokes'
import { ensureFont, fontKey } from './fonts'

const esc = (s: string) => s.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!)
const safeName = (s: string) => s.replace(/[\\/:*?"<>|]/g, '-').trim() || 'Frames'

function current(): { lib: Library; project: Project; section: BoardSection } | undefined {
  const lib = getState().lib
  const project = lib.projects.find(p => p.id === lib.selectedProjectID)
  const section = project?.sections.find(s => s.id === project.selectedSectionID)
  return project && section ? { lib, project, section } : undefined
}

// MARK: Moodboard pictures

function load(url: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image()
    img.crossOrigin = 'anonymous'
    img.onload = () => resolve(img); img.onerror = () => reject(new Error('image'))
    img.src = url
  })
}
function wrap(ctx: CanvasRenderingContext2D, text: string, width: number): string[] {
  const lines: string[] = []
  for (const para of text.split('\n')) {
    let line = ''
    for (const word of para.split(/(\s+)/)) {
      if (line && ctx.measureText(line + word).width > width) { lines.push(line.trimEnd()); line = word.trimStart() } else line += word
    }
    lines.push(line)
  }
  return lines
}

/** Draws a moodboard as it looks, at up to `longSide` pixels. */
export async function renderMoodboard(board: Moodboard, background: string, ink: string, longSide = 3200): Promise<HTMLCanvasElement | undefined> {
  if (!board.items.length) return undefined
  const pad = 40
  const bounds = unionRects(board.items.map(itemBounds))
  const scale = Math.min(2, longSide / Math.max(rw(bounds) + pad * 2, rh(bounds) + pad * 2))
  const canvas = document.createElement('canvas')
  canvas.width = Math.ceil((rw(bounds) + pad * 2) * scale); canvas.height = Math.ceil((rh(bounds) + pad * 2) * scale)
  const ctx = canvas.getContext('2d')!
  ctx.fillStyle = background; ctx.fillRect(0, 0, canvas.width, canvas.height)
  for (const item of board.items) {
    const [w, h] = item.frame[1]
    ctx.save()
    ctx.translate((midX(item.frame) - rx(bounds) + pad) * scale, (midY(item.frame) - ry(bounds) + pad) * scale)
    ctx.rotate((itemRotation(item) * Math.PI) / 180)
    ctx.scale(scale, scale)
    ctx.translate(-w / 2, -h / 2)
    const c = item.content
    if ('image' in c) {
      const asset = c.image._0
      ctx.fillStyle = 'rgba(128,128,128,.25)'; ctx.fillRect(0, 0, w, h)
      if (!isVideo(asset)) {
        try {
          const img = await load(assetUrl(asset.fileName))
          const cr = item.crop ?? rect(0, 0, 1, 1)
          ctx.drawImage(img, rx(cr) * img.naturalWidth, ry(cr) * img.naturalHeight, rw(cr) * img.naturalWidth, rh(cr) * img.naturalHeight, 0, 0, w, h)
        } catch { /* leave the placeholder */ }
      }
    } else if ('swatch' in c) {
      ctx.fillStyle = c.swatch._0; ctx.fillRect(0, 0, w, h)
      ctx.fillStyle = isLight(c.swatch._0) ? '#000' : '#fff'; ctx.font = '11px ui-monospace, monospace'; ctx.textBaseline = 'bottom'; ctx.fillText(c.swatch._0, 6, h - 6)
    } else if ('text' in c) {
      const size = textPoints[c.text._1]
      ctx.fillStyle = item.color ?? ink; ctx.font = `${size}px system-ui, "Segoe UI", sans-serif`; ctx.textBaseline = 'top'
      wrap(ctx, c.text._0, w - 8).forEach((line, k) => ctx.fillText(line, 4, 4 + k * size * 1.25))
    } else if ('drawing' in c) {
      const d = c.drawing._0
      paintStrokes(ctx, d.strokes, w / Math.max(d.size[0], 1), h / Math.max(d.size[1], 1))
    } else if ('font' in c) {
      const s = c.font._0
      await ensureFont(s)
      ctx.fillStyle = ink; ctx.globalAlpha = 0.6; ctx.font = '10px system-ui, sans-serif'; ctx.textBaseline = 'top'; ctx.fillText(`${s.family} · ${s.style}`, 0, 0)
      ctx.globalAlpha = 1; ctx.font = `${s.points}px ${s.path ? `'${fontKey(s)}', ` : ''}'${s.family}', sans-serif`
      wrap(ctx, s.sample, w).forEach((line, k) => ctx.fillText(line, 0, 18 + k * s.points * 1.3))
    }
    ctx.restore()
  }
  return canvas
}

const colours = () => (document.documentElement.dataset.scheme === 'dark' ? { bg: '#1b1b1b', ink: '#f2f2f2' } : { bg: '#fafafa', ink: '#111111' })
const toBytes = (canvas: HTMLCanvasElement) => new Promise<ArrayBuffer>((resolve, reject) => canvas.toBlob(b => (b ? b.arrayBuffer().then(resolve) : reject(new Error('Could not make the picture'))), 'image/png'))

// MARK: PDF pages

function strokesImage(strokes: NonNullable<ReturnType<typeof storyboardOf>>['frames'][number]['strokes'], w: number, h: number): string {
  const c = document.createElement('canvas')
  c.width = w * 2; c.height = h * 2
  paintStrokes(c.getContext('2d')!, strokes ?? [], c.width, c.height)
  return c.toDataURL('image/png')
}
const baseCSS = `
  * { box-sizing: border-box; } body { margin: 0; font: 11px/1.35 system-ui, "Segoe UI", sans-serif; color: #111; }
  .page { padding: 14mm; page-break-after: always; } .page:last-child { page-break-after: auto; }
  h1 { font-size: 20px; margin: 0 0 4px; } h2 { font-size: 14px; margin: 0 0 10px; } .sub { color: #777; margin-bottom: 14px; }
  .grid { display: grid; gap: 12px 14px; } .cell { break-inside: avoid; } .shot { position: relative; background: #eee; overflow: hidden; }
  .shot img.base { width: 100%; height: 100%; display: block; } .shot img.sketch { position: absolute; inset: 0; width: 100%; height: 100%; }
  .no { position: absolute; left: 4px; top: 4px; background: rgba(0,0,0,.6); color: #fff; font-size: 8px; padding: 1px 4px; border-radius: 3px; }
  .scene { grid-column: 1 / -1; font-weight: 600; border-bottom: 1px solid #ccc; padding-bottom: 3px; margin-top: 6px; }
  .note { margin-top: 4px; white-space: pre-wrap; } .meta { color: #777; font-size: 9.5px; }
  .boxes { display: grid; grid-template-columns: repeat(6, 1fr); gap: 8px; margin-bottom: 16px; } .box { aspect-ratio: 1; border-radius: 6px; padding: 5px; font: 9px ui-monospace, monospace; display: flex; flex-direction: column; justify-content: flex-end; border: 1px solid #ddd; }
`
function storyboardHTML(board: Storyboard, title: string): string {
  const aspect = frameAspectValue(board)
  const cols = board.frameSize === 'large' ? 2 : board.frameSize === 'small' ? 4 : 3
  const cellWidth = (297 - 28 - 14 * (cols - 1)) / cols * 3.78
  const cells = board.frames.map((f, i) => {
    const head = f.scene !== undefined ? `<div class="scene">${esc(f.scene)}</div>` : ''
    const h = cellWidth / aspect
    const strokes = f.strokes?.length ? `<img class="sketch" src="${strokesImage(f.strokes, 400, Math.round(400 / aspect))}">` : ''
    const shot = f.shot ? shotSummary(f.shot) : ''
    return `${head}<div class="cell"><div class="shot" style="aspect-ratio:${aspect}">${isVideo(f.asset) ? '' : `<img class="base" src="${assetUrl(f.asset.fileName)}" style="object-fit:${f.showsWholeImage ? 'contain' : 'cover'}">`}${strokes}<span class="no">${String(i + 1).padStart(2, '0')}</span></div>${board.showsNotes && f.note ? `<div class="note">${esc(f.note)}</div>` : ''}${shot ? `<div class="meta">${esc(shot)}</div>` : ''}</div>`
  }).join('')
  void cellWidth
  return `<section class="page"><h1>${esc(title)}</h1><div class="sub">${board.frames.length} frames · ${aspectLabel[board.aspect]}</div><div class="grid" style="grid-template-columns:repeat(${cols},1fr)">${cells}</div></section>`
}
function paletteHTML(p: ColourPalette, title: string): string {
  return `<section class="page"><h1>${esc(title)}</h1>${p.categories.map(c => `<h2>${esc(c.name)}</h2><div class="boxes">${c.colors.map(k => `<div class="box" style="background:${k.hex};color:${isLight(k.hex) ? '#000' : '#fff'}">${k.name ? esc(k.name) + '<br>' : ''}${k.hex}</div>`).join('')}</div>`).join('')}</section>`
}
async function moodboardHTML(board: Moodboard, title: string): Promise<string> {
  const canvas = await renderMoodboard(board, '#ffffff', '#111111', 2400)
  return `<section class="page"><h1>${esc(title)}</h1>${canvas ? `<img src="${canvas.toDataURL('image/jpeg', 0.9)}" style="max-width:100%;max-height:150mm">` : '<p class="sub">Empty</p>'}</section>`
}
async function sectionHTML(project: Project, section: BoardSection): Promise<string> {
  const title = `${project.name} — ${section.name}`
  const b = storyboardOf(section), m = moodboardOf(section), p = paletteOf(section)
  return b ? storyboardHTML(b, title) : p ? paletteHTML(p, title) : m ? moodboardHTML(m, title) : ''
}
const page = (body: string) => `<!doctype html><meta charset="utf-8"><style>${baseCSS}</style><body>${body}</body>`

// MARK: Commands

/** Exports the open section: a picture for a moodboard, a PDF for a storyboard or palette. */
export async function exportSection(format?: 'pdf' | 'png' | 'csv' | 'mp4') {
  const cur = current()
  if (!cur) return
  const { lib, project, section } = cur
  if (format === 'mp4') return exportVideo()
  const board = moodboardOf(section)
  setActivity('Exporting…')
  try {
    const name = safeName(`${project.name} - ${section.name}`)
    if (format === 'csv') {
      const b = storyboardOf(section)
      if (!b) return announce('The shot list comes from a storyboard')
      const path = await window.studio.saveFile(`${name} shot list.csv`, new TextEncoder().encode(shotListCSV(b, lib)).buffer as ArrayBuffer, [{ name: 'CSV', extensions: ['csv'] }])
      if (path) announce('Saved the shot list')
    } else if (board && format !== 'pdf') {
      const { bg, ink } = colours()
      const canvas = await renderMoodboard(board, bg, ink)
      if (!canvas) return announce('Nothing to export yet')
      const path = await window.studio.saveFile(`${name}.png`, await toBytes(canvas), [{ name: 'PNG', extensions: ['png'] }])
      if (path) announce('Exported the board')
    } else {
      const path = await window.studio.savePdfFromHtml(`${name}.pdf`, page(await sectionHTML(project, section)), true)
      if (path) announce('Exported the PDF')
    }
  } catch (e) { announce((e as Error).message) } finally { setActivity(undefined) }
}

/** A single PDF of the whole project: every section, one after another. */
export async function exportDeck() {
  const cur = current()
  if (!cur) return
  const { project } = cur
  setActivity('Making the deck…')
  try {
    const cover = `<section class="page"><h1 style="font-size:34px;margin-top:60mm">${esc(project.name)}</h1><div class="sub">${project.sections.map(s => `${esc(s.name)} (${kindTitle[kindOf(s)]})`).join(' · ')}</div></section>`
    const parts = [cover]
    for (const s of project.sections) parts.push(await sectionHTML(project, s))
    const path = await window.studio.savePdfFromHtml(`${safeName(project.name)} deck.pdf`, page(parts.join('')), true)
    if (path) announce('Saved the deck')
  } catch (e) { announce((e as Error).message) } finally { setActivity(undefined) }
}
void ({} as AssetRef)

// MARK: Animatic video

function stillFrom(video: string): Promise<HTMLVideoElement> {
  return new Promise((resolve, reject) => {
    const v = document.createElement('video')
    v.crossOrigin = 'anonymous'; v.muted = true; v.preload = 'auto'; v.src = video
    v.onloadeddata = () => { v.currentTime = Math.min(0.1, (v.duration || 1) / 2) }
    v.onseeked = () => resolve(v)
    v.onerror = () => reject(new Error('A video clip could not be read.'))
  })
}

/** Turns the open storyboard into an MP4: each frame shown for its duration, with sketches and the soundtrack. */
export async function exportVideo() {
  const cur = current()
  const board = cur && storyboardOf(cur.section)
  if (!cur || !board) return announce('The video comes from a storyboard')
  if (!board.frames.length) return announce('Add some frames first')
  const { project, section } = cur
  const target = await window.studio.videoSavePath(`${safeName(`${project.name} - ${section.name}`)}.mp4`)
  if (!target) return
  const aspect = frameAspectValue(board)
  const long = 1920
  const even = (n: number) => Math.max(2, Math.round(n / 2) * 2)
  const width = aspect >= 1 ? long : even(long * aspect), height = aspect >= 1 ? even(long / aspect) : long
  try {
    const frames: { jpeg: ArrayBuffer; seconds: number }[] = []
    for (let i = 0; i < board.frames.length; i++) {
      setActivity(`Preparing frame ${i + 1} of ${board.frames.length}…`)
      const f = board.frames[i]
      const canvas = document.createElement('canvas')
      canvas.width = width; canvas.height = height
      const ctx = canvas.getContext('2d')!
      ctx.fillStyle = '#000'; ctx.fillRect(0, 0, width, height)
      const source: CanvasImageSource = isVideo(f.asset) ? await stillFrom(assetUrl(f.asset.fileName)) : await load(assetUrl(f.asset.fileName))
      const sw = source instanceof HTMLVideoElement ? source.videoWidth : (source as HTMLImageElement).naturalWidth
      const sh = source instanceof HTMLVideoElement ? source.videoHeight : (source as HTMLImageElement).naturalHeight
      const k = (f.showsWholeImage ? Math.min : Math.max)(width / sw, height / sh)
      ctx.drawImage(source, (width - sw * k) / 2, (height - sh * k) / 2, sw * k, sh * k)
      if (f.strokes?.length) paintStrokes(ctx, f.strokes, width, height)
      const blob = await new Promise<Blob | null>(r => canvas.toBlob(r, 'image/jpeg', 0.93))
      if (!blob) throw new Error('A frame could not be prepared.')
      frames.push({ jpeg: await blob.arrayBuffer(), seconds: frameDuration(f) })
    }
    setActivity('Making the video…')
    await window.studio.makeVideo(target, frames, board.soundtrack?.fileName ?? null, width, height)
    announce('Saved the video')
  } catch (e) { announce((e as Error).message) } finally { setActivity(undefined) }
}
