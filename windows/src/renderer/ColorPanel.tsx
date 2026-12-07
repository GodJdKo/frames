import { tr } from '../shared/i18n'
import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { HSB, hexToHsb, hexToRgb, hsbToHex, rgbToHex } from '../shared/colour'
import { pickFromScreen } from './colours'
import { Anchor, Icon } from './ui'

const saved = (): string[] => JSON.parse(localStorage.getItem('frames.swatches') ?? '[]')
const squares = 20

/** The colour chooser, laid out like the macOS Colours panel: wheel or sliders, eyedropper and saved colours.
 *  shortcut: the Mac's palettes, image and pencils tabs are left out, add them if they are missed. */
export function ColorPanel({ at, value, onPick, onClose }: { at: Anchor; value: string; onPick: (hex: string) => void; onClose: () => void }) {
  const ref = useRef<HTMLDivElement>(null)
  const [mode, setMode] = useState<'wheel' | 'sliders'>('wheel')
  // Kept apart from the hex, so the hue is not lost at black, white and grey.
  const [hsb, setHsb] = useState<HSB>(() => hexToHsb(value))
  const [text, setText] = useState<string>()
  const [mine, setMine] = useState(saved)
  const [pos, setPos] = useState<{ left: number; top: number }>()
  const hex = hsbToHex(hsb)

  const choose = (next: HSB) => { setHsb(next); onPick(hsbToHex(next)) }
  const chooseHex = (h: string) => { setHsb(hexToHsb(h)); onPick(h) }

  useLayoutEffect(() => {
    const el = ref.current!, w = el.offsetWidth, h = el.offsetHeight
    const left = at.right + 10 + w <= innerWidth - 8 ? at.right + 10 : at.left - w - 10
    setPos({ left: Math.max(8, left), top: Math.max(8, Math.min(at.top - 60, innerHeight - h - 8)) })
  }, [])
  const close = useRef(onClose)
  close.current = onClose
  useEffect(() => {
    const out = (e: Event) => { if (!ref.current?.contains(e.target as Node)) close.current() }
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.stopImmediatePropagation(); close.current() } }
    addEventListener('pointerdown', out, true); addEventListener('keydown', key, true)
    return () => { removeEventListener('pointerdown', out, true); removeEventListener('keydown', key, true) }
  }, [])

  /** Follows the pointer from the press until the release. */
  const drag = (e: React.PointerEvent, move: (x: number, y: number) => void) => {
    e.preventDefault()
    move(e.clientX, e.clientY)
    const on = (m: PointerEvent) => move(m.clientX, m.clientY)
    const up = () => { removeEventListener('pointermove', on); removeEventListener('pointerup', up) }
    addEventListener('pointermove', on); addEventListener('pointerup', up)
  }
  const wheel = (e: React.PointerEvent) => {
    const r = e.currentTarget.getBoundingClientRect(), radius = r.width / 2
    drag(e, (x, y) => {
      const dx = x - r.left - radius, dy = y - r.top - radius
      choose({ h: (Math.atan2(dy, dx) * 180 / Math.PI + 450) % 360, s: Math.min(Math.hypot(dx, dy) / radius, 1), b: hsb.b || 1 })
    })
  }
  const title = (e: React.PointerEvent) => {
    if ((e.target as HTMLElement).closest('button')) return
    const start = pos!, x = e.clientX, y = e.clientY
    drag(e, (mx, my) => setPos({ left: start.left + mx - x, top: Math.max(0, start.top + my - y) }))
  }
  const store = (i: number) => {
    const next = [...mine]
    next[i] = hex
    setMine(next)
    localStorage.setItem('frames.swatches', JSON.stringify(next))
  }

  const angle = (hsb.h - 90) * Math.PI / 180
  return createPortal(
    <div ref={ref} className="color-panel no-drag" role="dialog" aria-label={tr('Colours')} style={{ ...pos, visibility: pos ? 'visible' : 'hidden' }}
      onPointerDown={e => e.stopPropagation()} onClick={e => e.stopPropagation()}>
      <header onPointerDown={title}>
        <button className="traffic" title={tr('Close')} aria-label={tr('Close')} onClick={onClose} />
        <span>{tr('Colours')}</span>
      </header>
      <nav>
        <button className={mode === 'wheel' ? 'on' : ''} title={tr('Colour Wheel')} aria-label={tr('Colour Wheel')} onClick={() => setMode('wheel')}><i className="mini-wheel" /></button>
        <button className={mode === 'sliders' ? 'on' : ''} title={tr('Colour Sliders')} aria-label={tr('Colour Sliders')} onClick={() => setMode('sliders')}><i className="mini-sliders" /></button>
      </nav>
      {mode === 'wheel' ? <>
        <div className="wheel" onPointerDown={wheel}>
          <i style={{ background: '#000', opacity: 1 - hsb.b }} />
          <b style={{ left: `${50 + Math.cos(angle) * hsb.s * 50}%`, top: `${50 + Math.sin(angle) * hsb.s * 50}%`, background: hex }} />
        </div>
        <input type="range" className="gradient" aria-label={tr('Brightness')} min={0} max={100} value={Math.round(hsb.b * 100)}
          style={{ background: `linear-gradient(to right, #000, ${hsbToHex({ ...hsb, b: 1 })})` }} onChange={e => choose({ ...hsb, b: +e.target.value / 100 })} />
      </> : (
        <div className="channels">
          {hexToRgb(hex).map((v, i) => {
            const set = (n: number) => { const rgb = hexToRgb(hex); rgb[i] = Math.max(0, Math.min(255, Math.round(n) || 0)); chooseHex(rgbToHex(rgb)) }
            const end = (n: number) => { const rgb = hexToRgb(hex); rgb[i] = n; return rgbToHex(rgb) }
            const name = [tr('Red'), tr('Green'), tr('Blue')][i]
            return (
              <label key={name}>
                <span>{name}</span>
                <input type="range" className="gradient" min={0} max={255} value={v} style={{ background: `linear-gradient(to right, ${end(0)}, ${end(255)})` }} onChange={e => set(+e.target.value)} />
                <input type="number" min={0} max={255} value={v} aria-label={name} onChange={e => set(+e.target.value)} />
              </label>
            )
          })}
          <label>
            <span>{tr('Hex')}</span>
            <input className="hex" spellCheck={false} maxLength={7} value={text ?? hex} onBlur={() => setText(undefined)}
              onChange={e => {
                setText(e.target.value)
                const h = e.target.value.trim().replace(/^#?/, '#').toUpperCase()
                if (/^#[0-9A-F]{6}$/.test(h)) chooseHex(h)
              }} />
          </label>
        </div>
      )}
      <div className="current">
        <button className="icon-btn" title={tr('Pick a colour from the screen')} aria-label={tr('Pick a colour from the screen')} onClick={async () => { const h = await pickFromScreen(); if (h) chooseHex(h) }}>
          <Icon name="eyedropper" size={15} />
        </button>
        <i style={{ background: hex }} />
      </div>
      <div className="mine">
        {Array.from({ length: squares }, (_, i) => (
          <button key={i} style={{ background: mine[i] ?? undefined }} title={mine[i] ? tr('{0} (right-click to replace)', mine[i]) : tr('Click to keep this colour')}
            aria-label={mine[i] ?? tr('Empty saved colour')} onClick={() => mine[i] ? chooseHex(mine[i]) : store(i)} onContextMenu={e => { e.preventDefault(); store(i) }} />
        ))}
      </div>
    </div>, document.body)
}
