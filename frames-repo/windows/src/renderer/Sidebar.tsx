import { useRef, useState } from 'react'
import {
  Project, BoardSection, SectionKind, kindOf, kindTitle, edit as editCopy, addSection, deleteSection, moveSection, renameSection,
  addProject, deleteProject, builtInTemplates, uniqueName, moveItem, TemplateSection,
} from '../shared/model'
import { edit, navigate, useLibrary, endCoalescing, announce, warn } from './store'
import { Icon, IconButton, ColorRow, Popover, useContextMenu, MenuButton, MenuItem, setUI } from './ui'
import { LogoMark } from './LogoMark'
import { setSettings, useSettings } from './settings'
import { backUp } from './files'

const sectionIcon: Record<SectionKind, string> = { moodboard: 'grid', storyboard: 'camera', palette: 'tint', typography: 'text' }

function Rename({ initial, onDone }: { initial: string; onDone: (name: string | null) => void }) {
  const [text, setText] = useState(initial)
  const done = useRef(false)
  const finish = (v: string | null) => { if (!done.current) { done.current = true; onDone(v) } }
  return <input className="rename" autoFocus value={text} onFocus={e => e.target.select()} onChange={e => setText(e.target.value)} style={{ width: '100%' }}
    onBlur={() => finish(text)} onKeyDown={e => { if (e.key === 'Enter') finish(text); if (e.key === 'Escape') finish(null) }} onClick={e => e.stopPropagation()} />
}

export function Sidebar() {
  const lib = useLibrary()
  const settings = useSettings()
  const [renaming, setRenaming] = useState<string>()
  const [colouring, setColouring] = useState<{ id: string; at: { x: number; y: number } }>()
  const [pendingDelete, setPendingDelete] = useState<Project>()
  const menu = useContextMenu()
  const mac = window.studio.platform === 'darwin'

  const newProject = (sections?: TemplateSection[] | import('../shared/model').UserTemplate, name?: string) => {
    let id = ''
    edit(l => { id = addProject(l, uniqueName(l.projects.map(p => p.name), name ?? 'Untitled Project'), sections) })
    setRenaming(id)
  }
  const drop = (e: React.DragEvent, prefix: string, apply: (id: string) => void) => {
    const text = e.dataTransfer.getData('text/plain')
    if (text.startsWith(prefix)) { e.preventDefault(); apply(text.slice(prefix.length)) }
  }
  const newMenu = (): MenuItem[] => [
    { label: 'Blank Project', onClick: () => newProject() }, { label: '', divider: true },
    ...(Object.keys(builtInTemplates) as (keyof typeof builtInTemplates)[]).map(n => ({ label: n, onClick: () => newProject(builtInTemplates[n], n) })),
    ...(lib.templates?.length ? [{ label: '', divider: true }, ...lib.templates.map(t => ({ label: t.name, onClick: () => newProject(t, t.name) }))] : []),
    { label: '', divider: true }, { label: 'Manage Templates…', onClick: () => setUI({ templates: true }) },
  ]

  return (
    <aside className={`sidebar ${settings.background ? 'over-picture' : ''}`} style={{ ['--traffic' as string]: '0px' }}>
      <div className="side-top drag">
        <div className="logo-wrap"><LogoMark size={26} /></div>
        <div className="spacer" />
        <IconButton name="sidebar" title="Hide the sidebar (Ctrl+Alt+S)" onClick={() => setSettings({ sidebarHidden: true })} />
      </div>
      <button className="search-row no-drag" onClick={() => setUI({ search: true })} title="Find in all projects">
        <Icon name="search" size={14} /> Search <kbd>{mac ? '⌘F' : 'Ctrl+F'}</kbd>
      </button>
      <div className="side-scroll scrolling-thin">
        <div className="side-heading">Projects</div>
        {lib.projects.map(project => {
          const selected = project.id === lib.selectedProjectID
          return (
            <div key={project.id}>
              <div className={`project-row ${selected ? 'selected sel' : ''}`} draggable
                onClick={() => { endCoalescing(); navigate(l => { l.selectedProjectID = project.id }) }}
                onDoubleClick={() => setRenaming(project.id)}
                onDragStart={e => e.dataTransfer.setData('text/plain', `project:${project.id}`)}
                onDragOver={e => e.preventDefault()}
                onDrop={e => drop(e, 'project:', id => edit(l => { moveItem(l.projects, l.projects.findIndex(p => p.id === id), l.projects.findIndex(p => p.id === project.id)) }))}
                onContextMenu={e => menu.open(e, [
                  { label: 'Rename', onClick: () => setRenaming(project.id) },
                  { label: 'Colour…', onClick: () => setColouring({ id: project.id, at: { x: e.clientX, y: e.clientY } }) },
                  { label: '', divider: true },
                  { label: 'Save as Template…', onClick: () => setUI({ saveTemplate: project.id }) },
                  { label: 'Back Up…', onClick: () => backUp(project.id) },
                  { label: '', divider: true },
                  { label: 'Delete…', danger: true, onClick: () => setPendingDelete(project) },
                ])}>
                <span className="dot-color" style={{ background: project.color ?? 'var(--text3)' }} />
                {renaming === project.id
                  ? <Rename initial={project.name} onDone={n => { setRenaming(undefined); const t = n?.trim(); if (t) edit(l => { const p = l.projects.find(x => x.id === project.id); if (p) p.name = t }) }} />
                  : <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{project.name}</span>}
              </div>
              {selected && <>
                {project.sections.map(section => (
                  <SectionRow key={section.id} project={project} section={section} renaming={renaming === section.id} setRenaming={setRenaming} menu={menu} />
                ))}
                <MenuButton className="add-section no-drag" title="Add a section to this project"
                  items={(Object.keys(sectionIcon) as SectionKind[]).map(k => ({ label: kindTitle[k], icon: sectionIcon[k], onClick: () => { let id = ''; edit(l => { id = addSection(l.projects.find(p => p.id === project.id)!, k) }); setRenaming(id) } }))}>
                  <Icon name="plus" size={10} /> Section
                </MenuButton>
              </>}
            </div>
          )
        })}
        <MenuButton className="new-project no-drag" items={newMenu}><Icon name="plus" size={13} /> New Project</MenuButton>
      </div>
      <div className="side-bottom"><IconButton name="gear" title="Settings" onClick={() => setUI({ settings: true })} /></div>
      {menu.element}
      {colouring && <Popover at={colouring.at} onClose={() => setColouring(undefined)} width={230}>
        <div style={{ fontWeight: 600, marginBottom: 10 }}>Project colour</div>
        <ColorRow selected={lib.projects.find(p => p.id === colouring.id)?.color} onPick={hex => edit(l => { const p = l.projects.find(x => x.id === colouring.id); if (p) p.color = hex })} />
        <button className="btn" style={{ marginTop: 12 }} onClick={() => { edit(l => { const p = l.projects.find(x => x.id === colouring.id); if (p) delete p.color }); setColouring(undefined) }}>No colour</button>
      </Popover>}
      {pendingDelete && <div className="scrim" onPointerDown={e => { if (e.target === e.currentTarget) setPendingDelete(undefined) }}><div className="sheet" style={{ width: 360 }}>
        <h2>Delete “{pendingDelete.name}”?</h2>
        <p style={{ color: 'var(--text2)', margin: 0 }}>Its sections, images and notes are removed. You can undo this until you quit.</p>
        <div className="sheet-footer"><button className="btn" onClick={() => setPendingDelete(undefined)}>Cancel</button>
          <button className="btn danger" onClick={() => { const id = pendingDelete.id; setPendingDelete(undefined); edit(l => deleteProject(l, id)) }}>Delete Project</button></div>
      </div></div>}
    </aside>
  )
}

function SectionRow({ project, section, renaming, setRenaming, menu }: {
  project: Project; section: BoardSection; renaming: boolean; setRenaming: (id?: string) => void; menu: ReturnType<typeof useContextMenu>
}) {
  const selected = section.id === project.selectedSectionID
  const kind = kindOf(section)
  const mutate = (fn: (p: Project) => void) => edit(l => { const p = l.projects.find(x => x.id === project.id); if (p) fn(p) })
  return (
    <div className={`section-row ${selected ? 'sel' : ''}`} draggable
      onClick={() => { endCoalescing(); navigate(l => { const p = l.projects.find(x => x.id === project.id); if (p) p.selectedSectionID = section.id }) }}
      onDoubleClick={() => setRenaming(section.id)}
      onDragStart={e => { e.stopPropagation(); e.dataTransfer.setData('text/plain', `section:${section.id}`) }}
      onDragOver={e => e.preventDefault()}
      onDrop={e => { const t = e.dataTransfer.getData('text/plain'); if (t.startsWith('section:')) { e.preventDefault(); e.stopPropagation(); mutate(p => moveSection(p, t.slice(8), p.sections.findIndex(s => s.id === section.id))) } }}
      onContextMenu={e => menu.open(e, [
        { label: 'Rename', onClick: () => setRenaming(section.id) },
        { label: 'Close Section', danger: true, disabled: project.sections.length < 2, onClick: () => mutate(p => deleteSection(p, section.id)) },
      ])}>
      <Icon name={sectionIcon[kind]} size={12} />
      {renaming
        ? <Rename initial={section.name} onDone={n => { setRenaming(undefined); if (n) mutate(p => renameSection(p, section.id, n)) }} />
        : <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{section.name}</span>}
      {project.sections.length > 1 && <button className="x" title="Close this section" onClick={e => { e.stopPropagation(); mutate(p => deleteSection(p, section.id)) }}><Icon name="x" size={9} /></button>}
    </div>
  )
}
void editCopy; void announce; void warn
