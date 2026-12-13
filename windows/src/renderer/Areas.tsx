import { Boundary } from './Boundary'
import { tr } from '../shared/i18n'
import { createContext, useRef, useState } from 'react'
import { Area, AreaAxis, AreaNode, leaves } from '../shared/areas'
import { Project, SectionKind, addSection, kindOf, kindTitle, moodboardOf, paletteOf, storyboardOf } from '../shared/model'
import { announce, edit, getState } from './store'
import {
  areaSection, closeArea, isSingle, saveLayout, setActiveArea, setAreaKind, setAreaSection, setFraction, showInArea, splitArea, suggestedLayoutName,
  swapAreas, toggleBrowse, toggleLock, toggleMaximized, useAreas,
} from './areaState'
import { Icon, IconButton, MenuButton, MenuItem, Sheet, divider, sectionIcon, setUI, useUI } from './ui'
import { setSettings, useSettings } from './settings'
import { sectionKinds } from './Sidebar'
import { MoodboardView } from './Moodboard'
import { StoryboardView } from './Storyboard'
import { PaletteView } from './PaletteView'
import { NotesArea } from './Notes'
import { BrowsePanel } from './BrowsePanel'
import { WindowFloatControl } from './WindowFloat'

/** The area a board is drawn in, so only the one being worked in answers the keyboard. */
export const AreaContext = createContext<string | undefined>(undefined)

/** The project's window content: a slim bar, then the areas, which can be split, resized, swapped and changed. */
export function AreasView({ project }: { project: Project }) {
  return (
    <main className="main areas-main">
      <TopBar />
      <Areas project={project} />
      <SaveLayoutSheet />
    </main>
  )
}

/** Above the areas: the Research button, and the window's controls while the sidebar is away. */
function TopBar() {
  const areas = useAreas()
  const settings = useSettings()
  const research = leaves(areas.root).some(a => a.kind === 'browse')
  return (
    <div className={`preset-bar drag ${settings.sidebarHidden ? 'bare' : ''}`}>
      {settings.sidebarHidden && <>
        <IconButton name="sidebar" title={tr('Show the sidebar (Ctrl+Alt+S)')} onClick={() => setSettings({ sidebarHidden: false })} />
        <WindowFloatControl />
      </>}
      <div className="push" />
      <button className={`research-toggle no-drag ${research ? 'sel' : ''}`} aria-pressed={research} title={tr('Show or Hide Research') + ' (Ctrl+Shift+A)'} onClick={toggleBrowse}>
        <Icon name="globe" size={13} />{tr('Research')}
      </button>
    </div>
  )
}

/** Asks what to call the layout on screen. */
function SaveLayoutSheet() {
  const open = useUI(s => !!s.saveLayout)
  return open ? <SaveLayoutForm /> : null
}
function SaveLayoutForm() {
  const [name, setName] = useState(suggestedLayoutName)
  const [problem, setProblem] = useState(false)
  const close = () => setUI({ saveLayout: false })
  const save = () => { if (saveLayout(name)) close(); else if (name.trim()) setProblem(true) }
  return (
    <Sheet title={tr('Save Current Layout')} width={320} onClose={close} footer={<>
      <button className="btn" onClick={close}>{tr('Cancel')}</button>
      <button className="btn primary" disabled={!name.trim()} onClick={save}>{tr('Save')}</button>
    </>}>
      <input className="layout-name" autoFocus aria-label={tr('Name')} value={name} maxLength={40} spellCheck={false}
        onFocus={e => e.target.select()} onChange={e => setName(e.target.value)} onKeyDown={e => { if (e.key === 'Enter') save() }} />
      {problem && <p className="secondary">{tr('Unlock Research to save it in a layout.')}</p>}
    </Sheet>
  )
}

/** A length inside the areas: a share of the whole, plus or minus some pixels for the seams. */
interface Length { pct: number; px: number }
const at = (l: Length) => `calc(${l.pct * 100}% + ${l.px}px)`
const plus = (a: Length, b: Length): Length => ({ pct: a.pct + b.pct, px: a.px + b.px })
const share = (l: Length, f: number): Length => ({ pct: l.pct * f, px: (l.px - seam) * f })
interface Box { x: Length; y: Length; w: Length; h: Length }
type Seam = { id: string; axis: AreaAxis; box: Box; line: Box }

/** Where every area and seam goes. */
function place(node: AreaNode, box: Box, areas: { area: Area; box: Box }[], seams: Seam[]) {
  if ('leaf' in node) { areas.push({ area: node.leaf._0, box }); return }
  const { id, axis, fraction, first, second } = node.split
  const horizontal = axis === 'horizontal'
  const f = Math.min(Math.max(fraction, 0.05), 0.95)
  const size = horizontal ? box.w : box.h, start = horizontal ? box.x : box.y
  const a = share(size, f), line = { pct: 0, px: seam }
  const b = { pct: size.pct - a.pct, px: size.px - a.px - seam }
  const lineAt = plus(start, a), after = plus(lineAt, line)
  place(first, horizontal ? { ...box, w: a } : { ...box, h: a }, areas, seams)
  seams.push({ id, axis, box, line: horizontal ? { ...box, x: lineAt, w: line } : { ...box, y: lineAt, h: line } })
  place(second, horizontal ? { ...box, x: after, w: b } : { ...box, y: after, h: b }, areas, seams)
}
const styleOf = (b: Box) => ({ left: at(b.x), top: at(b.y), width: at(b.w), height: at(b.h) })

/** The areas are siblings placed by the layout, so moving one never reloads what is in it. */
function Areas({ project }: { project: Project }) {
  const areas = useAreas()
  const ref = useRef<HTMLDivElement>(null)
  const [dragging, setDragging] = useState<AreaAxis>()
  const [move, setMove] = useState<{ id: string; title: string; x: number; y: number; over?: string; refused?: boolean }>()
  const whole: Box = { x: { pct: 0, px: 0 }, y: { pct: 0, px: 0 }, w: { pct: 1, px: 0 }, h: { pct: 1, px: 0 } }
  const slots: { area: Area; box: Box }[] = [], seams: Seam[] = []
  place(areas.root, whole, slots, seams)
  // A stable order in the page, whatever order they are shown in.
  slots.sort((a, b) => a.area.id.localeCompare(b.area.id))
  const maximized = slots.some(s => s.area.id === areas.maximized) ? areas.maximized : undefined

  const startResize = (e: React.PointerEvent, s: Seam) => {
    e.preventDefault()
    const r = ref.current!.getBoundingClientRect()
    const horizontal = s.axis === 'horizontal'
    const px = (l: Length, of: number) => l.pct * of + l.px
    const origin = horizontal ? r.left + px(s.box.x, r.width) : r.top + px(s.box.y, r.height)
    const total = (horizontal ? px(s.box.w, r.width) : px(s.box.h, r.height)) - seam
    // The smallest an area gets, so its controls stay usable.
    const minimum = horizontal ? 240 : 160
    const low = Math.min(minimum, total / 2), high = Math.max(total - minimum, total / 2)
    setDragging(s.axis)
    const drag = (m: PointerEvent) => setFraction(s.id, Math.min(Math.max((horizontal ? m.clientX : m.clientY) - origin - seam / 2, low), high) / Math.max(total, 1))
    const up = () => { setDragging(undefined); removeEventListener('pointermove', drag); removeEventListener('pointerup', up) }
    addEventListener('pointermove', drag); addEventListener('pointerup', up)
  }

  /** An area dragged by its bar onto another changes places with it. */
  const startMove = (e: React.PointerEvent, area: Area) => {
    const t = e.target as Element
    if (e.button !== 0 || !t.closest('.area-head') || t.closest('button, input, select, a, .site-tab, .menu') || slots.length < 2 || maximized) return
    const x = e.clientX, y = e.clientY
    const title = area.kind === 'board' ? areaSection(area, project).name : area.kind === 'notes' ? tr('Notes') : tr('Research')
    let moving = false, over: Area | undefined
    const drag = (m: PointerEvent) => {
      if (!moving && Math.hypot(m.clientX - x, m.clientY - y) < 6) return
      if (area.locked) { announce(tr('This area is locked. Unlock it to move it.')); return stop() }
      moving = true
      const hit = document.elementFromPoint(m.clientX, m.clientY)?.closest('[data-area]')?.getAttribute('data-area')
      over = slots.find(s => s.area.id === hit && s.area.id !== area.id)?.area
      setMove({ id: area.id, title, x: m.clientX, y: m.clientY, over: over?.id, refused: over?.locked })
    }
    const stop = () => { setMove(undefined); removeEventListener('pointermove', drag); removeEventListener('pointerup', up); removeEventListener('pointercancel', stop) }
    const up = () => {
      if (moving && over) { if (over.locked) announce(tr('This area is locked. Unlock it to move it.')); else swapAreas(area.id, over.id) }
      stop()
    }
    addEventListener('pointermove', drag); addEventListener('pointerup', up); addEventListener('pointercancel', stop)
  }

  return (
    <div ref={ref} className={`areas ${dragging ? `live ${dragging}` : ''} ${move ? 'moving' : ''}`}>
      {slots.map(({ area, box }) => (
        <div key={area.id} data-area={area.id} onPointerDown={e => startMove(e, area)}
          className={`area-slot ${move?.id === area.id ? 'lifted' : ''} ${move?.over === area.id ? (move.refused ? 'refused' : 'target') : ''}`}
          style={maximized === area.id ? { inset: 0, zIndex: 2 } : { ...styleOf(box), visibility: maximized ? 'hidden' : undefined }}>
          <AreaLeaf area={area} project={project} />
        </div>
      ))}
      {!maximized && seams.map(s => (
        <div key={s.id} className={`area-seam no-drag ${s.axis}`} style={styleOf(s.line)} title={tr('Drag to resize')} onPointerDown={e => startResize(e, s)}><i /></div>
      ))}
      {move && <div className="area-ghost" style={{ left: move.x + 12, top: move.y + 12 }}>{move.title}</div>}
    </div>
  )
}

const seam = 6

/** One area: a rounded frame with a bar on top, drawn as its kind. */
function AreaLeaf({ area, project }: { area: Area; project: Project }) {
  const settings = useSettings()
  return (
    <AreaContext.Provider value={area.id}>
      <section className={`area ${settings.background ? 'over-picture' : ''}`} onPointerDownCapture={() => setActiveArea(area.id, project)} onFocusCapture={() => setActiveArea(area.id)}>
        {area.kind === 'board' && <BoardArea area={area} project={project} />}
        {area.kind === 'notes' && <>
          <div className="area-head">
            <AreaMenu area={area} project={project} />
            <span className="area-title">{tr('Notes')}</span>
            <div className="push" />
            <AreaButtons area={area} />
          </div>
          <NotesArea project={project} />
        </>}
        {area.kind === 'browse' && <BrowsePanel areaMenu={<AreaMenu area={area} project={project} />} areaButtons={<><AreaLock area={area} /><AreaButtons area={area} /></>} />}
      </section>
    </AreaContext.Provider>
  )
}

function BoardArea({ area, project }: { area: Area; project: Project }) {
  const section = areaSection(area, project)
  const mood = moodboardOf(section), board = storyboardOf(section), palette = paletteOf(section)
  const other = project.sections.find(s => s.id !== section.id)
  return <>
    <div className="area-head">
      <AreaMenu area={area} project={project} />
      <span className="area-title ellipsis">{section.name}</span>
      <div className="push" />
      <AreaButtons area={area} />
    </div>
    <div className="board" key={section.id}>
      <Boundary resetLabel={tr('Show Another Section')} onReset={other ? () => {
        edit(l => { const p = l.projects.find(x => x.id === project.id); if (p) p.selectedSectionID = other.id })
        setAreaSection(area.id, other.id)
      } : undefined}>
        {board && <StoryboardView project={project} section={section} board={board} />}
        {mood && <MoodboardView project={project} section={section} board={mood} />}
        {palette && <PaletteView project={project} section={section} palette={palette} />}
      </Boundary>
    </div>
  </>
}

/** Keeps Research where it is. */
function AreaLock({ area }: { area: Area }) {
  return <IconButton name={area.locked ? 'lock' : 'unlock'} size={13} className={`area-lock ${area.locked ? 'sel' : ''}`}
    title={area.locked ? tr('Unlock Position') : tr('Lock Position')} onClick={() => toggleLock(area.id)} />
}

/** The quick buttons of an area's bar, shown when the pointer is over the area. */
export function AreaButtons({ area }: { area: Area }) {
  const areas = useAreas()
  const single = isSingle()
  return (
    <div className="area-buttons">
      <IconButton name="splitRight" size={13} title={tr('Split Right')} onClick={() => splitArea(area.id, 'horizontal')} />
      <IconButton name="splitDown" size={13} title={tr('Split Down')} onClick={() => splitArea(area.id, 'vertical')} />
      {!single && <>
        {areas.maximized === area.id
          ? <IconButton name="restore" size={13} title={tr('Restore Area')} onClick={() => toggleMaximized(area.id)} />
          : <IconButton name="maximize" size={13} title={tr('Maximize Area')} onClick={() => toggleMaximized(area.id)} />}
        <IconButton name="x" size={12} title={tr('Close Area')} onClick={() => closeArea(area.id)} />
      </>}
    </div>
  )
}

/** Adds a section of this kind to the project, keeping the sidebar's selection where it was. */
export function newSectionKeepingSelection(kind: SectionKind, project: Project): string {
  let id = ''
  edit(l => {
    const p = l.projects.find(x => x.id === project.id)
    if (!p) return
    const keep = p.selectedSectionID
    id = addSection(p, kind, tr(kindTitle[kind]))
    p.selectedSectionID = keep
  })
  return id
}

/** An area's menu: what it shows, out of the project's sections, the notes and Research, or a new section. */
export function AreaMenu({ area, project }: { area: Area; project: Project }) {
  const shown = area.kind === 'board' ? areaSection(area, project) : undefined
  const show = (kind: 'notes' | 'browse') => { setAreaKind(area.id, kind); setActiveArea(area.id) }
  const items = (): MenuItem[] => [
    ...project.sections.map(s => ({ label: s.name, icon: sectionIcon[kindOf(s)], checked: shown?.id === s.id, onClick: () => showInArea(area.id, s.id, project) })),
    { label: tr('Notes'), icon: 'note', checked: area.kind === 'notes', onClick: () => show('notes') },
    { label: tr('Research'), icon: 'globe', checked: area.kind === 'browse', onClick: () => show('browse') },
    divider,
    { label: tr('Add Section'), icon: 'plus', items: sectionKinds.map(k => ({ label: tr(kindTitle[k]), icon: sectionIcon[k], onClick: () => {
      const id = newSectionKeepingSelection(k, project)
      setAreaSection(area.id, id)
      const fresh = getState().lib.projects.find(p => p.id === project.id)
      if (fresh) setActiveArea(area.id, fresh)
    } })) },
  ]
  const icon = shown ? sectionIcon[kindOf(shown)] : area.kind === 'notes' ? 'note' : 'globe'
  return (
    <MenuButton className="area-type no-drag" title={tr('Choose what this area shows')} items={items}>
      <Icon name={icon} size={13} /><Icon name="down" size={8} />
    </MenuButton>
  )
}
