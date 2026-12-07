import { useEffect, useMemo, useState } from 'react'
import { Library, SectionKind, TemplateSection, UUID, deleteTemplate, kindTitle, saveTemplate, search, setTemplate } from '../shared/model'
import { announce, edit, navigate, useApp } from './store'
import { setSettings, useSettings } from './settings'
import { ColorRow, Icon, Sheet, setUI, useUI } from './ui'
import { assetUrl } from './media'
import { addFonts } from './Moodboard'
import { exportDeck } from './exporting'
import { CropSheet, InfoSheet, PaletteSheet, PresentView, ShotSheet, SketchSheet } from './MediaSheets'

export function Sheets() {
  const ui = useUI(u => u)
  useEffect(() => { if (ui.deck) { setUI({ deck: false }); void exportDeck() } }, [ui.deck])
  return (
    <>
      {ui.search && <SearchSheet />}
      {ui.settings && <SettingsSheet />}
      {ui.templates && <TemplatesSheet />}
      {ui.saveTemplate && <SaveTemplateSheet projectID={ui.saveTemplate} />}
      {ui.recovery && <RecoverySheet />}
      {ui.installedFonts && <InstalledFontsSheet sectionID={ui.installedFonts.sectionID} />}
      {ui.info && <InfoSheet asset={ui.info} />}
      {ui.shot && <ShotSheet {...ui.shot} />}
      {ui.palette && <PaletteSheet {...ui.palette} />}
      {ui.crop && <CropSheet {...ui.crop} />}
      {ui.sketch && <SketchSheet {...ui.sketch} />}
      {ui.present && <PresentView {...ui.present} />}
    </>
  )
}

// MARK: Search

function SearchSheet() {
  const lib = useApp(s => s.lib)
  const [query, setQuery] = useState('')
  const [index, setIndex] = useState(0)
  const results = useMemo(() => search(lib, query, 60), [lib, query])
  const close = () => setUI({ search: false })
  const open = (r: (typeof results)[number]) => {
    navigate(l => { l.selectedProjectID = r.projectID; const p = l.projects.find(x => x.id === r.projectID); if (p) p.selectedSectionID = r.sectionID })
    close()
  }
  return (
    <Sheet onClose={close} width={560}>
      <input autoFocus className="search-input" placeholder="Search projects, notes, tags, sources, colours…" value={query}
        onChange={e => { setQuery(e.target.value); setIndex(0) }}
        onKeyDown={e => {
          if (e.key === 'ArrowDown') { e.preventDefault(); setIndex(i => Math.min(i + 1, results.length - 1)) }
          else if (e.key === 'ArrowUp') { e.preventDefault(); setIndex(i => Math.max(i - 1, 0)) }
          else if (e.key === 'Enter' && results[index]) open(results[index])
        }} />
      <div className="results">
        {results.map((r, i) => (
          <button key={r.itemID} className={`result ${i === index ? 'sel' : ''}`} onClick={() => open(r)} onMouseEnter={() => setIndex(i)}>
            {r.asset ? <img src={assetUrl(r.asset.fileName)} alt="" /> : <span className="thumb" />}
            <span className="t"><b>{r.title || 'Untitled'}</b><small>{r.location}</small></span>
          </button>
        ))}
        {query.trim() && !results.length && <p className="none">Nothing found</p>}
      </div>
    </Sheet>
  )
}

// MARK: Settings

function SettingsSheet() {
  const s = useSettings()
  const [hex, setHex] = useState(s.accent)
  const [token, setToken] = useState('')
  const [arena, setArena] = useState<{ connected: boolean; user?: { name: string }; problem?: string }>()
  const close = () => setUI({ settings: false })
  useEffect(() => { void window.studio.arenaToken().then(setArena) }, [])
  const applyHex = (v: string) => { setHex(v); if (/^#[0-9a-f]{6}$/i.test(v)) setSettings({ accent: v.toUpperCase() }) }
  return (
    <Sheet title="Settings" onClose={close} width={460} footer={<button className="btn primary" onClick={close}>Done</button>}>
      <div className="setting"><span>Theme</span>
        <div className="seg">{(['system', 'light', 'dark'] as const).map(t => <button key={t} className={s.theme === t ? 'sel' : ''} onClick={() => setSettings({ theme: t })}>{t[0].toUpperCase() + t.slice(1)}</button>)}</div></div>
      <div className="setting col"><span>Accent colour</span>
        <ColorRow selected={s.accent} onPick={h => applyHex(h)} />
        <div style={{ display: 'flex', gap: 8 }}><input value={hex} onChange={e => applyHex(e.target.value)} placeholder="#C3FF00" style={{ width: 120 }} />
          <button className="btn" onClick={() => applyHex('#C3FF00')}>Reset</button></div></div>
      <div className="setting"><span>Section tabs</span>
        <label className="check"><input type="checkbox" checked={s.showTabs} onChange={e => setSettings({ showTabs: e.target.checked })} /> Show tabs above the board</label></div>
      <div className="setting col"><span>Background picture</span>
        <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
          <button className="btn" onClick={async () => { const name = await window.studio.chooseBackground(); if (name) setSettings({ background: name }) }}>Choose…</button>
          <button className="btn" disabled={!s.background} onClick={async () => { await window.studio.clearBackground(); setSettings({ background: '' }) }}>Remove</button>
          <input type="range" min={0} max={0.9} step={0.05} value={s.dim} disabled={!s.background} title="How much it is dimmed" onChange={e => setSettings({ dim: +e.target.value })} style={{ flex: 1 }} /></div></div>
      <div className="setting col"><span>Are.na</span>
        {arena?.connected
          ? <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}><span>Connected{arena.user ? ` as ${arena.user.name}` : ''}</span>
              <button className="btn" onClick={async () => setArena(await window.studio.setArenaToken(null))}>Disconnect</button></div>
          : <div style={{ display: 'flex', gap: 8 }}><input type="password" value={token} onChange={e => setToken(e.target.value)} placeholder="Personal access token" />
              <button className="btn" disabled={!token.trim()} onClick={async () => { try { setArena(await window.studio.setArenaToken(token.trim())); setToken('') } catch (e) { announce((e as Error).message) } }}>Connect</button></div>}
        <small style={{ color: 'var(--text3)' }}>Optional. Lets private channels and blocks be added at full size. Stored encrypted on this computer.</small></div>
    </Sheet>
  )
}

// MARK: Templates

function SaveTemplateSheet({ projectID }: { projectID: UUID }) {
  const lib = useApp(s => s.lib)
  const [name, setName] = useState(lib.projects.find(p => p.id === projectID)?.name ?? '')
  const [content, setContent] = useState(false)
  const close = () => setUI({ saveTemplate: undefined })
  const save = () => { edit(l => { saveTemplate(l, projectID, name.trim(), content) }); close() }
  return (
    <Sheet title="Save as Template" onClose={close} width={400} footer={<><button className="btn" onClick={close}>Cancel</button><button className="btn primary" disabled={!name.trim()} onClick={save}>Save</button></>}>
      <label className="field">Template name<input autoFocus value={name} onChange={e => setName(e.target.value)} onKeyDown={e => { if (e.key === 'Enter' && name.trim()) save() }} /></label>
      <label className="check"><input type="checkbox" checked={content} onChange={e => setContent(e.target.checked)} /> Include images, text, sketches and soundtrack</label>
      <p style={{ color: 'var(--text2)', fontSize: 12 }}>{content ? 'New projects start as a copy of everything here.' : 'New projects get the same sections and board settings, empty.'}</p>
    </Sheet>
  )
}

interface Row { key: string; id?: UUID; name: string; kind: SectionKind }
function TemplatesSheet() {
  const lib = useApp(s => s.lib)
  const [draft, setDraft] = useState<{ id?: UUID; name: string; rows: Row[] }>()
  const close = () => setUI({ templates: false })
  const kinds: SectionKind[] = ['moodboard', 'storyboard', 'palette', 'typography']
  if (draft) {
    const set = (i: number, patch: Partial<Row>) => setDraft({ ...draft, rows: draft.rows.map((r, k) => (k === i ? { ...r, ...patch } : r)) })
    const move = (i: number, d: number) => { const rows = [...draft.rows]; const [r] = rows.splice(i, 1); rows.splice(i + d, 0, r); setDraft({ ...draft, rows }) }
    const save = () => {
      const sections: TemplateSection[] = draft.rows.map(r => ({ id: r.id, name: r.name.trim() || kindTitle[r.kind], kind: r.kind }))
      edit(l => setTemplate(l, draft.id, draft.name.trim(), sections)); setDraft(undefined)
    }
    return (
      <Sheet title={draft.id ? 'Edit Template' : 'New Template'} onClose={() => setDraft(undefined)} width={460}
        footer={<><button className="btn" onClick={() => setDraft({ ...draft, rows: [...draft.rows, { key: crypto.randomUUID(), name: '', kind: 'moodboard' }] })}>Add Section</button><span style={{ flex: 1 }} />
          <button className="btn" onClick={() => setDraft(undefined)}>Cancel</button><button className="btn primary" disabled={!draft.name.trim() || !draft.rows.length} onClick={save}>Save</button></>}>
        <label className="field">Template name<input autoFocus value={draft.name} onChange={e => setDraft({ ...draft, name: e.target.value })} /></label>
        <p style={{ color: 'var(--text2)', fontSize: 12, marginTop: 0 }}>Choose the sections a new project starts with.</p>
        {draft.rows.map((r, i) => (
          <div key={r.key} className="row-edit">
            <select value={r.kind} disabled={!!r.id} onChange={e => set(i, { kind: e.target.value as SectionKind })}>{kinds.map(k => <option key={k} value={k}>{kindTitle[k]}</option>)}</select>
            <input value={r.name} placeholder="Section name" onChange={e => set(i, { name: e.target.value })} />
            <button className="icon-btn" title="Move up" disabled={i === 0} onClick={() => move(i, -1)}><Icon name="down" size={13} className="flip" /></button>
            <button className="icon-btn" title="Move down" disabled={i === draft.rows.length - 1} onClick={() => move(i, 1)}><Icon name="down" size={13} /></button>
            <button className="icon-btn" title="Remove" onClick={() => setDraft({ ...draft, rows: draft.rows.filter((_, k) => k !== i) })}><Icon name="x" size={13} /></button>
          </div>
        ))}
      </Sheet>
    )
  }
  const templates = lib.templates ?? []
  return (
    <Sheet title="My Templates" onClose={close} width={460} footer={<><button className="btn" onClick={() => setDraft({ name: '', rows: [{ key: crypto.randomUUID(), name: 'Moodboard', kind: 'moodboard' }] })}>New Template</button><span style={{ flex: 1 }} /><button className="btn primary" onClick={close}>Done</button></>}>
      {!templates.length && <p style={{ color: 'var(--text2)' }}>None yet. Make one here, or right-click a project and choose Save as Template.</p>}
      {templates.map(t => (
        <div key={t.id} className="row-edit">
          <div style={{ flex: 1, minWidth: 0 }}><div>{t.name}</div><small style={{ color: 'var(--text3)' }}>{t.project.sections.map(s => s.name).join(', ')}</small></div>
          <button className="btn" onClick={() => setDraft({ id: t.id, name: t.name, rows: t.project.sections.map(s => ({ key: s.id, id: s.id, name: s.name, kind: 'storyboard' in s.content ? 'storyboard' : 'palette' in s.content ? 'palette' : s.content.moodboard._0.purpose === 'typography' ? 'typography' : 'moodboard' })) })}>Edit</button>
          <button className="btn danger" onClick={() => edit(l => deleteTemplate(l, t.id))}>Delete</button>
        </div>
      ))}
    </Sheet>
  )
}

// MARK: Recovery

function RecoverySheet() {
  const [list, setList] = useState<{ date: string; library: Library }[]>()
  const [confirm, setConfirm] = useState<{ date: string; library: Library }>()
  const close = () => setUI({ recovery: false })
  useEffect(() => { void window.studio.snapshots().then(setList) }, [])
  const restore = (snap: Library) => {
    edit(l => { l.projects = snap.projects; l.selectedProjectID = snap.selectedProjectID; l.info = snap.info; l.templates = snap.templates })
    announce('Restored. Undo brings back what you had.'); close()
  }
  const count = (l: Library) => `${l.projects.length} project${l.projects.length === 1 ? '' : 's'}`
  return (
    <Sheet title="Recover an earlier version" onClose={close} width={440} footer={<button className="btn" onClick={close}>Close</button>}>
      <p style={{ color: 'var(--text2)', marginTop: 0 }}>Frames keeps a copy for each day you use it, for two weeks.</p>
      {!list && <p>Looking…</p>}
      {list && !list.length && <p>No earlier versions yet.</p>}
      {list?.map(s => (
        <div key={s.date} className="row-edit"><div style={{ flex: 1 }}>{s.date}<br /><small style={{ color: 'var(--text3)' }}>{count(s.library)}</small></div>
          {confirm?.date === s.date ? <><button className="btn" onClick={() => setConfirm(undefined)}>Cancel</button><button className="btn danger" onClick={() => restore(s.library)}>Replace current</button></>
            : <button className="btn" onClick={() => setConfirm(s)}>Restore</button>}</div>
      ))}
    </Sheet>
  )
}

// MARK: Installed fonts

function InstalledFontsSheet({ sectionID }: { sectionID: UUID }) {
  const lib = useApp(s => s.lib)
  const project = lib.projects.find(p => p.sections.some(s => s.id === sectionID))
  const [fonts, setFonts] = useState<{ family: string; style: string; postscriptName: string }[]>()
  const [problem, setProblem] = useState<string>()
  const [query, setQuery] = useState('')
  const [chosen, setChosen] = useState<Set<string>>(new Set())
  const close = () => setUI({ installedFonts: undefined })
  useEffect(() => {
    if (!window.queryLocalFonts) { setProblem('Installed fonts can’t be listed here. Use Fonts from a Folder instead.'); return }
    window.queryLocalFonts().then(list => setFonts(list.sort((a, b) => a.family.localeCompare(b.family) || a.style.localeCompare(b.style)))).catch(() => setProblem('Frames wasn’t allowed to list the installed fonts.'))
  }, [])
  const shown = (fonts ?? []).filter(f => `${f.family} ${f.style}`.toLowerCase().includes(query.toLowerCase())).slice(0, 300)
  const add = () => {
    if (!project) return
    addFonts(project.id, sectionID, (fonts ?? []).filter(f => chosen.has(f.postscriptName)).map(f => ({ postScript: f.postscriptName, family: f.family, style: f.style })))
    close()
  }
  return (
    <Sheet title="Installed fonts" onClose={close} width={460} footer={<><button className="btn" onClick={close}>Cancel</button><button className="btn primary" disabled={!chosen.size} onClick={add}>Add {chosen.size || ''}</button></>}>
      {problem ? <p>{problem}</p> : !fonts ? <p>Loading…</p> : <>
        <input autoFocus placeholder="Filter" value={query} onChange={e => setQuery(e.target.value)} />
        <div className="font-list">{shown.map(f => (
          <label key={f.postscriptName} className="check"><input type="checkbox" checked={chosen.has(f.postscriptName)}
            onChange={() => setChosen(s => { const n = new Set(s); n.has(f.postscriptName) ? n.delete(f.postscriptName) : n.add(f.postscriptName); return n })} />
            <span style={{ fontFamily: `'${f.family}'` }}>{f.family}</span> <small style={{ color: 'var(--text3)' }}>{f.style}</small></label>
        ))}</div></>}
    </Sheet>
  )
}
