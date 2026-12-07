import { useEffect, useRef, useState } from 'react'
import { isPinPage, arenaBlockID, pinterestCandidates } from '../shared/web'
import { boardInsert, moodboardOf, storyboardOf, uuid, type Point } from '../shared/model'
import { openSpot, placement } from '../shared/board'
import { announce, edit, getState } from './store'
import { Icon, IconButton, MenuButton, setUI } from './ui'
import { getSettings, setSettings, toggleFavourite, useFavourites, useSettings } from './settings'
import { Imported, importWeb, rememberWebDrag, resolveArena, webPickFrom } from './media'
import type { WebviewElement } from './webview.d'

const sites: Record<string, { name: string; url: string }> = {
  arena: { name: 'Are.na', url: 'https://www.are.na/' },
  pinterest: { name: 'Pinterest', url: 'https://www.pinterest.com/' },
}

/** Puts what was imported on the board that is open. */
export function addToOpenBoard(list: Imported[]) {
  if (!list.length) return
  const lib = getState().lib
  const project = lib.projects.find(p => p.id === lib.selectedProjectID)
  const section = project?.sections.find(s => s.id === project.selectedSectionID)
  if (!project || !section) return
  const assets = list.map(i => i.asset)
  if (!moodboardOf(section) && !storyboardOf(section)) { setUI({ palette: { asset: assets[0], sectionID: section.id } }); return }
  edit(l => {
    const s = l.projects.find(p => p.id === project.id)?.sections.find(x => x.id === section.id)
    if (!s) return
    const m = moodboardOf(s), b = storyboardOf(s)
    if (b) boardInsert(b, assets)
    if (m) {
      const spot = openSpot(m)
      const frames = placement(assets, [spot[0] + 220, spot[1] + 180] as Point)
      assets.forEach((asset, k) => m.items.push({ id: uuid(), content: { image: { _0: asset } }, frame: frames[k], note: '' }))
    }
  })
  announce(`Added ${assets.length} to ${section.name}`)
}

export function BrowsePanel() {
  const settings = useSettings()
  const favourites = useFavourites()
  const view = useRef<WebviewElement>(null)
  const [preload, setPreload] = useState<string>()
  const [url, setUrl] = useState('')
  const [address, setAddress] = useState('')
  const [nav, setNav] = useState({ back: false, forward: false })
  const [resizing, setResizing] = useState(false)
  const siteRef = useRef(settings.browseSite)
  siteRef.current = settings.browseSite

  const home = settings.browseSite in sites ? sites[settings.browseSite].url : settings.browseSite
  const [start] = useState(home)

  useEffect(() => { void window.studio.webviewPreload().then(setPreload) }, [])
  useEffect(() => {
    const el = view.current
    if (!el || !preload) return
    const sync = () => { try { setUrl(el.getURL()); setAddress(el.getURL()); setNav({ back: el.canGoBack(), forward: el.canGoForward() }) } catch { /* not ready yet */ } }
    const message = async (e: Event) => {
      const { channel, args } = e as unknown as { channel: string; args: [{ link: string; image: string; title: string }] }
      if (channel === 'frames-drag') rememberWebDrag(args[0], siteRef.current)
      if (channel === 'frames-add') {
        const pick = webPickFrom(args[0], siteRef.current, el.getURL())
        if (!pick) { announce('That one can’t be added from here'); return }
        announce('Adding…')
        addToOpenBoard(await importWeb([await resolveArena(pick)]))
      }
    }
    const events = ['did-navigate', 'did-navigate-in-page', 'dom-ready', 'did-stop-loading']
    events.forEach(n => el.addEventListener(n, sync))
    el.addEventListener('ipc-message', message)
    return () => { events.forEach(n => el.removeEventListener(n, sync)); el.removeEventListener('ipc-message', message) }
  }, [preload])

  // Changing site loads its home page.
  const first = useRef(true)
  useEffect(() => {
    if (first.current) { first.current = false; return }
    const el = view.current
    if (el) void el.loadURL(home).catch(() => undefined)
  }, [home])

  const go = (text: string) => {
    let t = text.trim()
    if (!t) return
    if (!/^[a-z]+:\/\//i.test(t)) t = /\s/.test(t) || !t.includes('.') ? `https://www.google.com/search?q=${encodeURIComponent(t)}` : `https://${t}`
    void view.current?.loadURL(t).catch(() => undefined)
  }
  const starred = favourites.some(f => f.url === url)
  const pin = isPinPage(url)
  const block = arenaBlockID(url)

  const addThisPage = async () => {
    const el = view.current
    if (!el) return
    announce('Adding…')
    try {
      if (block !== undefined) { addToOpenBoard(await importWeb([await resolveArena({ urls: [`arena-block:${url}`] })])); return }
      const image = String(await el.executeJavaScript(`document.querySelector('meta[property="og:image"]')?.content || ''`))
      if (!image) { announce('No picture found on this page'); return }
      addToOpenBoard(await importWeb([{ urls: pinterestCandidates(image), info: { source: url } }]))
    } catch (e) { announce((e as Error).message) }
  }

  const startResize = (e: React.PointerEvent) => {
    e.currentTarget.setPointerCapture(e.pointerId)
    setResizing(true)
    const move = (ev: PointerEvent) => setSettings({ browseWidth: Math.round(Math.min(Math.max(innerWidth - ev.clientX - 8, 320), innerWidth * 0.8)) })
    const up = () => { setResizing(false); removeEventListener('pointermove', move); removeEventListener('pointerup', up) }
    addEventListener('pointermove', move); addEventListener('pointerup', up)
  }
  const expanded = settings.browseExpanded
  const width = expanded ? `calc(100vw - ${settings.sidebarHidden ? 16 : 248}px)` : settings.browseWidth

  const siteName = settings.browseSite in sites ? sites[settings.browseSite].name : favourites.find(f => f.url === settings.browseSite)?.name ?? 'Web'
  return (
    <aside className="browse" style={{ width }}>
      {!expanded && <div className={`browse-handle no-drag ${resizing ? 'live' : ''}`} onPointerDown={startResize}><i /></div>}
      <div className="browse-card">
        <div className="browse-head drag">
          <MenuButton className="site-btn no-drag" title="Choose a site" items={() => [
            ...Object.entries(sites).map(([id, s]) => ({ label: s.name, checked: settings.browseSite === id, onClick: () => setSettings({ browseSite: id }) })),
            ...(favourites.length ? [{ label: '', divider: true }, ...favourites.map(f => ({ label: f.name, checked: settings.browseSite === f.url, onClick: () => setSettings({ browseSite: f.url }) }))] : []),
          ]}>{siteName} <Icon name="down" size={11} /></MenuButton>
          <button className={`site-btn star no-drag ${starred ? 'on' : ''}`} title={starred ? 'Remove from favourites' : 'Add this page to your favourites'} disabled={!url}
            onClick={() => { let name = url; try { name = new URL(url).hostname.replace(/^www\./, '') } catch { /* keep */ } toggleFavourite(url, name) }}><Icon name="star" size={13} /></button>
          <div className="push" />
          <IconButton name={expanded ? 'shrink' : 'expand'} title={expanded ? 'Shrink the panel' : 'Fill the window'} onClick={() => setSettings({ browseExpanded: !expanded })} />
          <IconButton name="x" title="Close the browse panel" onClick={() => setSettings({ showsBrowser: false })} />
        </div>
        <div className="nav-row">
          <IconButton name="left" title="Back" size={14} disabled={!nav.back} onClick={() => view.current?.goBack()} />
          <IconButton name="right" title="Forward" size={14} disabled={!nav.forward} onClick={() => view.current?.goForward()} />
          <IconButton name="refresh" title="Reload" size={14} onClick={() => view.current?.reload()} />
          <IconButton name="home" title="Home" size={14} onClick={() => void view.current?.loadURL(home)} />
          <input value={address} onChange={e => setAddress(e.target.value)} onFocus={e => e.target.select()} onKeyDown={e => { if (e.key === 'Enter') go(address) }} placeholder="Search or enter an address" spellCheck={false} />
        </div>
        <div className="webwrap">
          {preload && <webview ref={view as React.RefObject<HTMLElement>} src={start} partition="persist:browse" preload={preload} />}
          {(pin || block !== undefined) && <button className="cta add-this no-drag" onClick={addThisPage}>{pin ? 'Add this pin' : 'Add this block'}</button>}
          {resizing && <div className="shield" />}
        </div>
      </div>
    </aside>
  )
}
void getSettings
