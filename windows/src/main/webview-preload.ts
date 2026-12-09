// Runs inside the websites shown in the browse panel. It reports what is under a drag, and
// puts a small "+" on pictures so they can be added without dragging.
// Backspace and Delete belong to the board unless you are typing in the page: they are handed to the app.
import { ipcRenderer } from 'electron'

function nearest(node: Element | null) {
  const pages = 'a[href*="/block/"], a[href*="/pin/"]'
  let link: HTMLAnchorElement | null = node?.closest(pages) ?? null
  let image: HTMLImageElement | null = node instanceof HTMLImageElement ? node : (node?.querySelector('img') ?? null)
  for (let up: Element | null = node, i = 0; up && i < 7 && !(link && image); up = up.parentElement, i++) {
    const links = new Set([...up.querySelectorAll<HTMLAnchorElement>(pages)].map(a => a.href)), images = up.querySelectorAll('img')
    if (!link && links.size === 1) link = up.querySelector<HTMLAnchorElement>(pages)
    if (!image && images.length === 1) image = images[0]
    if (links.size > 1 || images.length > 1) break
  }
  if (!link) link = node?.closest<HTMLAnchorElement>('a[href]') ?? null
  return { link: link?.href ?? '', image: image ? image.currentSrc || image.src : '', title: image?.alt ?? '' }
}

document.addEventListener('dragstart', e => {
  const t = e.target instanceof Element ? e.target : (e.target as Node | null)?.parentElement ?? null
  if (t) ipcRenderer.sendToHost('frames-drag', nearest(t))
}, true)

/** Whether a key press would type into, or edit, something on the page. */
function isEditing(e: KeyboardEvent) {
  const el = e.composedPath()[0]
  if (document.designMode === 'on') return true
  if (el instanceof HTMLTextAreaElement || el instanceof HTMLSelectElement) return true
  if (el instanceof HTMLInputElement) return !['button', 'checkbox', 'radio', 'range', 'submit', 'reset', 'image', 'file', 'color'].includes(el.type)
  return el instanceof HTMLElement && el.isContentEditable
}
document.addEventListener('keydown', e => {
  if ((e.key !== 'Backspace' && e.key !== 'Delete') || e.ctrlKey || e.metaKey || e.altKey || isEditing(e)) return
  // Not a search box or a form: the page does nothing with it (no going back), and the open board gets the key.
  e.preventDefault()
  ipcRenderer.sendToHost('frames-key', e.key)
}, true)

let button: HTMLButtonElement | null = null
let current: HTMLImageElement | null = null
function ensureButton() {
  if (button) return button
  button = document.createElement('button')
  button.textContent = '+'
  button.title = 'Add to the open board'
  Object.assign(button.style, {
    position: 'fixed', zIndex: '2147483647', width: '30px', height: '30px', borderRadius: '15px', border: 'none', display: 'none',
    background: '#000', color: '#fff', font: '600 18px system-ui', cursor: 'pointer', boxShadow: '0 1px 6px rgba(0,0,0,.4)', padding: '0',
  })
  button.addEventListener('mousedown', e => e.stopPropagation(), true)
  button.addEventListener('click', e => {
    e.preventDefault(); e.stopPropagation()
    if (current) ipcRenderer.sendToHost('frames-add', nearest(current))
  }, true)
  document.documentElement.appendChild(button)
  return button
}
document.addEventListener('mouseover', e => {
  const img = e.target instanceof HTMLImageElement ? e.target : null
  if (!img) return
  const r = img.getBoundingClientRect()
  if (r.width < 90 || r.height < 90) return
  current = img
  const b = ensureButton()
  b.style.left = `${Math.min(r.right, innerWidth) - 38}px`
  b.style.top = `${Math.max(r.top, 0) + 8}px`
  b.style.display = 'block'
}, true)
document.addEventListener('mouseout', e => {
  const to = e.relatedTarget as Node | null
  if (button && to !== button && (e.target as Node) === current) button.style.display = 'none'
}, true)
// shortcut: shows the position only and cannot be dragged; give it pointer events if that is missed.
const thumb = document.createElement('div')
let idle: ReturnType<typeof setTimeout> | undefined
Object.assign(thumb.style, {
  position: 'fixed', right: '2px', width: '6px', borderRadius: '3px', background: 'rgba(128,128,128,.7)',
  zIndex: '2147483647', pointerEvents: 'none', opacity: '0', transition: 'opacity .3s',
})
function showThumb(box: Element) {
  const page = box === document.scrollingElement
  const view = page ? { top: 0, height: innerHeight, right: innerWidth } : box.getBoundingClientRect()
  const range = box.scrollHeight - box.clientHeight
  if (range <= 0) return // sideways scrolling only
  const height = Math.max(30, view.height * box.clientHeight / box.scrollHeight)
  if (!thumb.isConnected) document.documentElement.appendChild(thumb)
  Object.assign(thumb.style, {
    right: `${innerWidth - view.right + 2}px`, height: `${height}px`,
    top: `${view.top + (view.height - height) * box.scrollTop / range}px`, opacity: '1',
  })
  clearTimeout(idle)
  idle = setTimeout(() => { thumb.style.opacity = '0' }, 900)
}

document.addEventListener('scroll', e => {
  if (button) button.style.display = 'none'
  const box = e.target instanceof Element ? e.target : document.scrollingElement
  if (box) showThumb(box)
}, true)
