import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { fileURLToPath } from 'node:url'

const here = (p: string) => fileURLToPath(new URL(p, import.meta.url))

export default defineConfig({
  root: 'web',
  base: './',
  plugins: [react()],
  // The interface lives in windows/; its packages come from here so that one copy of React is used.
  resolve: { dedupe: ['react', 'react-dom'], alias: { react: here('node_modules/react'), 'react-dom': here('node_modules/react-dom') } },
  server: { fs: { allow: [here('..')] } },
  build: { outDir: '../dist', emptyOutDir: true, target: 'chrome120' },
})
