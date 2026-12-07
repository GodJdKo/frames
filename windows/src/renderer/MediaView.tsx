import { tr } from '../shared/i18n'
import { CSSProperties, useRef, useState } from 'react'
import { AssetRef, isVideo } from '../shared/model'
import { assetUrl } from './media'
import { Icon } from './ui'

const length = (s: number) => `${Math.floor(Math.round(s) / 60)}:${String(Math.round(s) % 60).padStart(2, '0')}`

/** A picture, or a video that plays in place. `w` and `h` are its size on screen; `scale` undoes a zoomed parent. */
export function MediaView({ asset, w, h, style, scale = 1 }: { asset: AssetRef; w: number; h: number; style?: CSSProperties; scale?: number }) {
  const video = useRef<HTMLVideoElement>(null)
  const [playing, setPlaying] = useState(false)
  const [muted, setMuted] = useState(false)
  const media: CSSProperties = { objectFit: 'cover', ...style }
  if (!isVideo(asset)) return <div className="media"><img src={assetUrl(asset.fileName)} style={media} draggable={false} alt="" /></div>
  const still: CSSProperties = { transform: `scale(${1 / scale})` }
  // Presses on a button must not start moving or selecting what holds the video.
  const hush = { onPointerDown: (e: React.PointerEvent) => e.stopPropagation(), onDoubleClick: (e: React.MouseEvent) => e.stopPropagation() }
  return (
    <div className="media">
      <video ref={video} src={assetUrl(asset.fileName)} muted={muted} loop playsInline preload="metadata" style={media}
        onPlay={() => setPlaying(true)} onPause={() => setPlaying(false)} />
      {Math.min(w, h) >= 56 && <button className={`round play ${playing ? 'over-playing' : ''}`} style={still} aria-label={playing ? tr('Pause') : tr('Play')} {...hush}
        onClick={() => { const v = video.current!; if (v.paused) void v.play().catch(() => undefined); else v.pause() }}><Icon name={playing ? 'pause' : 'play'} size={15} /></button>}
      {w >= 110 && h >= 90 && <span className="length" style={{ ...still, transformOrigin: 'bottom left' }}>{length(asset.duration ?? 0)}</span>}
      {playing && w >= 110 && <button className="round mute over-playing" style={{ ...still, transformOrigin: 'bottom right' }} aria-label={muted ? tr('Unmute') : tr('Mute')} title={muted ? tr('Unmute') : tr('Mute')} {...hush}
        onClick={() => setMuted(!muted)}><Icon name={muted ? 'speakerOff' : 'speaker'} size={11} /></button>}
    </div>
  )
}
