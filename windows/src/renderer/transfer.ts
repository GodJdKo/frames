import { tr } from '../shared/i18n'
import { UUID, kindOf } from '../shared/model'
import { SectionAddress, transfer } from '../shared/board'
import { edit, getState, warn } from './store'
import type { MenuItem } from './ui'

/** "Copy To" and "Move To", listing every other section that can take pictures. */
export function sendItems(from: SectionAddress, ids: Set<UUID>): MenuItem[] {
  const menu = (label: string, move: boolean): MenuItem => ({
    label,
    items: getState().lib.projects.map(p => {
      const sections = p.sections.filter(s => s.id !== from.section && kindOf(s) !== 'palette')
      return {
        label: p.name, disabled: !sections.length,
        items: sections.map(s => ({
          label: s.name,
          onClick: () => {
            let arrived = 0
            edit(l => { arrived = transfer(l, ids, from, { project: p.id, section: s.id }, move) })
            if (arrived < ids.size) warn(tr('Text and colour chips can only go on moodboards, so they stayed here.'))
          },
        })),
      }
    }),
  })
  return [menu(tr('Copy To'), false), menu(tr('Move To'), true)]
}
