import type { BrowserWindow } from 'electron'
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

/** Development only: runs the steps in the file named by FRAMES_TEST_STEPS and saves screenshots. */
export async function runTestSteps(win: BrowserWindow) {
  const out = process.env.FRAMES_TEST_OUT!
  const steps: { wait?: number; eval?: string; shot?: string; width?: number; height?: number }[] =
    process.env.FRAMES_TEST_STEPS ? JSON.parse(readFileSync(process.env.FRAMES_TEST_STEPS, 'utf8')) : [{ wait: 1500, shot: 'start' }]
  win.setSize(1280, 820)
  for (const s of steps) {
    if (s.width && s.height) win.setSize(s.width, s.height)
    if (s.wait) await new Promise(r => setTimeout(r, s.wait))
    if (s.eval) {
      try { console.log('TEST', JSON.stringify(await win.webContents.executeJavaScript(s.eval))) } catch (e) { console.log('TEST error', (e as Error).message) }
    }
    if (s.shot) writeFileSync(join(out, `${s.shot}.png`), (await win.webContents.capturePage()).toPNG())
  }
}
