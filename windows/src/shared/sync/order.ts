// Order keys for lists that several devices edit at once. Each element of a synced list carries a
// string that sorts it among the others, so moving an element changes only its own key and two moves
// made on different devices never mix the list up. The Mac app (OrderKey.swift) produces the very same
// keys; docs/sync.md describes them.

export const DIGITS = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
const digit = (c: string | undefined) => (c === undefined ? 0 : DIGITS.indexOf(c))

/** A key strictly between `a` and `b` ('' = before everything, undefined = after everything). Keys never end in '0'. */
export function between(a: string, b?: string): string {
  if (b !== undefined && !(a < b)) throw new Error(`order keys out of order: ${a} ${b}`)
  if (b !== undefined) {
    let n = 0
    while (n < b.length && (a[n] ?? '0') === b[n]) n++
    if (n > 0) return b.slice(0, n) + between(a.slice(n), b.slice(n))
  }
  const da = digit(a[0])
  const db = b === undefined ? DIGITS.length : digit(b[0])
  if (b === undefined && a.length > 0 && da < DIGITS.length - 1) return DIGITS[da + 1] // appending: grow slowly
  if (db - da > 1) return DIGITS[Math.round((da + db) / 2)]
  if (b !== undefined && b.length > 1) return b.slice(0, 1)
  return DIGITS[da] + between(a.slice(1), undefined)
}

/** `count` increasing keys between `a` and `b`, kept short by splitting the gap in halves. */
export function spread(a: string, b: string | undefined, count: number): string[] {
  if (count <= 0) return []
  if (b === undefined && a === '') {
    // A fresh list: evenly spaced keys of one length.
    let width = 1
    while (DIGITS.length ** width - 1 < count * 2) width++
    const step = Math.floor((DIGITS.length ** width - 1) / (count + 1))
    return Array.from({ length: count }, (_, i) => trimZeros(base62((i + 1) * step, width)))
  }
  const mid = between(a, b)
  const left = Math.floor((count - 1) / 2)
  return [...spread(a, mid, left), mid, ...spread(mid, b, count - 1 - left)]
}

function base62(value: number, width: number): string {
  let out = ''
  for (let i = 0; i < width; i++) { out = DIGITS[value % 62] + out; value = Math.floor(value / 62) }
  return out
}
function trimZeros(key: string): string {
  let end = key.length
  while (end > 1 && key[end - 1] === '0') end--
  return key.slice(0, end)
}

/**
 * Keys for `ids` in this order, keeping every key in `previous` that is still in order (the longest
 * run of them that already sorts correctly) and making new keys only for the rest.
 */
export function assignOrder(ids: string[], previous: Map<string, string>): string[] {
  const known = ids.map(id => previous.get(id))
  const keep = longestIncreasing(known)
  const result: (string | undefined)[] = ids.map((_, i) => (keep.has(i) ? known[i] : undefined))
  let i = 0
  while (i < ids.length) {
    if (result[i] !== undefined) { i++; continue }
    let j = i
    while (j < ids.length && result[j] === undefined) j++
    const keys = spread(i > 0 ? result[i - 1]! : '', j < ids.length ? result[j] : undefined, j - i)
    for (let k = i; k < j; k++) result[k] = keys[k - i]
    i = j
  }
  return result as string[]
}

/** Indices of the longest strictly increasing run of defined keys (earliest one on ties). */
function longestIncreasing(keys: (string | undefined)[]): Set<number> {
  const tails: number[] = [] // index of the smallest tail of each length
  const back: number[] = keys.map(() => -1)
  keys.forEach((key, i) => {
    if (key === undefined) return
    let lo = 0, hi = tails.length
    while (lo < hi) { const m = (lo + hi) >> 1; if (keys[tails[m]]! < key) lo = m + 1; else hi = m }
    back[i] = lo > 0 ? tails[lo - 1] : -1
    tails[lo] = i
  })
  const out = new Set<number>()
  let at = tails.length ? tails[tails.length - 1] : -1
  while (at >= 0) { out.add(at); at = back[at] }
  return out
}
