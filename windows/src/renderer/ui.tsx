import { ReactNode, useEffect, useRef, useState, useSyncExternalStore } from 'react'
import type { AssetRef, UUID } from '../shared/model'

// MARK: Sheets and passing UI state

export interface UIState {
  search: boolean
  templates: boolean
  saveTemplate?: UUID
  deck: boolean
  recovery: boolean
  settings: boolean
  present?: { from: number; sectionID: UUID }
  sketch?: { sectionID: UUID; frameID: UUID }
  shot?: { sectionID: UUID; frameID: UUID }
  info?: AssetRef
  palette?: { asset: AssetRef; sectionID: UUID; itemID?: UUID }
  crop?: { sectionID: UUID; itemID: UUID }
  installedFonts?: { sectionID: UUID }
  reveal?: UUID
  fullScreen: boolean
}
let ui: UIState = { search: false, templates: false, deck: false, recovery: false, settings: false, fullScreen: false }
const listeners = new Set<() => void>()
export const getUI = () => ui
export function setUI(change: Partial<UIState>) { ui = { ...ui, ...change }; listeners.forEach(l => l()) }
export function useUI<T>(select: (s: UIState) => T): T { return useSyncExternalStore(cb => { listeners.add(cb); return () => listeners.delete(cb) }, () => select(ui)) }

// MARK: Icons

const paths: Record<string, string> = {
  plus: 'M12 5v14M5 12h14', x: 'M6 6l12 12M18 6L6 18', search: 'M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-4-4',
  gear: 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1',
  sidebar: 'M4 5h16v14H4zM9 5v14', sidebarRight: 'M4 5h16v14H4zM15 5v14', play: 'M8 5l11 7-11 7z', pause: 'M8 5v14M16 5v14',
  share: 'M12 3v12M8 7l4-4 4 4M5 13v7h14v-7', star: 'M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z',
  globe: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18',
  down: 'M6 9l6 6 6-6', left: 'M15 5l-7 7 7 7', right: 'M9 5l7 7-7 7', refresh: 'M20 12a8 8 0 1 1-2.3-5.7M20 4v5h-5', home: 'M4 11l8-7 8 7v9H4z',
  expand: 'M14 4h6v6M10 20H4v-6M20 4l-7 7M4 20l7-7', shrink: 'M20 10h-6V4M4 14h6v6M14 10l7-7M3 21l7-7',
  photoPlus: 'M4 6h12v9H4zM4 15l3-3 3 3 2-2 4 4M19 3v6M16 6h6', pencil: 'M4 20l1-4L16 5l3 3L8 19z', scribble: 'M4 16c2-6 4-9 6-9s0 8 3 8 2-6 4-6 2 3 3 3',
  eyedropper: 'M14 5l5 5M4 20l1-4 9-9 4 4-9 9zM16 3l5 5', music: 'M9 18V6l10-2v12M9 18a3 3 0 1 1-3-3 3 3 0 0 1 3 3zM19 16a3 3 0 1 1-3-3 3 3 0 0 1 3 3z',
  grid: 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z', text: 'M5 6h14M12 6v13M9 19h6',
  camera: 'M4 8h3l2-3h6l2 3h3v11H4zM12 11a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z', tidy: 'M4 4h7v7H4zM13 4h7v4h-7zM13 11h7v9h-7zM4 14h7v6H4z',
  folder: 'M3 6h6l2 2h10v11H3z', filePlus: 'M6 3h8l4 4v14H6zM12 11v6M9 14h6', blank: 'M4 5h16v14H4zM12 9v6M9 12h6', check: 'M5 12l5 5 9-10',
  eraser: 'M5 16l9-9 5 5-5 5H8zM11 19h9', line: 'M5 19L19 5', arrow: 'M5 19L19 5M10 5h9v9', marker: 'M5 19l4-1 9-9-3-3-9 9zM14 6l4 4',
  crayon: 'M5 19l3-1 10-10-2-2L6 16zM14 7l3 3', pen: 'M4 20l4-1 11-11-3-3L5 16z', pencil2: 'M4 20l1-4L16 5l3 3L8 19z', align: 'M4 5v14M8 8h10M8 14h6',
  tint: 'M12 4c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z', shield: 'M12 3l7 3v5c0 5-3 8-7 10-4-2-7-5-7-10V6z',
}
export function Icon({ name, size = 16, className }: { name: string; size?: number; className?: string }) {
  return (
    <svg className={className} width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.7} strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      <path d={paths[name] ?? paths.plus} />
    </svg>
  )
}
export function IconButton({ name, title, onClick, size = 16, active, disabled, className = '' }: {
  name: string; title: string; onClick?: (e: React.MouseEvent) => void; size?: number; active?: boolean; disabled?: boolean; className?: string
}) {
  return <button className={`icon-btn ${active ? 'on' : ''} ${className}`} title={title} aria-label={title} onClick={onClick} disabled={disabled}><Icon name={name} size={size} /></button>
}

// MARK: Menus, popovers and sheets

export interface MenuItem { label: string; onClick?: () => void; disabled?: boolean; danger?: boolean; checked?: boolean; icon?: string; items?: MenuItem[]; divider?: boolean }

export function Menu({ items, x, y, onClose }: { items: MenuItem[]; x: number; y: number; onClose: () => void }) {
  const ref = useRef<HTMLDivElement>(null)
  const [pos, setPos] = useState({ x, y })
  useEffect(() => {
    const r = ref.current?.getBoundingClientRect()
    if (r) setPos({ x: Math.max(4, Math.min(x, innerWidth - r.width - 4)), y: Math.max(4, Math.min(y, innerHeight - r.height - 4)) })
    const close = (e: Event) => { if (!ref.current?.contains(e.target as Node)) onClose() }
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose() }
    addEventListener('pointerdown', close, true); addEventListener('keydown', key); addEventListener('blur', onClose)
    return () => { removeEventListener('pointerdown', close, true); removeEventListener('keydown', key); removeEventListener('blur', onClose) }
  }, [x, y, onClose])
  return (
    <div className="menu" ref={ref} style={{ left: pos.x, top: pos.y }} role="menu">
      <MenuList items={items} onClose={onClose} />
    </div>
  )
}
function MenuList({ items, onClose }: { items: MenuItem[]; onClose: () => void }) {
  const [open, setOpen] = useState<number>()
  return <>{items.map((it, i) => it.divider ? <div key={i} className="menu-divider" /> : (
    <div key={i} className="menu-row-wrap" onMouseEnter={() => setOpen(it.items ? i : undefined)}>
      <button className={`menu-row ${it.danger ? 'danger' : ''}`} disabled={it.disabled} role="menuitem"
        onClick={() => { if (it.items) return; onClose(); it.onClick?.() }}>
        <span className="menu-check">{it.checked ? <Icon name="check" size={12} /> : it.icon ? <Icon name={it.icon} size={13} /> : null}</span>
        <span className="menu-label">{it.label}</span>
        {it.items && <Icon name="right" size={11} />}
      </button>
      {it.items && open === i && <div className="menu submenu"><MenuList items={it.items} onClose={onClose} /></div>}
    </div>
  ))}</>
}

/** A button that opens a menu below it. */
export function MenuButton({ items, children, className = '', title, align = 'left' }: { items: MenuItem[] | (() => MenuItem[]); children: ReactNode; className?: string; title?: string; align?: 'left' | 'right' }) {
  const [at, setAt] = useState<{ x: number; y: number }>()
  return (
    <>
      <button className={className} title={title} onClick={e => {
        const r = e.currentTarget.getBoundingClientRect()
        setAt({ x: align === 'right' ? r.right - 190 : r.left, y: r.bottom + 4 })
      }}>{children}</button>
      {at && <Menu items={typeof items === 'function' ? items() : items} x={at.x} y={at.y} onClose={() => setAt(undefined)} />}
    </>
  )
}

export function useContextMenu() {
  const [at, setAt] = useState<{ x: number; y: number; items: MenuItem[] }>()
  return {
    open: (e: React.MouseEvent, items: MenuItem[]) => { e.preventDefault(); e.stopPropagation(); setAt({ x: e.clientX, y: e.clientY, items }) },
    element: at ? <Menu items={at.items} x={at.x} y={at.y} onClose={() => setAt(undefined)} /> : null,
  }
}

export function Sheet({ title, children, onClose, width = 400, footer }: { title?: string; children: ReactNode; onClose: () => void; width?: number; footer?: ReactNode }) {
  useEffect(() => {
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose() }
    addEventListener('keydown', key)
    return () => removeEventListener('keydown', key)
  }, [onClose])
  return (
    <div className="scrim" onPointerDown={e => { if (e.target === e.currentTarget) onClose() }}>
      <div className="sheet" style={{ width }} role="dialog" aria-label={title}>
        {title && <h2>{title}</h2>}
        {children}
        {footer && <div className="sheet-footer">{footer}</div>}
      </div>
    </div>
  )
}

export function Popover({ at, onClose, children, width = 240 }: { at: { x: number; y: number }; onClose: () => void; children: ReactNode; width?: number }) {
  const ref = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const close = (e: Event) => { if (!ref.current?.contains(e.target as Node)) onClose() }
    addEventListener('pointerdown', close, true)
    return () => removeEventListener('pointerdown', close, true)
  }, [onClose])
  return <div className="popover" ref={ref} style={{ left: Math.max(8, Math.min(at.x, innerWidth - width - 8)), top: at.y, width }}>{children}</div>
}

export const SWATCHES = ['#111111', '#FFFFFF', '#8C8C8C', '#E0402F', '#F08C1E', '#F5D90A', '#2FA25A', '#2B6BE4', '#8E5CD9', '#E8508B']
export function ColorRow({ selected, onPick }: { selected?: string; onPick: (hex: string) => void }) {
  return (
    <div className="color-row">
      {SWATCHES.map(h => <button key={h} className={`dot ${selected?.toUpperCase() === h ? 'on' : ''}`} style={{ background: h }} title={h} aria-label={h} onClick={() => onPick(h)} />)}
      <label className="dot custom" title="Custom colour"><input type="color" value={selected && /^#[0-9a-f]{6}$/i.test(selected) ? selected : '#888888'} onChange={e => onPick(e.target.value.toUpperCase())} /></label>
    </div>
  )
}

export function FloatingBar({ children, className = '' }: { children: ReactNode; className?: string }) { return <div className={`floating-bar ${className}`}>{children}</div> }
