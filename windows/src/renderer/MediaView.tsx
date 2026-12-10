import { tr } from '../shared/i18n'
import { CSSProperties, useEffect, useRef, useState } from 'react'
import { AssetRef, isVideo } from '../shared/model'
import { assetUrl } from './media'
import { Icon } from './ui'
import { useArrival } from './sync'
import { useApp } from './store'

/** A direct link to a picture, which can stand in while the file itself hasn't arrived. */
const pictureAddress = (url?: string) => (url && /^https:\/\/[^ ]+\.(jpe?g|png|gif|webp|avif)(\?[^ ]*)?$/i.test(url) ? url : undefined)

/**
 * In place of a file that hasn't arrived from another device yet: the picture from its source when that
 * is a picture online, otherwise the small picture sent over Bluetooth, otherwise a box with a link to
 * where it came from.
 */
function Waiting({ asset }: { asset: AssetRef }) {
  const source = useApp(s => s.lib.info?.[asset.fileName]?.source)
  const [online, setOnline] = useState(true)
  const [thumbnail, setThumbnail] = useState<string | null>(null)
  const arrived = useArrival(asset.fileName)
  useEffect(() => {
    let live = true
    void window.studio.syncThumbnail(asset.fileName).then(url => { if (live) setThumbnail(url) })
    return () => { live = false }
  }, [asset.fileName, arrived])
  const picture = pictureAddress(source)
  if (picture && online && !isVideo(asset)) return <div className="media"><img src={picture} style={{ objectFit: 'cover' }} draggable={false} alt="" onError={() => setOnline(false)} /></div>
  if (thumbnail) return <div className="media" title={tr('Arrives with the next sync on the same Wi-Fi')}><img src={thumbnail} style={{ objectFit: 'cover' }} draggable={false} alt="" /></div>
  return (
    <div className="media waiting" title={tr('Arrives with the next sync on the same Wi-Fi')}>
      <Icon name={isVideo(asset) ? 'play' : 'photo'} size={18} />
      {source && <button className="link" onPointerDown={e => e.stopPropagation()} onClick={() => void window.studio.openExternal(source)}>{tr('Open source')}</button>}
    </div>
  )
}

const length = (s: number) => `${Math.floor(Math.round(s) / 60)}:${String(Math.round(s) % 60).padStart(2, '0')}`

/** A picture, or a video that plays in place. `w` and `h` are its size on screen; `scale` undoes a zoomed parent. */
export function MediaView({ asset, w, h, style, scale = 1 }: { asset: AssetRef; w: number; h: number; style?: CSSProperties; scale?: number }) {
  const video = useRef<HTMLVideoElement>(null)
  const [playing, setPlaying] = useState(false)
  const [muted, setMuted] = useState(false)
  const media: CSSProperties = { objectFit: 'cover', ...style }
  const arrived = useArrival(asset.fileName)
  const [missing, setMissing] = useState<string | number>()
  const src = assetUrl(asset.fileName) + (arrived ? `?v=${arrived}` : '')
  if (missing === arrived) return <Waiting asset={asset} />
  if (!isVideo(asset)) return <div className="media"><img src={src} style={media} draggable={false} alt="" onError={() => setMissing(arrived)} /></div>
  const still: CSSProperties = { transform: `scale(${1 / scale})` }
  // Presses on a button must not start moving or selecting what holds the video.
  const hush = { onPointerDown: (e: React.PointerEvent) => e.stopPropagation(), onDoubleClick: (e: React.MouseEvent) => e.stopPropagation() }
  return (
    <div className="media">
      <video ref={video} src={src} onError={() => setMissing(arrived)} muted={muted} loop playsInline preload="metadata" style={media}
        onPlay={() => setPlaying(true)} onPause={() => setPlaying(false)} />
      {Math.min(w, h) >= 56 && <button className={`round play ${playing ? 'over-playing' : ''}`} style={still} aria-label={playing ? tr('Pause') : tr('Play')} {...hush}
        onClick={() => { const v = video.current!; if (v.paused) void v.play().catch(() => undefined); else v.pause() }}><Icon name={playing ? 'pause' : 'play'} size={15} /></button>}
      {w >= 110 && h >= 90 && <span className="length" style={{ ...still, transformOrigin: 'bottom left' }}>{length(asset.duration ?? 0)}</span>}
      {playing && w >= 110 && <button className="round mute over-playing" style={{ ...still, transformOrigin: 'bottom right' }} aria-label={muted ? tr('Unmute') : tr('Mute')} title={muted ? tr('Unmute') : tr('Mute')} {...hush}
        onClick={() => setMuted(!muted)}><Icon name={muted ? 'speakerOff' : 'speaker'} size={11} /></button>}
    </div>
  )
}
