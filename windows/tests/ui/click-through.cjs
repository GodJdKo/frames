// Clicks through the built app and checks what moved where: layouts, workspaces, the Research lock,
// the sidebar, full screen and languages. Run after `npm run build`:
//   npx electron tests/ui/click-through.cjs
// It works in a scratch folder, so your own library and settings are never touched.
const { app, BrowserWindow, Menu } = require('electron')
const fs = require('fs'), os = require('os'), path = require('path')

const root = path.join(__dirname, '..', '..')
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'frames-ui-'))
const shots = process.env.UI_SHOTS || path.join(scratch, 'shots')
fs.mkdirSync(path.join(scratch, 'data'), { recursive: true }); fs.mkdirSync(shots, { recursive: true })
process.env.FRAMES_DATA_DIR = path.join(scratch, 'data')
app.setPath('userData', path.join(scratch, 'profile'))

const board = { moodboard: { _0: { items: [], viewport: { offset: [0, 0], scale: 1 } } } }
const project = {
  id: 'P', name: 'Test', selectedSectionID: 'M',
  sections: [{ id: 'M', name: 'Moodboard', content: board },
    { id: 'S', name: 'Storyboard', content: { storyboard: { _0: { frames: [], aspect: 'widescreen', frameSize: 'medium', showsNotes: true } } } }],
}
fs.writeFileSync(path.join(scratch, 'data', 'library.json'), JSON.stringify({ version: 1, projects: [project], selectedProjectID: 'P' }))
require(path.join(root, require(path.join(root, 'package.json')).main))

const wait = ms => new Promise(r => setTimeout(r, ms))
let failed = 0
const check = (step, got, expected) => {
  const ok = JSON.stringify(got) === JSON.stringify(expected)
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${step}: ${JSON.stringify(got)}`)
  // The ::error:: line shows on the run's page on GitHub.
  if (!ok) { failed++; console.log(`::error::${step}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(got)}`) }
}
const fail = message => { console.log(`::error::${message}`); app.exit(1) }
setTimeout(() => fail('The click-through did not finish in four minutes.'), 240000)

app.whenReady().then(async () => {
  await wait(2500)
  const w = BrowserWindow.getAllWindows()[0]
  const errors = []
  w.webContents.on('console-message', e => { if (e.level === 'error') errors.push(e.message) })
  const js = c => w.webContents.executeJavaScript(c)
  const load = async language => {
    await js(`localStorage.clear(); localStorage.setItem('frames.settings', JSON.stringify({ tourSeen: true, autoUpdate: false, language: '${language}' })); 1`)
    w.webContents.reload(); await wait(3500)
  }
  const shot = async name => { await wait(300); fs.writeFileSync(path.join(shots, `${name}.png`), (await w.webContents.capturePage()).toPNG()) }
  const send = async (type, x, y) => { w.webContents.sendInputEvent({ type, x: Math.round(x), y: Math.round(y), button: 'left', clickCount: 1 }); await wait(40) }
  const move = async selector => {
    const p = await js(`(() => { const e = ${selector}; if (!e) return null; const r = e.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2] })()`)
    if (!p) throw new Error('Nothing on screen matches ' + selector)
    await send('mouseMove', ...p); await wait(150); return p
  }
  const click = async selector => { const p = await move(selector); await send('mouseDown', ...p); await send('mouseUp', ...p); await wait(450) }
  const drag = async (from, to) => {
    const b = await move(to), a = await move(from)
    await send('mouseDown', ...a)
    for (let i = 1; i <= 8; i++) {
      w.webContents.sendInputEvent({ type: 'mouseMove', button: 'left', modifiers: ['leftbuttondown'], x: Math.round(a[0] + (b[0] - a[0]) * i / 8), y: Math.round(a[1] + (b[1] - a[1]) * i / 8) })
      await wait(40)
    }
    await send('mouseUp', ...b); await wait(450)
  }
  /** What each workspace shows, left to right and then top to bottom. */
  const areas = () => js(`[...document.querySelectorAll('.area-slot')].filter(s => getComputedStyle(s).visibility !== 'hidden')
    .map(s => ({ r: s.getBoundingClientRect(), t: s.querySelector('.area-title')?.textContent ?? 'Research' }))
    .sort((a, b) => Math.round(a.r.x) - Math.round(b.r.x) || a.r.y - b.r.y).map(a => a.t)`)
  const layouts = () => Menu.getApplicationMenu().items.find(i => i.submenu?.items.some(x => /\+5$/.test(x.accelerator || '')))
  const layoutNames = () => layouts().submenu.items.map(i => i.label).filter(Boolean)
  const menu = async (...labels) => {
    let items = layouts().submenu.items, item
    for (const label of labels) { item = items.find(i => i.label === label); if (!item) throw new Error('No menu item ' + label); items = item.submenu?.items }
    item.click(); await wait(600)
  }
  const slot = t => `[...document.querySelectorAll('.area-slot')].find(s => (s.querySelector('.area-title')?.textContent ?? 'Research') === ${JSON.stringify(t)})`
  const bar = t => `${slot(t)}.querySelector('.area-head .push')`
  const nth = i => `[...document.querySelectorAll('.area-slot')].sort((a, b) => a.getBoundingClientRect().x - b.getBoundingClientRect().x)[${i}].querySelector('.area-title')`
  const row = t => `[...document.querySelectorAll('.menu-row')].find(b => (b.querySelector('.menu-label, .section-name')?.textContent ?? b.innerText.trim()) === ${JSON.stringify(t)})`
  const side = t => `[...document.querySelectorAll('.section-row')].find(b => b.innerText.trim().endsWith(${JSON.stringify(t)}))`
  const research = `document.querySelector('.research-toggle')`
  const gap = () => js(`Math.round(innerWidth - ${research}.getBoundingClientRect().right)`)

  try {
    w.setContentSize(1280, 820)
    await load('en'); await shot('1-start')
    check('starts with one workspace', await areas(), ['Moodboard'])
    check('basic layouts in the menu', layoutNames().slice(0, 5), ['Single', 'Side by Side', 'Stacked', 'One Large, Two Small', 'Grid of Four'])
    await click(research); check('Research opens on the right', await areas(), ['Moodboard', 'Research'])
    await js(`window.__web = document.querySelector('webview'); 1`)
    await drag(bar('Research'), bar('Moodboard')); check('dragging swaps them', await areas(), ['Research', 'Moodboard'])
    check('the website is not reloaded by a swap', await js(`!!window.__web && window.__web === document.querySelector('webview')`), true)
    await drag(bar('Research'), bar('Moodboard')); check('and swaps them back', await areas(), ['Moodboard', 'Research'])
    await click(`document.querySelector('.area-lock')`)
    await drag(bar('Research'), bar('Moodboard')); check('locked Research cannot be dragged', await areas(), ['Moodboard', 'Research'])
    await drag(bar('Moodboard'), bar('Research')); check('nor dropped onto', await areas(), ['Moodboard', 'Research'])
    await menu('One Large, Two Small'); await shot('2-layout')
    check('a layout adds workspaces', (await areas()).length, 4)
    check('locked Research stays on the right', (await areas()).at(-1), 'Research')
    await menu('Save Current Layout…'); await click(`document.querySelector('.scrim .btn.primary')`)
    check('the saved layout is listed', layoutNames().includes('Layout 1'), true)
    await menu('Single'); check('Single keeps locked Research', await areas(), ['Moodboard', 'Research'])
    await menu('Layout 1'); check('the saved layout comes back', (await areas()).length, 4)
    await click(`document.querySelector('.area-lock')`); await menu('Single'); check('unlocked, Single leaves one', (await areas()).length, 1)
    await click(`document.querySelector('.area-type')`); await move(row('Add Section')); await shot('3-add-section'); await click(row('Typography'))
    check('Add Section shows the new section', await areas(), ['Typography'])
    await click(`document.querySelector('.area-type')`); await click(row('Storyboard'))
    check('the workspace menu switches section', await areas(), ['Storyboard'])
    await menu('Side by Side'); await click(nth(0)); await click(side('Moodboard'))
    check('the sidebar fills the workspace clicked last', (await areas())[0], 'Moodboard')
    const left = (await areas())[0]
    await click(nth(1)); await click(side('Typography'))
    check('and only that one', await areas(), [left, 'Typography'])
    w.webContents.sendInputEvent({ type: 'keyDown', keyCode: '5', modifiers: ['control'] }); await wait(600)
    check('Ctrl+5 gives four workspaces', (await areas()).length, 4); await shot('4-grid')
    await menu('Delete Layout', 'Layout 1'); check('a saved layout can be deleted', layoutNames().includes('Layout 1'), false)
    await click(research); const before = await areas()
    check('Research opens on the right of a grid', before.at(-1), 'Research')
    w.webContents.reload(); await wait(3500); check('workspaces are kept after a reload', await areas(), before)

    if (process.platform === 'win32') {
      await shot('5-window')
      check('Research is clear of the window buttons', (await gap()) >= 140, true)
      w.setFullScreen(true); await wait(1500); await shot('6-full-screen')
      check('full screen leaves no empty space', (await gap()) < 40, true)
      w.setFullScreen(false); await wait(1500)
      check('leaving full screen makes room again', (await gap()) >= 140, true)
    }
    for (const [language, name] of [['fr', 'Recherche'], ['es', 'Investigación'], ['de', 'Recherche'], ['it', 'Ricerca']]) {
      await load(language); await shot(`7-${language}`)
      check(`${language}: the Research button`, await js(`${research}.textContent`), name)
      check(`${language}: the layouts are translated`, layoutNames().includes('Single') || layoutNames().includes('Grid of Four'), false)
    }
    check('no errors in the page', errors.slice(0, 3), [])
  } catch (e) { fail(e.message); return }
  console.log(failed ? `${failed} checks failed` : 'All checks passed')
  app.exit(failed ? 1 : 0)
})
