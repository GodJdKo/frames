// The app's menus, which Windows shows from the Frames mark, as one list that fits a phone.

import { tr } from '../../windows/src/shared/i18n'
import { basicLayouts } from '../../windows/src/shared/areas'

const groups: [string, string][][] = [
  [['undo', 'Undo'], ['redo', 'Redo']],
  [['new-project', 'New Project'], ['new-section', 'New Section'], ['new-note', 'New Note'], ['notes', 'Show or Hide Notes']],
  [['find', 'Find in All Projects…'], ['sidebar', 'Hide or Show Sidebar']],
  [['export', 'Export Section…'], ['present', 'Present Storyboard'], ['deck', 'Export Pitch Deck…']],
  [['save-template', 'Save Project as Template…'], ['templates', 'Manage Templates…']],
  [['back-up', 'Back Up Project…'], ['open-project', 'Open Project File…'], ['recover', 'Recover from Automatic Backups…']],
  [['settings', 'Settings…']],
]

/** The saved layouts come from the interface, which keeps them. */
export function showMenu(run: (command: string) => void, saved: { id: string; name: string }[] = []) {
  if (document.querySelector('.android-menu')) return
  const shade = document.createElement('div')
  shade.className = 'android-menu'
  const panel = document.createElement('div')
  panel.className = 'android-menu-panel'
  const close = () => { shade.remove(); removeEventListener('keydown', key, true) }
  const key = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.stopPropagation(); close() } }
  // A saved layout's name is the person's own, so it is not looked up in the translations.
  const layouts: [string, string][] = [
    ...basicLayouts.map((l, i): [string, string] => [`layout-basic:${i}`, tr(l.name)]),
    ...saved.map((l): [string, string] => [`layout-saved:${l.id}`, l.name]),
    ['layout-save', tr('Save Current Layout…')],
    ...saved.map((l): [string, string] => [`layout-delete:${l.id}`, `${tr('Delete Layout')}: ${l.name}`]),
  ]
  const translated = groups.map(group => group.map(([command, label]): [string, string] => [command, tr(label)]))
  translated.splice(3, 0, layouts)
  translated.forEach((group, i) => {
    if (i) panel.appendChild(Object.assign(document.createElement('div'), { className: 'android-menu-divider' }))
    for (const [command, label] of group) {
      const b = document.createElement('button')
      b.textContent = label
      b.onclick = () => { close(); run(command) }
      panel.appendChild(b)
    }
  })
  shade.onpointerdown = e => { if (e.target === shade) close() }
  shade.appendChild(panel)
  document.body.appendChild(shade)
  addEventListener('keydown', key, true)
}
