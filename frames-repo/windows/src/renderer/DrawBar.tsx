import { useState, useSyncExternalStore } from 'react'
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
  { mode: 'pen', icon: 'pen', name: 'Pen' }, { mode: 'pencil', icon: 'pencil2', name: 'Pencil' }, { mode: 'marker', icon: 'marker', name: 'Marker' },
  { mode: 'crayon', icon: 'crayon', name: 'Crayon' }, { mode: 'line', icon: 'line', name: 'Line' }, { mode: 'arrow', icon: 'arrow', name: 'Arrow' },
  { mode: 'eraser', icon: 'eraser', name: 'Eraser (removes whole strokes)' },
]

export function DrawBar({ done, extra }: { done: () => void; extra?: React.ReactNode }) {
  const t = useTools()
  const [, force] = useState(0)
  void force
  return (
    <div className="draw-bar no-drag">
      <div className="row">
        {choices.map(c => <button key={c.mode} className={`tool ${t.mode === c.mode ? 'sel' : ''}`} title={c.name} aria-label={c.name} onClick={() => chooseMode(c.mode)}><Icon name={c.icon} size={15} /></button>)}
        <span className="sep" />
        <input type="range" min={1} max={48} value={t.width} title="Thickness" onChange={e => { const w = +e.target.value; setTools({ width: w, widths: { ...t.widths, [t.mode]: w } }) }} />
        {extra}
        <button className="btn" onClick={done}>Done</button>
      </div>
      <ColorRow selected={t.color} onPick={color => setTools({ color })} />
    </div>
  )
}
