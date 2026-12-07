# Frames

A minimal workspace for storyboards, moodboards, colour palettes and typography boards. Mac and Windows apps share one file format (see `docs/file-format.md`), so a library or a `.framesproject` file opens in either.

- `mac/` — SwiftUI app for macOS 14+. `./scripts/install.sh`
- `windows/` — Electron app for Windows 10/11. `npm install && npm run dev`; the GitHub workflow builds the installer.

## Downloads

Get the latest version from this repository's **Releases** page. The apps are not signed with a paid developer certificate, so the first launch needs one extra step.

- **Windows:** run `Frames Setup … .exe`. If Windows protects your PC, choose **More info**, then **Run anyway**.
- **Mac (macOS 14 or later):** unzip `Frames-Mac.zip` and move Frames to Applications. Open it once, then go to **System Settings › Privacy & Security** and choose **Open Anyway**.

To publish a new version, push a tag such as `v1.0.0`. Every push builds both apps; only a tag publishes them.
