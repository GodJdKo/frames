// What the Windows app's main process does, done inside the Android app instead. The interface code in
// windows/src/renderer is shared as it is; it reaches the system only through `window.studio`.
//
// The data folder has the same layout as on the Mac and Windows (library.json, Assets/, Background/,
// Backups/), so a library can later move between devices unchanged and sync can be added on top.

import { Capacitor, CapacitorHttp } from '@capacitor/core'
import { Directory, Encoding, Filesystem } from '@capacitor/filesystem'
import { Share } from '@capacitor/share'
import { Browser } from '@capacitor/browser'
import { App as CapApp } from '@capacitor/app'
import JSZip from 'jszip'
import type { FramesApi } from '../../windows/src/renderer/global'
import { showMenu } from './menu'

const data = Directory.Data
const mediaTypes: Record<string, string> = {
  png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', webp: 'image/webp', bmp: 'image/bmp', avif: 'image/avif', jxl: 'image/jxl',
  svg: 'image/svg+xml', tif: 'image/tiff', tiff: 'image/tiff', heic: 'image/heic', mp4: 'video/mp4', m4v: 'video/x-m4v', mov: 'video/quicktime',
  webm: 'video/webm', mp3: 'audio/mpeg', m4a: 'audio/mp4', wav: 'audio/wav', aif: 'audio/aiff', aiff: 'audio/aiff', ogg: 'audio/ogg', flac: 'audio/flac',
}
const extensionFor: Record<string, string> = Object.fromEntries(Object.entries(mediaTypes).filter(([e]) => !['jpeg', 'tif', 'aif'].includes(e)).map(([e, m]) => [m, e]))
const plainName = (n: string) => !!n && !/[\\/]/.test(n) && !n.startsWith('.') && n !== '..'
const uuid = () => crypto.randomUUID().toUpperCase()
const extOf = (name: string) => name.split('.').pop()?.toLowerCase() ?? ''
const today = () => new Date().toISOString().slice(0, 10)

/** The saved layouts, for the menu. */
let layouts: { id: string; name: string }[] = []

/** Where the data folder is, as a file address; read once before the interface starts. */
let root = ''
/** Files placed on a board this session in the browser preview, where there is no file address. */
const webUrls = new Map<string, string>()

// MARK: Files

async function exists(path: string) {
  try { await Filesystem.stat({ path, directory: data }); return true } catch { return false }
}
async function list(path: string): Promise<string[]> {
  try { return (await Filesystem.readdir({ path, directory: data })).files.map(f => f.name) } catch { return [] }
}
async function readText(path: string) {
  return (await Filesystem.readFile({ path, directory: data, encoding: Encoding.UTF8 })).data as string
}
async function writeText(path: string, text: string) {
  await Filesystem.writeFile({ path, directory: data, data: text, encoding: Encoding.UTF8, recursive: true })
}
function toBase64(bytes: Uint8Array): string {
  let s = ''
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000))
  return btoa(s)
}
function fromBase64(b64: string): Uint8Array {
  const s = atob(b64), out = new Uint8Array(s.length)
  for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i)
  return out
}
async function writeBytes(path: string, bytes: Uint8Array, directory = data) {
  await Filesystem.writeFile({ path, directory, data: toBase64(bytes), recursive: true })
  if (!Capacitor.isNativePlatform()) {
    const name = path.split('/').pop()!
    webUrls.set(name, URL.createObjectURL(new Blob([bytes as BlobPart], { type: mediaTypes[extOf(name)] })))
  }
}
async function readBytes(path: string): Promise<Uint8Array> {
  const r = await Filesystem.readFile({ path, directory: data })
  return typeof r.data === 'string' ? fromBase64(r.data) : new Uint8Array(await (r.data as Blob).arrayBuffer())
}
async function remove(path: string) { try { await Filesystem.deleteFile({ path, directory: data }) } catch { /* already gone */ } }

// MARK: Files picked on the phone

// A picked file has no path, so it gets a made-up one that the other calls recognise.
const picked = new Map<string, File>()
const accepts: Record<string, string> = {
  media: 'image/*,video/*', image: 'image/*', audio: 'audio/*', font: '.ttf,.otf,.ttc,.otc', project: '.framesproject,application/zip,application/octet-stream',
}
function pick(kind: string, multiple = true): Promise<string[]> {
  return new Promise(resolve => {
    const input = document.createElement('input')
    input.type = 'file'
    input.accept = accepts[kind] ?? ''
    input.multiple = multiple
    input.style.display = 'none'
    document.body.appendChild(input)
    const done = (paths: string[]) => { input.remove(); resolve(paths) }
    input.addEventListener('change', () => done([...(input.files ?? [])].map(f => {
      const id = `picked:${uuid()}/${f.name}`
      picked.set(id, f)
      return id
    })))
    input.addEventListener('cancel', () => done([]))
    input.click()
  })
}
async function pickedBytes(path: string): Promise<Uint8Array> {
  const f = picked.get(path)
  if (!f) throw new Error('That file is no longer available.')
  return new Uint8Array(await f.arrayBuffer())
}
/** The type of a picked file, by its name or else by what the phone says it is. */
function pickedExt(path: string): string {
  const ext = extOf(path)
  if (mediaTypes[ext]) return ext
  const type = picked.get(path)?.type ?? ''
  return extensionFor[type] ?? ext
}

// MARK: Sharing out (exports and backups)

async function shareBytes(name: string, bytes: Uint8Array): Promise<string | null> {
  const safe = name.replace(/[\\/:*?"<>|]/g, '-')
  if (!Capacitor.isNativePlatform()) {
    const a = document.createElement('a')
    a.href = URL.createObjectURL(new Blob([bytes as BlobPart]))
    a.download = safe
    a.click()
    return safe
  }
  await Filesystem.writeFile({ path: `Exports/${safe}`, directory: Directory.Cache, data: toBase64(bytes), recursive: true })
  const { uri } = await Filesystem.getUri({ path: `Exports/${safe}`, directory: Directory.Cache })
  try { await Share.share({ title: safe, files: [uri] }) } catch { return null }
  return safe
}

// MARK: Library

const libraryFile = 'library.json'
async function snapshotIfNeeded() {
  if (!(await exists(libraryFile))) return
  const target = `Backups/library-${today()}.json`
  if (!(await exists(target))) await writeText(target, await readText(libraryFile))
  const old = (await list('Backups')).filter(f => f.endsWith('.json')).sort().reverse().slice(14)
  for (const f of old) await remove(`Backups/${f}`)
}
function filesIn(lib: any): Set<string> {
  const names = new Set<string>()
  for (const p of [...(lib.projects ?? []), ...(lib.templates ?? []).map((t: any) => t.project)]) for (const n of projectFileNames(p)) names.add(n)
  return names
}
function projectFileNames(project: any): string[] {
  const names = new Set<string>()
  for (const s of project?.sections ?? []) {
    const sb = s.content?.storyboard?._0
    if (sb) { for (const f of sb.frames) names.add(f.asset.fileName); if (sb.soundtrack) names.add(sb.soundtrack.fileName) }
    const mb = s.content?.moodboard?._0
    if (mb) for (const i of mb.items) if (i.content.image) names.add(i.content.image._0.fileName)
  }
  return [...names]
}
let pruned = false
async function prune(library: any) {
  if (pruned) return
  pruned = true
  const keep = filesIn(library)
  for (const f of await list('Backups')) {
    try { for (const n of filesIn(JSON.parse(await readText(`Backups/${f}`)))) keep.add(n) } catch { /* unreadable backup */ }
  }
  for (const f of await list('Assets')) if (!keep.has(f)) await remove(`Assets/${f}`)
}

// MARK: The web

const browserAgent = 'Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140 Mobile Safari/537.36'
async function download(url: string): Promise<{ bytes: Uint8Array; mime: string; status: number }> {
  if (Capacitor.isNativePlatform()) {
    const r = await CapacitorHttp.get({ url, headers: { 'User-Agent': browserAgent }, responseType: 'blob' })
    const type = Object.entries(r.headers ?? {}).find(([k]) => k.toLowerCase() === 'content-type')?.[1] ?? ''
    const bytes = typeof r.data === 'string' ? fromBase64(r.data) : new Uint8Array(0)
    return { bytes, mime: String(type).split(';')[0].trim().toLowerCase(), status: r.status }
  }
  const r = await fetch(url)
  return { bytes: new Uint8Array(await r.arrayBuffer()), mime: (r.headers.get('content-type') ?? '').split(';')[0].trim().toLowerCase(), status: r.status }
}
const arenaKey = 'frames.arenaToken'
async function arenaFetch(path: string, query: Record<string, string> = {}, token = localStorage.getItem(arenaKey)) {
  const url = new URL(`https://api.are.na/v3/${path}`)
  for (const [k, v] of Object.entries(query)) url.searchParams.set(k, v)
  const headers: Record<string, string> = token ? { Authorization: `Bearer ${token}` } : {}
  const r = Capacitor.isNativePlatform()
    ? await CapacitorHttp.get({ url: url.toString(), headers, responseType: 'json' })
    : await fetch(url, { headers }).then(async x => ({ status: x.status, data: x.ok ? await x.json() : null }))
  if (r.status === 401 || r.status === 403) throw new Error('Are.na refused access. Check your token in Settings.')
  if (r.status === 404) throw new Error('That channel wasn’t found, or it’s private.')
  if (r.status === 429) throw new Error('Are.na’s request limit was reached. Wait a minute and try again.')
  if (r.status < 200 || r.status >= 300) throw new Error(`Are.na returned an error (${r.status}).`)
  return typeof r.data === 'string' ? JSON.parse(r.data) : r.data
}

// MARK: The menu

let menuHandler: ((command: string) => void) | undefined
const back: (() => boolean)[] = []

// MARK: window.studio

const noop = async () => {}
const unavailable = (what: string) => async (): Promise<never> => { throw new Error(`${what} isn’t available on Android yet.`) }

const studio: FramesApi & { assetUrl(kind: 'asset' | 'background', name: string): string } = {
  platform: 'android',
  assetUrl(kind, name) {
    const folder = kind === 'background' ? 'Background' : 'Assets'
    if (!Capacitor.isNativePlatform()) return webUrls.get(name) ?? ''
    return Capacitor.convertFileSrc(`${root}/${folder}/${encodeURIComponent(name)}`)
  },
  popupMenu: async () => { showMenu(c => menuHandler?.(c), layouts) },
  setLayouts: async list => { layouts = list },
  setTheme: noop,
  systemAccent: async () => '#0A84FF',

  async loadLibrary() {
    if (!(await exists(libraryFile))) return { library: null }
    let library: any
    try {
      library = JSON.parse(await readText(libraryFile))
      if (!Array.isArray(library.projects) || typeof library.version !== 'number' || library.version > 1) throw new Error('unsupported')
    } catch {
      const copy = `library-unreadable-${Math.floor(Date.now() / 1000)}.json`
      try { await writeText(copy, await readText(libraryFile)) } catch { /* nothing to keep */ }
      return { library: null, warning: `Your library could not be read. A copy was saved as ${copy}.` }
    }
    await snapshotIfNeeded()
    void prune(library)
    return { library }
  },
  async saveLibrary(lib) {
    await snapshotIfNeeded()
    await writeText(libraryFile + '.tmp', JSON.stringify(lib, null, 2))
    await Filesystem.rename({ from: libraryFile + '.tmp', to: libraryFile, directory: data, toDirectory: data })
  },
  async snapshots() {
    const files = (await list('Backups')).filter(f => f.endsWith('.json')).sort().reverse()
    const out: { date: string; library: any }[] = []
    for (const f of files) { try { out.push({ date: f.replace(/^library-|\.json$/g, ''), library: JSON.parse(await readText(`Backups/${f}`)) }) } catch { /* unreadable */ } }
    return out
  },

  async storeFile(path) {
    const ext = pickedExt(path)
    if (!mediaTypes[ext]) throw new Error('That kind of file can’t be imported.')
    const fileName = `${uuid()}.${ext}`
    await writeBytes(`Assets/${fileName}`, await pickedBytes(path))
    return { fileName, original: path.split('/').pop() ?? fileName }
  },
  async storeBytes(bytes, ext) {
    ext = ext.toLowerCase().replace(/^\./, '')
    if (!mediaTypes[ext]) throw new Error('That kind of file can’t be imported.')
    const fileName = `${uuid()}.${ext}`
    await writeBytes(`Assets/${fileName}`, new Uint8Array(bytes))
    return { fileName }
  },
  onMediaProgress: () => {},
  // Android has no picture clipboard from a web view yet.
  copyImage: async () => { throw new Error('Copying a picture isn’t available on Android yet.') },
  async fetchMedia(urls) {
    let last = 'That link isn’t an image or video.'
    for (const url of urls) {
      try {
        if (!url.startsWith('https://')) continue
        const r = await download(url)
        if (r.status < 200 || r.status >= 300) { last = `The site answered ${r.status}.`; continue }
        const ext = extensionFor[r.mime]
        if (!ext || !/^(image|video)\//.test(r.mime)) { last = 'That link isn’t an image or video.'; continue }
        if (r.bytes.length > 400 * 1024 * 1024) { last = 'That file is too large.'; continue }
        const fileName = `${uuid()}.${ext}`
        await writeBytes(`Assets/${fileName}`, r.bytes)
        return { fileName, url, mime: r.mime, size: r.bytes.length }
      } catch (e) { last = (e as Error).message }
    }
    throw new Error(last)
  },
  pathForFile: () => '',
  chooseFiles: kind => pick(kind, kind !== 'project'),
  chooseFolder: async () => null,
  saveFile: (name, bytes) => shareBytes(name, new Uint8Array(bytes)),
  savePdfFromHtml: unavailable('PDF export'),
  scanFonts: async () => [],
  fontFaces: async paths => paths.map(p => {
    const family = (p.split('/').pop() ?? 'Font').replace(/\.[^.]+$/, '')
    return { path: p, family, style: 'Regular', postScript: family }
  }),
  readFont: async path => (await pickedBytes(path)).buffer as ArrayBuffer,
  async backUpProject(project, info, suggested) {
    const zip = new JSZip()
    const names = projectFileNames(project)
    zip.file('project.json', JSON.stringify({ version: 1, project, info: Object.fromEntries(Object.entries(info ?? {}).filter(([k]) => names.includes(k))) }))
    for (const n of names) if (plainName(n) && (await exists(`Assets/${n}`))) zip.file(`Assets/${n}`, await readBytes(`Assets/${n}`))
    return shareBytes(`${suggested}.framesproject`, await zip.generateAsync({ type: 'uint8array', compression: 'DEFLATE' }))
  },
  async readProjectFile(path) {
    if (!path) { [path] = await pick('project', false); if (!path) return null }
    const zip = await JSZip.loadAsync(await pickedBytes(path))
    const bad = 'That file isn’t a readable Frames project.'
    const manifestFile = zip.file('project.json')
    if (!manifestFile) throw new Error(bad)
    const manifest = JSON.parse(await manifestFile.async('string'))
    if (manifest.version !== 1 || !manifest.project || !Array.isArray(manifest.project.sections) || !manifest.project.sections.length) throw new Error(bad)
    for (const n of projectFileNames(manifest.project)) {
      if (!plainName(n)) throw new Error(bad)
      const entry = zip.file(`Assets/${n}`)
      if (entry && !(await exists(`Assets/${n}`))) await writeBytes(`Assets/${n}`, await entry.async('uint8array'))
    }
    return { project: manifest.project, info: manifest.info ?? {} }
  },
  // A logo of your own isn't offered on Android.
  chooseLogo: async () => null,
  keepLogo: noop,
  async chooseBackground() {
    const [path] = await pick('image', false)
    if (!path) return null
    const name = `${uuid()}.${pickedExt(path)}`
    await writeBytes(`Background/${name}`, await pickedBytes(path))
    for (const f of await list('Background')) if (f !== name) await remove(`Background/${f}`)
    return name
  },
  async clearBackground() { for (const f of await list('Background')) await remove(`Background/${f}`) },
  arena: (path, query) => {
    if (!/^[a-z0-9/_-]+$/i.test(path)) throw new Error('Bad request.')
    return arenaFetch(path, query)
  },
  async arenaToken() {
    const token = localStorage.getItem(arenaKey)
    if (!token) return { connected: false }
    try { return { connected: true, user: await arenaFetch('me', {}, token) } } catch (e) { return { connected: false, problem: (e as Error).message } }
  },
  async setArenaToken(token) {
    if (!token) { localStorage.removeItem(arenaKey); return { connected: false } }
    const user = await arenaFetch('me', {}, token.trim())
    localStorage.setItem(arenaKey, token.trim())
    return { connected: true, user }
  },
  videoSavePath: unavailable('Video export'),
  makeVideo: unavailable('Video export'),
  revealInFolder: noop,
  async openExternal(url) { if (/^https?:\/\//.test(url)) await Browser.open({ url }) },
  webviewPreload: async () => '',
  onOpenFile: () => {},
  onMenu: handler => { menuHandler = handler },
  setLanguage: noop,
  reload: async () => location.reload(),
  setFloating: noop, setOpacity: noop,
  appVersion: async () => (await CapApp.getInfo().catch(() => ({ version: '1.5.1' }))).version,
  checkForUpdates: noop,
  onUpdateAvailable: () => {}, onUpdateProgress: () => {}, onFullScreen: () => {},
  setTitleBarColors: noop,
}

/** Gets the data folder ready, then makes `window.studio` available. */
export async function install() {
  if (Capacitor.isNativePlatform()) root = (await Filesystem.getUri({ path: '', directory: data })).uri.replace(/\/$/, '')
  for (const d of ['Assets', 'Background', 'Backups']) { try { await Filesystem.mkdir({ path: d, directory: data, recursive: true }) } catch { /* there already */ } }
  window.studio = studio
  // The phone's back button closes what is open, then leaves.
  void CapApp.addListener('backButton', () => {
    const close = back.pop()
    if (close?.()) return
    const esc = new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })
    const open = document.querySelector('.sheet, .menu, .popover, .android-menu')
    if (open) { (document.activeElement ?? document.body).dispatchEvent(esc); document.dispatchEvent(esc); return }
    void CapApp.minimizeApp()
  }).catch(() => undefined)
}
