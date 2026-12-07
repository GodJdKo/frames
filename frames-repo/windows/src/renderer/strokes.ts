import type { Point, Stroke } from '../shared/model'
import { parseHex } from '../shared/model'

/** Repeatable randomness, so a textured stroke looks the same every time. */
function noise(id: string) {
  let h = 2166136261
  for (let i = 0; i < id.length; i++) h = Math.imul(h ^ id.charCodeAt(i), 16777619)
  return () => { h = (Math.imul(h, 1664525) + 1013904223) >>> 0; return h / 4294967296 - 0.5 }
}
function smooth(ctx: CanvasRenderingContext2D, pts: Point[]) {
  ctx.beginPath()
  ctx.moveTo(pts[0][0], pts[0][1])
  if (pts.length < 3) { ctx.lineTo(pts[pts.length - 1][0], pts[pts.length - 1][1]); return }
  for (let i = 1; i < pts.length - 1; i++) ctx.quadraticCurveTo(pts[i][0], pts[i][1], (pts[i][0] + pts[i + 1][0]) / 2, (pts[i][1] + pts[i + 1][1]) / 2)
  ctx.lineTo(pts[pts.length - 1][0], pts[pts.length - 1][1])
}
function rgba(hex: string, a: number) {
  const c = parseHex(hex) ?? { r: 0, g: 0, b: 0 }
  return `rgba(${Math.round(c.r * 255)},${Math.round(c.g * 255)},${Math.round(c.b * 255)},${a})`
}

/** Draws strokes whose points are multiplied by (sx, sy), as the Mac app does, so the two look alike. */
export function paintStrokes(ctx: CanvasRenderingContext2D, strokes: Stroke[], sx: number, sy: number) {
  for (const s of strokes) {
    if (!s.points.length) continue
    const pts = s.points.map((p): Point => [p[0] * sx, p[1] * sy])
    const w = s.width * sx, rnd = noise(s.id)
    ctx.save()
    ctx.lineCap = 'round'; ctx.lineJoin = 'round'
    switch (s.tool) {
      case 'pen': ctx.strokeStyle = rgba(s.color, 1); ctx.lineWidth = w; smooth(ctx, pts); ctx.stroke(); break
      case 'marker': ctx.lineCap = 'square'; ctx.strokeStyle = rgba(s.color, 0.45); ctx.lineWidth = w; smooth(ctx, pts); ctx.stroke(); break
      case 'pencil':
        for (let k = 0; k < 3; k++) {
          ctx.strokeStyle = rgba(s.color, 0.5); ctx.lineWidth = w * 0.45
          smooth(ctx, pts.map((p): Point => [p[0] + rnd() * w * 0.45, p[1] + rnd() * w * 0.45])); ctx.stroke()
        }
        break
      case 'crayon': {
        ctx.fillStyle = rgba(s.color, 0.6)
        const spacing = Math.max(w * 0.22, 0.5)
        let prev = pts[0]
        for (const p of pts) {
          const steps = Math.max(Math.floor(Math.hypot(p[0] - prev[0], p[1] - prev[1]) / spacing), 1)
          for (let step = 1; step <= steps; step++) {
            const t = step / steps
            for (let d = 0; d < 7; d++) {
              const x = prev[0] + (p[0] - prev[0]) * t + rnd() * w, y = prev[1] + (p[1] - prev[1]) * t + rnd() * w
              const side = w * (0.12 + Math.abs(rnd()) * 0.22)
              ctx.beginPath(); ctx.ellipse(x, y, side / 2, side / 2, 0, 0, Math.PI * 2); ctx.fill()
            }
          }
          prev = p
        }
        break
      }
      case 'line': case 'arrow': {
        const a = pts[0], b = pts[pts.length - 1]
        ctx.strokeStyle = rgba(s.color, 1); ctx.lineWidth = w
        ctx.beginPath(); ctx.moveTo(a[0], a[1]); ctx.lineTo(b[0], b[1])
        if (s.tool === 'arrow') {
          const angle = Math.atan2(b[1] - a[1], b[0] - a[0]), head = w * 3.5
          for (const turn of [Math.PI * 0.82, -Math.PI * 0.82]) { ctx.moveTo(b[0], b[1]); ctx.lineTo(b[0] + Math.cos(angle + turn) * head, b[1] + Math.sin(angle + turn) * head) }
        }
        ctx.stroke()
      }
    }
    ctx.restore()
  }
}
