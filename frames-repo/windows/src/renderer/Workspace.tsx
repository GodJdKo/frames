import { useState } from 'react'
import {
  BoardSection, Project, SectionKind, addSection, deleteSection, kindOf, kindTitle, moodboardOf, moveSection, paletteOf, renameSection, storyboardOf,
} from '../shared/model'
import { edit, endCoalescing, navigate, useProject } from './store'
import { Icon, IconButton, MenuButton, useContextMenu, setUI } from './ui'
import { setSettings, useSettings } from './settings'
import { MoodboardView } from './Moodboard'
import { StoryboardView } from './Storyboard'
import { PaletteView } from './PaletteView'

const suggestions = ['Graphic Inspiration', 'Colour Grading', 'Visual References', 'Lighting References', 'General Moodboard']

export function Workspace({ rightmost }: { rightmost: boolean }) {
  const project = useProject()
  const settings = useSettings()
  const mac = window.studio.platform === 'darwin'
  if (!project) return <main className="main"><div className="board"><div className="empty-hint">No projects</div></div></main>
  const section = project.sections.find(s => s.id === project.selectedSectionID) ?? project.sections[0]
  const mood = moodboardOf(section), board = storyboardOf(section), palette = paletteOf(section)
  return (
    <main className="main">
      <div className={`header drag ${rightmost ? 'rightmost' : ''}`} style={{ paddingLeft: settings.sidebarHidden && mac ? 84 : 14 }}>
        {settings.sidebarHidden && <IconButton name="sidebar" title="Show the sidebar (Ctrl+Alt+S)" onClick={() => setSettings({ sidebarHidden: false })} />}
        {settings.showTabs ? <SectionTabs project={project} /> : <span className="tab selected">{section.name}</span>}
        <div className="push" />
        <button className={`pill no-drag ${settings.showsBrowser ? 'sel' : ''}`} onClick={() => setSettings({ showsBrowser: !settings.showsBrowser })} title="Browse websites for references (Ctrl+Shift+A)">Browse</button>
      </div>
      <div className="header-line" />
      <div className="board" key={section.id}>
        {board && <StoryboardView project={project} section={section} board={board} />}
        {mood && <MoodboardView project={project} section={section} board={mood} />}
        {palette && <PaletteView project={project} section={section} palette={palette} />}
      </div>
    </main>
  )
}

function SectionTabs({ project }: { project: Project }) {
  const [renaming, setRenaming] = useState<string>()
  const menu = useContextMenu()
  const mutate = (fn: (p: Project) => void) => edit(l => { const p = l.projects.find(x => x.id === project.id); if (p) fn(p) })
  const add = (kind: SectionKind, name?: string) => { let id = ''; mutate(p => { id = addSection(p, kind, name) }); if (!name) setRenaming(id) }
  return (
    <div className="tabs no-drag">
      {project.sections.map((section: BoardSection, index) => {
        const selected = section.id === project.selectedSectionID
        return (
          <div key={section.id} className={`tab ${selected ? 'selected sel' : ''}`} draggable
            onClick={() => { endCoalescing(); navigate(l => { const p = l.projects.find(x => x.id === project.id); if (p) p.selectedSectionID = section.id }) }}
            onDoubleClick={() => setRenaming(section.id)}
            onDragStart={e => e.dataTransfer.setData('text/plain', `section:${section.id}`)}
            onDragOver={e => e.preventDefault()}
            onDrop={e => { const t = e.dataTransfer.getData('text/plain'); if (t.startsWith('section:')) { e.preventDefault(); mutate(p => moveSection(p, t.slice(8), index)) } }}
            onContextMenu={e => menu.open(e, [
              { label: 'Rename', onClick: () => setRenaming(section.id) },
              { label: 'Move Left', disabled: index === 0, onClick: () => mutate(p => moveSection(p, section.id, index - 1)) },
              { label: 'Move Right', disabled: index === project.sections.length - 1, onClick: () => mutate(p => moveSection(p, section.id, index + 1)) },
              { label: '', divider: true },
              { label: 'Close Section', danger: true, disabled: project.sections.length < 2, onClick: () => mutate(p => deleteSection(p, section.id)) },
            ])}>
            {renaming === section.id
              ? <input className="rename" autoFocus defaultValue={section.name} style={{ width: 130 }} onFocus={e => e.target.select()} onClick={e => e.stopPropagation()}
                  onBlur={e => { setRenaming(undefined); mutate(p => renameSection(p, section.id, e.target.value)) }}
                  onKeyDown={e => { if (e.key === 'Enter') e.currentTarget.blur(); if (e.key === 'Escape') { setRenaming(undefined) } }} />
              : <span>{section.name}</span>}
            {project.sections.length > 1 && <button className="x" title="Close this section" onClick={e => { e.stopPropagation(); mutate(p => deleteSection(p, section.id)) }}><Icon name="x" size={9} /></button>}
          </div>
        )
      })}
      <MenuButton className="icon-btn" title="New section" items={[
        ...(['moodboard', 'palette', 'typography', 'storyboard'] as SectionKind[]).map(k => ({ label: kindTitle[k], onClick: () => add(k) })),
        { label: '', divider: true }, ...suggestions.map(n => ({ label: n, onClick: () => add('moodboard', n) })),
      ]}><Icon name="plus" size={14} /></MenuButton>
      {menu.element}
    </div>
  )
}
void kindOf; void setUI
