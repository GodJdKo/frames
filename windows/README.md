# Frames for Windows

An Electron app that looks and works like the Mac app and opens the same files (see `../docs/file-format.md`).

```
npm install
npm run dev      # development
npm test         # model and file-format tests
npm run build:ble # Bluetooth helper for sync, needs Rust (https://rustup.rs); without it, sync uses the network only
npm run dist     # Windows installer in release/ (run on Windows, or by the GitHub workflow)
```
Data lives in `%APPDATA%/Frames` (override with `FRAMES_DATA_DIR`).

Translations for both apps live in `../docs/translations.txt`. After changing it, run `node scripts/translations.mjs`.
