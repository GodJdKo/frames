import { tr } from '../shared/i18n'
import { useState } from 'react'
import {
  BoardSection, Project, SectionKind, addSection, closeSection, kindTitle, moodboardOf, moveSection, openSections, paletteOf, renameSection, selectSection, storyboardOf,
} from '../shared/model'
import { edit, endCoalescing, navigate, useProject } from './store'
import { Icon, IconButton, MenuButton, Rename, divider, endTextEditing, sectionIcon, useContextMenu } from './ui'
import { setSettings, useSettings } from './settings'
import { createProject, sectionKinds } from './Sidebar'
import { MoodboardView } from './Moodboard'
import { StoryboardView } from './Storyboard'
import { PaletteView } from './PaletteView'

const suggestions = [tr('Graphic Inspiration'), tr('Colour Grading'), tr('Visual References'), tr('Lighting References'), tr('General Moodboard')]

export function Workspace({ rightmost }: { rightmost: boolean }) {
  const project = useProject()
  const settings = useSettings()
  if (!project) return (
    <main className="main"><div className="board"><div className="no-projects"><span className="secondary">{tr('No projects')}</span><button className="btn" onClick={() => createProject()}>{tr('New Project')}</button></div></div></main>
  )
  const section = project.sections.find(s => s.id === project.selectedSectionID) ?? project.sections[0]
  const mood = moodboardOf(section), board = storyboardOf(section), palette = paletteOf(section)
  return (
    <main className="main">
      <div className={`header drag ${rightmost ? 'rightmost' : ''}`}>
        {settings.sidebarHidden && <IconButton name="sidebar" title={tr('Show the sidebar (Ctrl+Alt+S)')} onClick={() => setSettings({ sidebarHidden: false })} />}
        {settings.showTabs ? <SectionTabs project={project} /> : <span className="section-title">{section.name}</span>}
        <div className="push" />
        <button className={`pill no-drag ${settings.showsBrowser ? 'sel' : ''}`} onClick={() => setSettings({ showsBrowser: !settings.showsBrowser })} title={tr('Browse websites for references (Ctrl+Shift+A)')}>{tr('Browse')}</button>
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
  // Closing a tab only hides it. The section stays in the project and in the sidebar, where it can also be deleted.
  const close = (id: string) => { endTextEditing(); endCoalescing(); navigate(l => { const p = l.projects.find(x => x.id === project.id); if (p) closeSection(p, id) }) }
  const tabs = openSections(project)
  const place = (id: string) => project.sections.findIndex(s => s.id === id)
  return (
    <div className="tabs no-drag">
      {tabs.map((section: BoardSection, index) => {
        const selected = section.id === project.selectedSectionID
        return (
          <div key={section.id} className={`tab ${selected ? 'selected sel' : ''}`} draggable={renaming !== section.id}
            onClick={() => { endTextEditing(); endCoalescing(); navigate(l => { const p = l.projects.find(x => x.id === project.id); if (p) selectSection(p, section.id) }) }}
            onDoubleClick={() => setRenaming(section.id)}
            onDragStart={e => e.dataTransfer.setData('text/plain', `section:${section.id}`)}
            onDragOver={e => e.preventDefault()}
            onDrop={e => { const t = e.dataTransfer.getData('text/plain'); if (t.startsWith('section:')) { e.preventDefault(); mutate(p => moveSection(p, t.slice(8), place(section.id))) } }}
            onContextMenu={e => menu.open(e, [
              { label: tr('Rename'), onClick: () => setRenaming(section.id) },
              { label: tr('Move Left'), disabled: index === 0, onClick: () => mutate(p => moveSection(p, section.id, place(tabs[index - 1].id))) },
              { label: tr('Move Right'), disabled: index === tabs.length - 1, onClick: () => mutate(p => moveSection(p, section.id, place(tabs[index + 1].id))) },
              divider,
              { label: tr('Close Section'), disabled: tabs.length < 2, onClick: () => close(section.id) },
            ])}>
            {renaming === section.id
              ? <Rename initial={section.name} style={{ width: 130 }} onDone={n => { setRenaming(undefined); if (n) mutate(p => renameSection(p, section.id, n)) }} />
              : <span>{section.name}</span>}
            {tabs.length > 1 && <button className="x" title={tr('Close this section')} aria-label={tr('Close this section')} onClick={e => { e.stopPropagation(); close(section.id) }}><Icon name="x" size={8} /></button>}
          </div>
        )
      })}
      <MenuButton className="icon-btn add-tab" title={tr('New section')} items={[
        ...sectionKinds.map(k => ({ label: tr(kindTitle[k]), icon: sectionIcon[k], onClick: () => add(k) })),
        divider, ...suggestions.map(n => ({ label: n, onClick: () => add('moodboard', n) })),
      ]}><Icon name="plus" size={13} /></MenuButton>
      {menu.element}
    </div>
  )
}
