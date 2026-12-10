// The Android app: the shared Frames interface, with the phone standing in for the Windows main process.
import { install } from './studio'
import './android.css'

await install()
document.documentElement.classList.add('android')

// First launch on a phone: the board fills the screen, the sidebar opens over it from the Frames
// button, and the layouts are ones that fit a narrow screen (Research needs the desktop's browser).
if (!localStorage.getItem('frames.settings')) localStorage.setItem('frames.settings', JSON.stringify({ sidebarHidden: true }))
await import('../../windows/src/renderer/language')
if (!localStorage.getItem('frames.layoutPresets')) {
  const { tr } = await import('../../windows/src/shared/i18n')
  const { leaf } = await import('../../windows/src/shared/areas')
  const id = () => crypto.randomUUID().toUpperCase()
  localStorage.setItem('frames.layoutPresets', JSON.stringify([
    { id: id(), name: tr('Board'), root: leaf('board') },
    { id: id(), name: tr('Notes'), root: leaf('notes') },
  ]))
}

const { getSettings, setSettings } = await import('../../windows/src/renderer/settings')
// The sidebar covers the board, so a touch on the board, or picking a section, puts it away.
addEventListener('pointerdown', e => {
  if (getSettings().sidebarHidden) return
  const t = e.target as HTMLElement
  if (t.closest('.main') || t === document.querySelector('.window')) { e.stopPropagation(); e.preventDefault(); setSettings({ sidebarHidden: true }) }
}, true)
addEventListener('click', e => {
  const t = e.target as HTMLElement
  if (t.closest('.sidebar .section-row') && !t.closest('input')) setTimeout(() => setSettings({ sidebarHidden: true }), 120)
})

await import('../../windows/src/renderer/main')
