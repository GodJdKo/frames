import { useState } from 'react'
import { BoardSection, ColourPalette, PaletteCategory, Project, UUID, isLight, normaliseHex, paletteAdd, paletteMove, paletteOf, paletteRemove, paletteSlots, uuid } from '../shared/model'
import { announce, edit } from './store'
import { Icon, FloatingBar, useContextMenu, Popover, setUI } from './ui'
import { importDrop } from './media'
import { pickFromScreen } from './colours'
import { exportSection } from './exporting'

function mutatePalette(projectID: UUID, sectionID: UUID, fn: (p: ColourPalette) => void, coalesce?: string) {
  edit(lib => {
    const s = lib.projects.find(p => p.id === projectID)?.sections.find(x => x.id === sectionID)
    const p = s && paletteOf(s)
    if (p) fn(p)
  }, { coalesce })
}

export function PaletteView({ project, section, palette }: { project: Project; section: BoardSection; palette: ColourPalette }) {
  const mutate = (fn: (p: ColourPalette) => void, coalesce?: string) => mutatePalette(project.id, section.id, fn, coalesce)
  const [adding, setAdding] = useState<{ x: number; y: number; category: UUID }>()
  const [hex, setHex] = useState('#')
  const [over, setOver] = useState<string>()
  const menu = useContextMenu()

  const dropOn = async (e: React.DragEvent, category: PaletteCategory, at?: number) => {
    e.preventDefault(); e.stopPropagation(); setOver(undefined)
    const text = e.dataTransfer.getData('text/plain')
    if (text.startsWith('colour:')) { mutate(p => paletteMove(p, text.slice(7), category.id, at)); return }
    const got = await importDrop(e.dataTransfer)
    if (got[0]) setUI({ palette: { asset: got[0].asset, sectionID: section.id } })
  }
  const eyedrop = async (category: PaletteCategory) => {
    const picked = await pickFromScreen()
    if (picked) mutate(p => { paletteAdd(p, [picked], category.id) })
    else if (!window.EyeDropper) announce('The colour picker is not available here')
  }
  const addHex = () => {
    const h = normaliseHex(hex)
    if (!h || !adding) { announce('Enter a colour like #C3FF00'); return }
    mutate(p => { paletteAdd(p, [h], adding.category) })
    setAdding(undefined); setHex('#')
  }

  return (
    <div className="palette">
      <div className="palette-scroll">
        {palette.categories.map(category => {
          const slots = paletteSlots(category)
          return (
            <section key={category.id} className="category">
              <header>
                <input className="category-name" defaultValue={category.name} key={category.id} onBlur={e => mutate(p => { const c = p.categories.find(k => k.id === category.id); if (c) c.name = e.target.value })}
                  onKeyDown={e => { if (e.key === 'Enter') e.currentTarget.blur() }} />
                <button className="icon-btn" title="Pick a colour from the screen" onClick={() => eyedrop(category)}><Icon name="eyedropper" size={14} /></button>
                <button className="icon-btn" title="Add a colour by code" onClick={e => { const r = e.currentTarget.getBoundingClientRect(); setAdding({ x: r.left, y: r.bottom + 6, category: category.id }) }}><Icon name="plus" size={14} /></button>
                <button className="icon-btn" title="Remove this category" disabled={palette.categories.length < 2}
                  onClick={() => mutate(p => { p.categories = p.categories.filter(c => c.id !== category.id) })}><Icon name="x" size={13} /></button>
              </header>
              <div className={`boxes ${over === category.id ? 'over' : ''}`} onDragOver={e => { e.preventDefault(); setOver(category.id) }} onDragLeave={() => setOver(undefined)} onDrop={e => dropOn(e, category)}>
                {Array.from({ length: slots }, (_, i) => {
                  const colour = category.colors[i]
                  if (!colour) return <div key={`e${i}`} className="box empty" onDrop={e => dropOn(e, category, i)} onDragOver={e => e.preventDefault()} />
                  return (
                    <div key={colour.id} className="box" draggable style={{ background: colour.hex, color: isLight(colour.hex) ? '#000' : '#fff' }}
                      onDragStart={e => e.dataTransfer.setData('text/plain', `colour:${colour.id}`)}
                      onDragOver={e => e.preventDefault()} onDrop={e => dropOn(e, category, i)}
                      onClick={() => { void navigator.clipboard.writeText(colour.hex); announce(`Copied ${colour.hex}`) }}
                      onContextMenu={e => menu.open(e, [
                        { label: 'Copy Hex', onClick: () => void navigator.clipboard.writeText(colour.hex) },
                        { label: 'Rename…', onClick: () => { const n = window.prompt('Name this colour', colour.name ?? ''); if (n !== null) mutate(p => { for (const c of p.categories) for (const k of c.colors) if (k.id === colour.id) { if (n.trim()) k.name = n.trim(); else delete k.name } }) } },
                        { label: 'Add to a Moodboard', onClick: () => addToMoodboard(project, colour.hex) },
                        { label: '', divider: true },
                        { label: 'Remove', danger: true, onClick: () => mutate(p => paletteRemove(p, colour.id)) },
                      ])}>
                      <span className="hex">{colour.hex}</span>
                      {colour.name && <span className="cname">{colour.name}</span>}
                    </div>
                  )
                })}
              </div>
            </section>
          )
        })}
        <button className="btn add-category" onClick={() => mutate(p => { p.categories.push({ id: uuid(), name: 'New category', colors: [] }) })}><Icon name="plus" size={13} /> Category</button>
      </div>
      <FloatingBar className="bottom"><button className="bar-pill" title="Export as PDF" onClick={() => void exportSection('pdf')}><Icon name="share" size={14} /> Export</button><span className="bar-pill">Drop a picture on a category to take its colours · click a colour to copy it</span></FloatingBar>
      {adding && (
        <Popover at={adding} onClose={() => setAdding(undefined)} width={210}>
          <div style={{ display: 'flex', gap: 6 }}>
            <input autoFocus value={hex} onChange={e => setHex(e.target.value)} onKeyDown={e => { if (e.key === 'Enter') addHex() }} placeholder="#C3FF00" />
            <button className="btn primary" onClick={addHex}>Add</button>
          </div>
        </Popover>
      )}
      {menu.element}
    </div>
  )
}

/** Puts a colour on the first moodboard of the project, as a swatch. */
function addToMoodboard(project: Project, hex: string) {
  const target = project.sections.find(s => 'moodboard' in s.content && s.content.moodboard._0.purpose !== 'typography')
  if (!target) { announce('This project has no moodboard yet'); return }
  edit(lib => {
    const s = lib.projects.find(p => p.id === project.id)?.sections.find(x => x.id === target.id)
    if (!s || !('moodboard' in s.content)) return
    const m = s.content.moodboard._0
    const at = [-m.viewport.offset[0] / m.viewport.scale + 200, -m.viewport.offset[1] / m.viewport.scale + 200] as [number, number]
    m.items.push({ id: uuid(), content: { swatch: { _0: hex } }, frame: [[at[0], at[1]], [96, 96]], note: '' })
  })
  announce(`Added ${hex} to ${target.name}`)
}
