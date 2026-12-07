import { useEffect, useState } from 'react'
import { boot, edit, flush, redo, undo, useApp, warn, announce, getState } from './store'
import { setSettings, useSettings } from './settings'
import { Sidebar } from './Sidebar'
import { Workspace } from './Workspace'
import { BrowsePanel } from './BrowsePanel'
import { Sheets } from './Sheets'
import { backgroundUrl } from './media'
import { getUI, setUI, useUI } from './ui'
import { openProjectFile, backUp } from './files'
import { exportSection } from './exporting'
import { addSection, newProject } from '../shared/model'
import { navigate } from './store'

export function App() {
  const ready = useApp(s => s.ready)
  const warning = useApp(s => s.warning)
  const notice = useApp(s => s.notice)
  const activity = useApp(s => s.activity)
  const settings = useSettings()
  const [system, setSystem] = useState(matchMedia('(prefers-color-scheme: dark)').matches)
  const win = window.studio.platform === 'win32'
  const fullScreen = useUI(u => u.fullScreen)

  useEffect(() => { void boot() }, [])
  useEffect(() => {
    const m = matchMedia('(prefers-color-scheme: dark)'), on = () => setSystem(m.matches)
    m.addEventListener('change', on)
    return () => m.removeEventListener('change', on)
  }, [])
  const scheme = settings.theme === 'system' ? (system ? 'dark' : 'light') : settings.theme
  useEffect(() => {
    document.documentElement.dataset.scheme = scheme
    document.documentElement.style.setProperty('--accent', /^#[0-9a-f]{6}$/i.test(settings.accent) ? settings.accent : '#C3FF00')
    void window.studio.setTitleBarColors(scheme === 'dark' ? '#ffffff' : '#000000')
  }, [scheme, settings.accent])

  useEffect(() => {
    window.studio.onOpenFile(p => { void openProjectFile(p) })
    window.studio.onFullScreen(on => setUI({ fullScreen: on }))
    window.studio.onMenu(c => {
      const s = getState().lib
      const p = s.projects.find(x => x.id === s.selectedProjectID)
      switch (c) {
        case 'new-project': edit(l => { const id = crypto.randomUUID().toUpperCase(); void id; l.projects.push(newProject('Untitled Project')); l.selectedProjectID = l.projects[l.projects.length - 1].id }); break
        case 'new-section': if (p) edit(l => { addSection(l.projects.find(x => x.id === p.id)!, 'moodboard') }); break
        case 'export': void exportSection(); break
        case 'present': setUI({ present: { from: 0, sectionID: '' } }); break
        case 'deck': setUI({ deck: true }); break
        case 'back-up': void backUp(); break
        case 'open-project': void openProjectFile(); break
        case 'recover': setUI({ recovery: true }); break
        case 'templates': setUI({ templates: true }); break
        case 'find': setUI({ search: true }); break
        case 'browser': setSettings({ showsBrowser: !getSettingsSafe().showsBrowser }); break
        case 'sidebar': setSettings({ sidebarHidden: !getSettingsSafe().sidebarHidden }); break
      }
    })
    const key = (e: KeyboardEvent) => {
      const t = e.target as HTMLElement
      const typing = t instanceof HTMLInputElement || t instanceof HTMLTextAreaElement || t.isContentEditable
      const mod = e.ctrlKey || e.metaKey
      if (mod && e.key.toLowerCase() === 'z' && !typing) { e.preventDefault(); e.shiftKey ? redo() : undo() }
      else if (mod && e.key.toLowerCase() === 'y' && !typing) { e.preventDefault(); redo() }
    }
    addEventListener('keydown', key)
    return () => removeEventListener('keydown', key)
  }, [])

  if (!ready) return <div className="window" />
  const panel = settings.showsBrowser
  return (
    <div className={`window ${win ? 'win' : ''}`} style={{ ['--controls' as string]: win ? '150px' : undefined }}>
      {settings.background && <>
        <div className="bg-layer" style={{ backgroundImage: `url("${backgroundUrl(settings.background)}")` }} />
        <div className="bg-dim" style={{ opacity: settings.dim }} />
      </>}
      {!settings.sidebarHidden && <Sidebar />}
      <Workspace rightmost={!panel} />
      {panel && <BrowsePanel />}
      {(notice || activity) && <div className="notice">{notice ?? activity}</div>}
      {warning && <div className="scrim" onPointerDown={() => warn(undefined)}><div className="sheet" style={{ width: 380 }} onPointerDown={e => e.stopPropagation()}>
        <h2>Frames</h2><p style={{ margin: 0, color: 'var(--text2)' }}>{warning}</p>
        <div className="sheet-footer"><button className="btn primary" onClick={() => warn(undefined)}>OK</button></div></div></div>}
      <Sheets />
      {fullScreen && null}
    </div>
  )
}
import { getSettings } from './settings'
const getSettingsSafe = getSettings
void navigate; void flush; void announce
