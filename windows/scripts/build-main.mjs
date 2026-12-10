import { build } from 'esbuild'

const shared = { bundle: true, platform: 'node', format: 'cjs', target: 'node22', external: ['electron', 'electron-updater', 'fontkit', 'jszip', 'ffmpeg-static', '@automerge/automerge', 'bonjour-service'], logLevel: 'info', sourcemap: false }
await build({ ...shared, entryPoints: ['src/main/main.ts'], outfile: 'dist/main/main.js' })
await build({ ...shared, entryPoints: ['src/main/preload.ts'], outfile: 'dist/main/preload.js' })
await build({ ...shared, entryPoints: ['src/main/webview-preload.ts'], outfile: 'dist/main/webview-preload.js' })
