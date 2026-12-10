// Sync with the person's other devices: settings and the pairing sheet (docs/sync.md).
import { useSyncExternalStore } from 'react'
import { tr } from '../shared/i18n'
import type { SyncStatus } from '../main/sync/service'
import type { PairingRequest } from '../main/sync/engine'
import { Sheet } from './ui'
import { announce, receiveRemote } from './store'

interface SyncState { status: SyncStatus | null; pairing?: PairingRequest; confirmed?: boolean }
let state: SyncState = { status: null }
const listeners = new Set<() => void>()
const set = (change: Partial<SyncState>) => { state = { ...state, ...change }; listeners.forEach(l => l()) }
const useSync = () => useSyncExternalStore(cb => { listeners.add(cb); return () => listeners.delete(cb) }, () => state)

// Files that arrived from another device, counted so that views showing them load them again.
const arrivals = new Map<string, number>()
const arrivalListeners = new Set<() => void>()
export function useArrival(name: string): number {
  return useSyncExternalStore(cb => { arrivalListeners.add(cb); return () => arrivalListeners.delete(cb) }, () => arrivals.get(name) ?? 0)
}

export function startSync() {
  window.studio.onLibraryChanged(tree => receiveRemote(tree))
  window.studio.onAssetArrived(name => { arrivals.set(name, (arrivals.get(name) ?? 0) + 1); arrivalListeners.forEach(l => l()) })
  window.studio.onSyncStatus(status => set({ status }))
  window.studio.onSyncPairing(pairing => set({ pairing, confirmed: false }))
  window.studio.onSyncPairingEnded((id, paired) => {
    if (state.pairing?.id !== id) return
    announce(paired ? tr('Paired with {0}', state.pairing.name) : tr('Pairing cancelled'))
    set({ pairing: undefined, confirmed: false })
  })
  void window.studio.syncStatus().then(status => set({ status }))
}

export function SyncSettings() {
  const { status } = useSync()
  if (!status) return null
  const nearby = new Map(status.nearby.map(d => [d.id, d]))
  const strangers = status.nearby.filter(d => !d.paired)
  return (
    <>
      <div className="group-title">{tr('Sync with your devices')}</div>
      <div className="group">
        {status.paired.map(p => (
          <div className="setting" key={p.id}>
            <span>{p.name}<span className="caption"> · {!nearby.get(p.id)?.connected ? tr('Not nearby') : nearby.get(p.id)?.bluetooth ? tr('Connected over Bluetooth') : tr('Connected')}</span></span>
            <button className="btn" onClick={() => void window.studio.syncForget(p.id)}>{tr('Remove')}</button>
          </div>
        ))}
        {strangers.map(d => (
          <div className="setting" key={d.id}>
            <span>{d.name}</span>
            <button className="btn" onClick={() => void window.studio.syncPair(d.id)}>{tr('Pair')}</button>
          </div>
        ))}
        {!status.paired.length && !strangers.length && <div className="setting"><span className="caption">{tr('Open Frames on another device nearby to pair it.')}</span></div>}
        <div className="setting"><span className="caption">{tr('This device is {0}. Paired devices nearby keep the same library, with no account and no internet.', status.device)}</span></div>
      </div>
    </>
  )
}

export function PairingSheet() {
  const { pairing, confirmed } = useSync()
  if (!pairing) return null
  const answer = (yes: boolean) => {
    void window.studio.syncConfirm(pairing.id, yes)
    if (yes) set({ confirmed: true }); else set({ pairing: undefined })
  }
  return (
    <Sheet title={tr('Pair with {0}?', pairing.name)} onClose={() => answer(false)} width={400} footer={<>
      <button className="btn" onClick={() => answer(false)}>{tr('Cancel')}</button>
      <button className="btn primary" disabled={confirmed} onClick={() => answer(true)}>{tr('Pair')}</button>
    </>}>
      <div className="column">
        <p className="pairing-code" style={{ fontSize: 32, letterSpacing: 6, textAlign: 'center', fontVariantNumeric: 'tabular-nums', margin: '8px 0' }}>
          {pairing.code.slice(0, 3)} {pairing.code.slice(3)}
        </p>
        <p>{tr('Check that {0} shows the same code, then pair on both devices.', pairing.name)}</p>
        {pairing.outgoing && <p className="caption">{tr('This device joins the library of {0}. The projects already here are added to it.', pairing.name)}</p>}
        {confirmed && <p className="caption">{tr('Waiting for {0}…', pairing.name)}</p>}
      </div>
    </Sheet>
  )
}
