import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import { assignOrder, between, spread } from '../src/shared/sync/order'
import { apply, deviceState, diff, fromTree, rebase, toTree, Tree } from '../src/shared/sync/tree'

describe('order keys', () => {
  it('always finds a key in between', () => {
    const cases: [string, string | undefined][] = [['', undefined], ['', 'V'], ['V', undefined], ['V', 'W'], ['z', undefined], ['', '1'], ['V5', 'W'], ['a', 'a1'], ['zz', undefined]]
    for (const [a, b] of cases) {
      const k = between(a, b)
      expect(k > a).toBe(true)
      if (b !== undefined) expect(k < b).toBe(true)
      expect(k.endsWith('0')).toBe(false)
    }
  })
  it('stays short when appending one by one', () => {
    let last = ''
    for (let i = 0; i < 1000; i++) last = between(last, undefined)
    expect(last.length).toBeLessThan(40)
  })
  it('spreads keys evenly and in order', () => {
    for (const n of [1, 2, 5, 61, 62, 500]) {
      const keys = spread('', undefined, n)
      expect(keys.length).toBe(n)
      expect([...keys].sort()).toEqual(keys)
      expect(new Set(keys).size).toBe(n)
    }
    const inner = spread('a', 'b', 40)
    expect([...inner].sort()).toEqual(inner)
    expect(inner.every(k => k > 'a' && k < 'b')).toBe(true)
  })
  it('re-keys only what moved', () => {
    const ids = ['a', 'b', 'c', 'd', 'e']
    const first = assignOrder(ids, new Map())
    const prev = new Map(ids.map((id, i) => [id, first[i]]))
    const moved = ['a', 'c', 'd', 'e', 'b']
    const keys = assignOrder(moved, prev)
    expect([...keys].sort()).toEqual(keys)
    moved.forEach((id, i) => { if (id !== 'b') expect(keys[i]).toBe(prev.get(id)) })
  })
})

const library = () => JSON.parse(readFileSync('tests/fixtures/mac-library.json', 'utf8'))

describe('sync tree', () => {
  it('round-trips the Mac library, with view state kept apart', () => {
    const lib = library()
    const device = deviceState(lib)
    const tree = toTree(lib)
    expect(JSON.stringify(tree)).not.toContain('selectedSectionID')
    expect(JSON.stringify(tree)).not.toContain('viewport')
    expect(fromTree(tree, device)).toEqual(lib)
  })
  it('turns an edit into a few operations', () => {
    const lib = library()
    const before = toTree(lib)
    const p = lib.projects[0]
    p.name = 'Renamed'
    const moved = p.sections.shift()
    p.sections.push(moved)
    const after = toTree(lib, before)
    const ops = diff(before, after)
    expect(ops).toContainEqual({ op: 'text', path: ['projects', p.id, 'name'], value: 'Renamed' })
    expect(ops.length).toBe(2)
    expect(apply(before, ops)).toEqual(after)
  })
  it('merges two devices that edited different things', () => {
    const lib = library()
    const base = toTree(lib)
    const [p, q] = lib.projects
    const a = structuredClone(lib); a.projects[0].name = 'From A'
    const b = structuredClone(lib); b.projects[1].color = '#112233'; b.projects.push({ ...structuredClone(q), id: 'NEW' })
    const merged = apply(apply(base, diff(base, toTree(a, base))), diff(base, toTree(b, base)))
    const out = fromTree(merged, deviceState(lib))
    expect(out.projects[0].name).toBe('From A')
    expect(out.projects[1].color).toBe('#112233')
    expect(out.projects.map((x: any) => x.id)).toEqual([p.id, q.id, ...lib.projects.slice(2).map((x: any) => x.id), 'NEW'])
  })
  it('undoes a step without taking back a later change from elsewhere', () => {
    const lib = library()
    const before = toTree(lib)
    const mine = structuredClone(lib); mine.projects[0].name = 'Mine'
    const after = toTree(mine, before)
    const theirs = structuredClone(mine); theirs.projects[1].name = 'Theirs'
    const current = toTree(theirs, after)
    const undone = rebase(current, after, before) as Tree
    const out = fromTree(undone, deviceState(lib))
    expect(out.projects[0].name).toBe(lib.projects[0].name)
    expect(out.projects[1].name).toBe('Theirs')
  })
})

import * as A from '@automerge/automerge'
import { absorb, applyOps, mergeDocs, newDoc, readTree } from '../src/main/syncDoc'

describe('automerge document', () => {
  it('is made from library.json and reads back the same library', () => {
    const lib = library()
    const doc = absorb(newDoc(), lib)
    expect(fromTree(readTree(doc), deviceState(lib))).toEqual(lib)
  })
  it('merges notes typed at the same time on two devices, and moves made on both', () => {
    const lib = library()
    const shared = absorb(newDoc(), lib)
    const base = readTree(shared)
    const p = lib.projects[0]
    const a = structuredClone(lib), b = structuredClone(lib)
    a.projects[0].name = p.name + ' one'
    b.projects[0].name = 'The ' + p.name
    a.projects.push(a.projects.shift())
    b.projects.reverse()
    const docA = applyOps(A.clone(shared), diff(base, toTree(a, base)))
    const docB = applyOps(A.clone(shared), diff(base, toTree(b, base)))
    const merged = fromTree(readTree(mergeDocs(docA, docB)), deviceState(lib))
    expect(merged.projects.find((x: any) => x.id === p.id).name).toBe(`The ${p.name} one`)
    expect(merged.projects.length).toBe(lib.projects.length)
    expect(fromTree(readTree(mergeDocs(docB, docA)), deviceState(lib))).toEqual(merged)
  })
  it('keeps a deletion when the other device edited the deleted thing', () => {
    const lib = library()
    const shared = absorb(newDoc(), lib)
    const base = readTree(shared)
    const a = structuredClone(lib), b = structuredClone(lib)
    const gone = a.projects.pop()
    b.projects[b.projects.length - 1].name = 'Edited'
    const merged = fromTree(readTree(mergeDocs(applyOps(A.clone(shared), diff(base, toTree(a, base))), applyOps(A.clone(shared), diff(base, toTree(b, base))))))
    expect(merged.projects.some((x: any) => x.id === gone.id)).toBe(false)
  })
})

import { existsSync, writeFileSync } from 'node:fs'

// The Mac app checks its own sync code against this file, so both apps build the same trees,
// operations and order keys. FRAMES_UPDATE_FIXTURES=1 rewrites it.
describe('shared sync fixtures', () => {
  it('match what this code produces', () => {
    const lib = library()
    const cases: { name: string; before: unknown; after: unknown }[] = []
    cases.push({ name: 'first launch', before: null, after: lib })
    const renamed = structuredClone(lib)
    renamed.projects[0].name = 'Renamed project'
    renamed.projects[0].sections.push(renamed.projects[0].sections.shift())
    cases.push({ name: 'rename and move a section', before: lib, after: renamed })
    const board = structuredClone(lib)
    const mood = board.projects.flatMap((p: any) => p.sections).find((s: any) => s.content.moodboard?._0.items.length > 2).content.moodboard._0
    mood.items.push(mood.items.shift())
    mood.items.splice(1, 1)
    mood.items[0].note = 'A new note'
    mood.items.unshift({ id: '0D4A8C9E-5B7F-4E21-9C3A-1F2E3D4C5B6A', content: { swatch: { _0: '#FF0000' } }, frame: [[0, 0], [96, 96]], note: '' })
    mood.viewport = { offset: [10, 20], scale: 2 }
    board.selectedProjectID = board.projects[1].id
    cases.push({ name: 'reorder, add, delete and annotate items', before: lib, after: board })

    const out = {
      orderKeys: [
        ...([['', undefined], ['', 'V'], ['V', undefined], ['V', 'W'], ['z', undefined], ['', '1'], ['V5', 'W'], ['a', 'a1'], ['zz', undefined]] as [string, string | undefined][])
          .map(([a, b]) => ({ a, b: b ?? null, key: between(a, b) })),
      ],
      spreads: ([['', null, 1], ['', null, 7], ['', null, 100], ['a', 'b', 9], ['V', null, 5]] as [string, string | null, number][])
        .map(([a, b, n]) => ({ a, b, count: n, keys: spread(a, b ?? undefined, n) })),
      assignments: [{ ids: ['a', 'c', 'd', 'e', 'b', 'f'], previous: { a: 'G', b: 'V', c: 'k', d: 'r', e: 'v' } }]
        .map(c => ({ ...c, keys: assignOrder(c.ids, new Map(Object.entries(c.previous))) })),
      cases: cases.map(c => {
        const beforeTree = c.before ? toTree(c.before) : {}
        const afterTree = toTree(c.after, beforeTree)
        return { ...c, beforeTree, afterTree, ops: diff(beforeTree, afterTree), device: deviceState(c.after) }
      }),
    }
    const file = '../docs/sync-fixtures.json'
    const text = JSON.stringify(out, null, 1) + '\n'
    if (process.env.FRAMES_UPDATE_FIXTURES || !existsSync(file)) writeFileSync(file, text)
    expect(JSON.parse(readFileSync(file, 'utf8'))).toEqual(JSON.parse(text))
  })
})
