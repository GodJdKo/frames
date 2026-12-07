// Addresses on the websites the browse panel shows, and what can be imported from them.

export function pinterestCandidates(url: string): string[] {
  let u: URL
  try { u = new URL(url) } catch { return [url] }
  if (u.protocol !== 'https:' || u.hostname.toLowerCase() !== 'i.pinimg.com') return [url]
  const parts = u.pathname.split('/').filter(Boolean)
  if (parts.length < 2 || !/^(\d+x\d*|originals)(_.*)?$/.test(parts[0])) return [url]
  const found: string[] = []
  for (const size of ['originals', '736x']) { u.pathname = '/' + [size, ...parts.slice(1)].join('/'); found.push(u.toString()) }
  return found.includes(url) ? found : [...found, url]
}
export function isPinterestHost(host: string) { return host.toLowerCase().split('.').includes('pinterest') }
export function isPinPage(url: string): boolean {
  try { const u = new URL(url); const p = u.pathname.split('/'); const i = p.indexOf('pin'); return isPinterestHost(u.hostname) && i >= 0 && !!p[i + 1] } catch { return false }
}
export function arenaBlockID(url: string): number | undefined {
  try {
    const u = new URL(url)
    if (!['are.na', 'www.are.na'].includes(u.hostname.toLowerCase())) return undefined
    const p = u.pathname.split('/'), i = p.lastIndexOf('block')
    const n = i >= 0 ? Number(p[i + 1]) : NaN
    return Number.isInteger(n) ? n : undefined
  } catch { return undefined }
}
export function arenaSlug(input: string): string | undefined {
  let text = input.trim()
  if (text.includes('/')) {
    try {
      const u = new URL(text.includes('://') ? text : 'https://' + text)
      if (!['are.na', 'www.are.na'].includes(u.hostname.toLowerCase())) return undefined
      const parts = u.pathname.split('/').filter(Boolean)
      if (parts.length < 2) return undefined
      text = parts[parts.length - 1]
    } catch { return undefined }
  }
  return /^[a-z0-9_-]+$/i.test(text) ? text.toLowerCase() : undefined
}
export interface ArenaBlock {
  id: number; type: string; title?: string | null
  image?: { src: string; content_type?: string; small?: { src: string } } | null
  attachment?: { url: string; content_type?: string } | null
  content?: { plain: string } | null
  user?: { name: string } | null; source?: { url?: string | null } | null
}
export type Media = { kind: 'image' | 'video'; url: string; mime: string } | { kind: 'text'; text: string }
export function arenaMedia(b: ArenaBlock): Media | undefined {
  if (b.type === 'Text') return b.content ? { kind: 'text', text: b.content.plain } : undefined
  const a = b.attachment
  if (a?.content_type && ['video/mp4', 'video/quicktime', 'video/x-m4v'].includes(a.content_type) && a.url.startsWith('https:'))
    return { kind: 'video', url: a.url, mime: a.content_type }
  if (b.image?.src.startsWith('https:')) return { kind: 'image', url: b.image.src, mime: b.image.content_type ?? 'image/jpeg' }
  return undefined
}
export const arenaCredit = (b: ArenaBlock) => ({
  source: b.source?.url ?? `https://www.are.na/block/${b.id}`, author: b.user ? `${b.user.name} on Are.na` : undefined, title: b.title ?? undefined,
})
