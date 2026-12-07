import { tr } from '../shared/i18n'
import { useSyncExternalStore } from 'react'
import type { PenTool } from '../shared/model'
import { penWidths } from '../shared/model'
import { ColorRow, Icon } from './ui'

export type DrawMode = PenTool | 'eraser'
let tools = { mode: 'pen' as DrawMode, color: '#E0402F', width: 3, widths: {} as Record<string, number> }
const listeners = new Set<() => void>()
export const getTools = () => tools
export function setTools(change: Partial<typeof tools>) { tools = { ...tools, ...change }; listeners.forEach(l => l()) }
export function useTools() { return useSyncExternalStore(cb => { listeners.add(cb); return () => listeners.delete(cb) }, () => tools) }
export function chooseMode(mode: DrawMode) {
  if (mode === 'eraser') return setTools({ mode })
  setTools({ mode, width: tools.widths[mode] ?? penWidths[mode] })
}
export const eraserRadius = 10

const choices: { mode: DrawMode; icon: string; name: string }[] = [
  { mode: 'pen', icon: 'pen', name: tr('Pen') }, { mode: 'pencil', icon: 'pencil', name: tr('Pencil') }, { mode: 'marker', icon: 'marker', name: tr('Marker') },
  { mode: 'crayon', icon: 'crayon', name: tr('Crayon') }, { mode: 'line', icon: 'line', name: tr('Line') }, { mode: 'arrow', icon: 'arrow', name: tr('Arrow') },
  { mode: 'eraser', icon: 'eraser', name: tr('Eraser (removes whole strokes)') },
]

export function DrawBar({ done, className = '' }: { done: () => void; className?: string }) {
  const t = useTools()
  return (
    // Presses on the bar must not draw on, or select, what is underneath.
    <div className={`draw-bar no-drag ${className}`} onPointerDown={e => e.stopPropagation()} onDoubleClick={e => e.stopPropagation()} onContextMenu={e => { e.preventDefault(); e.stopPropagation() }}>
      <div className="row">
        {choices.map(c => <button key={c.mode} className={`tool ${t.mode === c.mode ? 'sel' : ''}`} title={c.name} aria-label={c.name} onClick={() => chooseMode(c.mode)}><Icon name={c.icon} size={15} /></button>)}
        <span className="sep" />
        <input type="range" min={1} max={48} value={t.width} title={tr('Thickness')} aria-label={tr('Thickness')} onChange={e => { const w = +e.target.value; setTools({ width: w, widths: { ...t.widths, [t.mode]: w } }) }} />
        <button className="btn" onClick={done}>{tr('Done')}</button>
      </div>
      <ColorRow selected={t.color} onPick={color => setTools({ color })} />
    </div>
  )
}
