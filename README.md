<p align="center">
  <img src="mac/Resources/logo.png" width="120" alt="Frames logo">
</p>

<h1 align="center">Frames</h1>

<p align="center">
  A calm, minimal workspace for the visual side of a project:<br>
  <b>moodboards, storyboards, colour palettes and typography</b> in one place. For Mac and Windows.
</p>

<p align="center">
  <a href="https://github.com/fuckofflee/frames/releases/latest/download/Frames-Mac.zip"><img src="docs/images/download-mac.svg" width="270" alt="Download Frames for Mac"></a>
  &nbsp;&nbsp;
  <a href="https://github.com/fuckofflee/frames/releases/latest/download/Frames-Windows-Setup.exe"><img src="docs/images/download-windows.svg" width="270" alt="Download Frames for Windows"></a>
</p>

<p align="center">
  <a href="https://fuckofflee.github.io/frames/">Website</a> ·
  <a href="#tell-us-what-you-think">Give feedback</a> ·
  <a href="#for-developers">For developers</a>
</p>

<p align="center"><b>English</b> · <a href="README.fr.md">Français</a></p>

<p align="center"><sub>Version 1.5.1 · <a href="#new-in-151">What's new</a> · <a href="docs/etat-du-projet.md">Where the project stands</a></sub></p>

![Research open on the right of a moodboard, showing Japanese prints on a museum website](docs/images/browse.png)

Free, no account, works offline. Your projects stay on your computer.

**Contents**

- [Download](#download)
- [New in 1.5.1](#new-in-151)
- [What it looks like](#what-it-looks-like)
- [Getting started](#getting-started)
- [What you can do](#what-you-can-do)
- [Shortcuts](#shortcuts)
- [Your files](#your-files)
- [Tell us what you think](#tell-us-what-you-think)
- [For developers](#for-developers): [run it](#run-it), [how the code is laid out](#how-the-code-is-laid-out), [make your own changes](#make-your-own-changes), [what goes into main](#what-goes-into-main)
- [Where the project stands](#where-the-project-stands)
- [Licence](#licence) · [Third-party software](#third-party-software)

---

# For everyone

## Download

| | | |
|---|---|---|
| **Mac** (macOS 14 or later) | [**⬇ Download for Mac**](https://github.com/fuckofflee/frames/releases/latest/download/Frames-Mac.zip) | Apple silicon and Intel |
| **Windows** (10 or 11) | [**⬇ Download for Windows**](https://github.com/fuckofflee/frames/releases/latest/download/Frames-Windows-Setup.exe) | 64-bit installer |

Frames is made by people, not a company, so it isn't signed with a paid Apple or Microsoft certificate. Your computer asks once before opening it:

- **Mac:** unzip, move Frames to Applications and open it. When macOS blocks it, go to **System Settings › Privacy & Security** and choose **Open Anyway**.
- **Windows:** run the installer. If "Windows protected your PC" appears, choose **More info**, then **Run anyway**.

After that, Frames keeps itself up to date: when a new version is ready, a small orange dot appears on the Settings button, and it asks before installing. Your projects are kept.

## New in 1.5.1

- **Layout menu** instead of tabs above the workspace: five basic layouts, plus your own. It is in the menu bar on Mac and under the Frames logo on Windows.
- **One menu per workspace** for its sections, Notes, Research and **Add Section**.
- **Drag a workspace** by its top bar onto another to swap them.
- **Research** has its own button, opens on the right and can be **locked** in place.
- Fixes: the Mac window buttons are back, Settings fits the screen, and selected text is readable.

The full list is in the [release notes](RELEASE_NOTES.md).

## New in 1.5

The biggest update since Frames came out. Both apps now do the same things.

- 🧠 **Mind maps** on Mac and Windows: branch ideas out from the middle, hang pictures from them, frame groups, fold branches.
- 📝 **Notes** in Markdown beside your boards. Link a word to a picture, a section or another note, or drop something on a note to link it. Save a note as a `.md` file.
- 🪟 **Split the window into areas**, like in Blender: each area shows a board, your notes or Research. Save the layouts you like.
- 🌐 **A better browser**: tabs, YouTube, GifCities, Pinterest videos and carousels. Items you add appear on the board you clicked last.
- ▶️ **YouTube on your boards**: videos play in place and you can capture a frame.
- 🎞 **GIFs stay animated**, and pictures are stored as JPEG XL on Mac to save space.
- ✂️ **Copy, cut and paste** board elements, copy a picture, save a copy, open the page it came from. Drag elements between areas.
- 🎨 Copy a palette's colours as a list or as CSS. Take colours from anything on screen.
- 🖤 **Black theme**, a new logo, and **keep the window on top** with an opacity slider.
- 👋 **A short tour** on first launch (Help › Show Tour to see it again), and an orange dot on Settings when an update is waiting.

## What it looks like

### Research without leaving your board
Look through Are.na, Pinterest or any website right inside Frames, with the **Research** button. Drag a picture onto your board, or press the **+** that appears on it. No downloads folder to sort through.

### Mind map
Branch ideas out from a central one. Spacing is automatic, each branch keeps its colour, and you can hang pictures from any idea, frame groups and fold branches.

![A mind map with four coloured branches, some ending in pictures](docs/images/mindmap.png)

### Notes
Write in Markdown beside your boards. Link a word to a section, a picture or another note, drop a picture into the text, and tick off a list.

![A note with a heading, links to other sections and a picture, open beside a moodboard](docs/images/notes.png)

### Moodboard
Drop or paste images and videos, move them freely, add text, notes, colour chips and sketches.

![A moodboard with pictures, a line of text and four colour chips](docs/images/moodboard.png)

### Storyboard
Frames in order, grouped into scenes, each with a description and shot size, lens and movement. Present it, or export it as a video.

![A storyboard with two scenes of three shots each](docs/images/storyboard.png)

### Colour palette
Colours grouped in categories you name. Pick one from anywhere on screen, or take them from a picture.

![A colour palette with three categories](docs/images/palette.png)

### Typography
Compare fonts side by side with your own sample text.

![Four fonts shown with sample text](docs/images/typography.png)

<details>
<summary><sub>About these pictures</sub></summary>

<sub>Screenshots are from the Windows app. The Mac app has the same layout.</sub>

<sub>Artworks shown are public domain (CC0) from the [Cleveland Museum of Art](https://www.clevelandart.org/open-access): [Wearing Blanket](https://clevelandart.org/art/1921.560); [Charles Sheeler, Church Street El](https://clevelandart.org/art/1977.43); [Odilon Redon, Vase of Flowers](https://clevelandart.org/art/1958.46); [Theo van Rysselberghe, Poster for the Lembrée Gallery](https://clevelandart.org/art/1968.257); [Piet Mondrian, Composition with Red, Yellow, and Blue](https://clevelandart.org/art/1967.215); [Henri de Toulouse-Lautrec, May Milton](https://clevelandart.org/art/1952.10); [Fourth-Phase Chief Blanket Style Rug](https://clevelandart.org/art/1937.903); [Louis Comfort Tiffany, Vase](https://clevelandart.org/art/1997.304); [Utagawa Hiroshige, Evening Snow at Kambara](https://clevelandart.org/art/1985.317); [Tunic Fragments with Bird-Headed Creature](https://clevelandart.org/art/2005.53); [Georgia O'Keeffe, Morning Glory with Black](https://clevelandart.org/art/1958.42). The prints in the Research area are by Utagawa Hiroshige, shown on the Cleveland Museum of Art website.</sub>
</details>

## Getting started

1. Open Frames. Click **New Project** in the sidebar and give it a name.
2. A project starts with a moodboard. Click **+** to add a storyboard, colour palette or typography board or a mind map.
3. Drag images or videos from your computer onto a board.
4. Click **Research** to look through Are.na, Pinterest or any website beside your board, and drag in what you like.
5. Use the share button to export.

## What you can do

| | |
|---|---|
| **Find references** | Are.na and Pinterest built in, browser tabs, and **Add Website…** keeps any other site in the same menu |
| **Moodboard** | Align, group, tidy up, crop, rotate, annotate and sketch |
| **Storyboard** | Drag to reorder, scene headings, blank frames to draw on, soundtrack, present |
| **Mind map** | Branch ideas out from the middle, hang pictures from them, frame groups, fold branches |
| **Notes** | Write in Markdown beside your boards, link words to a picture, a section or another note, save a note as Markdown |
| **Your layout** | Split the window into areas, choose what each one shows, drag them to swap places, pick or save layouts in the Layout menu |
| **Video** | Play videos on boards, crop them; YouTube links play in place and you can capture a frame |
| **Export** | Moodboard as PNG, storyboard as PDF or MP4, shot list as CSV, whole project as a pitch deck |
| **Organise** | Search across projects, tags and sources, templates, copy, paste or drag between boards and areas |
| **Keep your work safe** | One automatic backup a day, and project files you can send to someone else |
| **Make it yours** | Light, dark or black, your own accent colour, a background picture, keep the window on top; in English, French, Spanish, German or Italian |

## Shortcuts

| | Mac | Windows |
|---|---|---|
| New project | ⌘N | Ctrl+N |
| New section | ⌘T | Ctrl+T |
| Search all projects | ⌘F | Ctrl+F |
| Show or hide Research | ⇧⌘A | Ctrl+Shift+A |
| Switch layout | ⌘1 to ⌘9 | Ctrl+1 to Ctrl+9 |
| Show or hide the sidebar | ⌃⌘S | Ctrl+Alt+S |
| Present a storyboard | ⌘↩ | Ctrl+Enter |
| Export | ⌘E | Ctrl+E |
| Move the selection a layer up / down | + / − | + / − |
| Undo / redo | ⌘Z / ⇧⌘Z | Ctrl+Z / Ctrl+Shift+Z |
| Settings | ⌘, | Ctrl+, |

## Your files

Everything stays on your computer: `~/Library/Application Support/Frames` on Mac, `%APPDATA%\Frames` on Windows. Frames only goes online when you browse a website or play an online video in it, and to check for a new version.

Both apps use the same format ([details](docs/file-format.md)), so a `.framesproject` made on one opens on the other.

Lost something? **File › Recover from Automatic Backups…** brings back a day's copy without replacing anything.

## Tell us what you think

Something broken, an idea, or just want to show what you made? Every message is read, and a lot of Frames came from them. English and French are both fine.

| | |
|---|---|
| 🐛 **Something's wrong** | [Report a problem](https://github.com/fuckofflee/frames/issues/new?template=bug.yml) |
| 💡 **I have an idea** | [Suggest something](https://github.com/fuckofflee/frames/issues/new?template=idea.yml) |
| 👋 **Just saying hi** | [Leave a message](https://github.com/fuckofflee/frames/issues/new?template=hello.yml) |
| ✉️ **No GitHub account?** | Use the email address on the [website](https://fuckofflee.github.io/frames/#guestbook) |

The forms need a free GitHub account. You can also [read what others have written](https://github.com/fuckofflee/frames/issues).

---

# For developers

Frames is two native-feeling apps that share one file format: a SwiftUI app for Mac and an Electron app for Windows. You're welcome to change anything, keep your own version, and send back what could help everyone.

## Run it

**Mac** (macOS 14+, Swift 5.9 or newer; Xcode recommended):

```bash
cd mac
./scripts/install.sh && open /Applications/Frames.app   # build and install
./scripts/build_app.sh                                  # only build mac/build/Frames.app
swift test                                              # tests (needs Xcode for XCTest)
open Package.swift                                      # work in Xcode
```

**Windows** (Node 22):

```bash
cd windows
npm install
npm run dev      # run in development
npm test         # model and file-format tests
npm run dist     # Windows installer in release/ (on Windows, or by the GitHub workflow)
```

**Don't touch your real library while testing.** Both apps read `FRAMES_DATA_DIR`: point it at a scratch folder and your own projects are never touched by an experimental build.

```bash
FRAMES_DATA_DIR=~/Library/Application\ Support/Frames-Dev mac/build/Frames.app/Contents/MacOS/Frames
```

More detail: [mac/README.md](mac/README.md) · [windows/README.md](windows/README.md)

## How the code is laid out

| Folder | What's in it |
|---|---|
| `mac/Sources/FramesCore` | Data model, saving, undo, image decoding, layout maths. No UI, fully tested |
| `mac/Sources/Frames` | The Mac interface: sidebar, workspace, moodboard, storyboard, mind map, notes, browser, settings |
| `mac/Tests` | `swift test` |
| `windows/src/main` | Electron main process: windows, files, updates |
| `windows/src/renderer` | The Windows interface, in React and TypeScript |
| `windows/src/shared` | Model and translations shared by the Windows app |
| `docs/file-format.md` | The `library.json` / `.framesproject` format both apps read and write |
| `docs/translations.txt` | Every interface string in five languages, for both apps |
| `android/` | An early Android version: the Windows interface in a Capacitor shell ([details](android/README.md)) |
| `site/` | The website ([how it's built and hosted](site/README.md)) |
| `docs/etat-du-projet.md` | Where the project stands: work in progress, known problems, what's next (in French) |
| `.github/workflows` | `build.yml` builds both apps; `pages.yml` publishes the website; `android.yml` builds the Android preview on demand; `windows-preview.yml` lets a fork publish its own Mac and Windows test builds |

### Builds and releases

Every push and pull request builds both apps (except changes that only touch docs, screenshots, the website or the licence), and the Mac tests run. The built app is attached to the workflow run, so you can download and try it.

Pushing a tag such as `v1.6.0` also publishes both apps on the [releases page](https://github.com/fuckofflee/frames/releases). Installed copies see the new version and offer to update.

## Make your own changes

1. **Fork** this repository ([fork it here](https://github.com/fuckofflee/frames/fork)), then clone your fork:
   ```bash
   git clone https://github.com/YOUR-NAME/frames
   cd frames
   git remote add upstream https://github.com/fuckofflee/frames
   ```
2. **One branch per change**, starting from an up-to-date `main`:
   ```bash
   git switch main && git pull upstream main
   git switch -c my-change
   ```
3. **Change things and try them** with a scratch library (see above). Run the tests.
4. **Push and open a pull request** against `fuckofflee/frames:main`:
   ```bash
   git push -u origin my-change
   ```
   On GitHub, press **Compare & pull request** and tick **Allow edits by maintainers**, so small fixes can be made on your branch before merging.

Your fork is yours: keep changes there that only make sense for you. Not sure an idea is wanted? [Open an idea first](https://github.com/fuckofflee/frames/issues/new?template=idea.yml) and ask.

## What goes into main

`main` is what everyone downloads, so it stays calm, simple and working. A pull request is most likely to be merged when it:

- **Does one thing.** One fix or one feature per pull request. Several small ones are easier to say yes to than one big one.
- **Says what changed for the person using the app**, in plain words, with a before/after screenshot or a short video for anything visible.
- **Keeps both apps in step.** A feature on one side should come to the other, or say clearly that it's Mac-only or Windows-only for now. See [windows/PARITY.md](windows/PARITY.md).
- **Keeps old files opening.** Both apps must open projects made by older versions and by each other. Change `docs/file-format.md` with the format.
- **Is translated.** New interface text goes in `docs/translations.txt` (all five languages; a rough translation is fine, it can be corrected later), then `node windows/scripts/translations.mjs`.
- **Passes the build and tests.** First-time contributors' runs wait for a maintainer to approve them, that's normal.
- **Fits the spirit.** Calm, minimal, offline-first, no accounts, no tracking. Changes that add clutter or send data somewhere are unlikely to go in, however useful.

Bigger ideas, like a new section type, are best talked through in an issue before you build them.

## Where the project stands

[docs/etat-du-projet.md](docs/etat-du-projet.md) (in French) describes what is finished, what is still in progress, the known problems and where Frames is heading. In short:

- **Mac and Windows** are at the same level in 1.5.
- **Android** is an early preview: it runs, but the browser, PDF and video export and sharing from other apps are not there yet.
- **Sync between your devices**, with no account and no internet (local Wi-Fi and Bluetooth), is **on pause**. It works in tests but hasn't been tried enough on real devices, so it is not in 1.5. The code is kept on the [`sync` branch of Enzo's fork](https://github.com/GodJdKo/frames/tree/sync).

---

## Licence

Frames is released under a [modified Anti-Capitalist Software License (v 1.4)](LICENSE): **nobody may sell it, including its author**. Its code is available, but it is not open source in the official sense, because not everyone is allowed to use it.

In short, it is for people working for themselves, non-profits, schools, and organisations owned equally by their workers, and not for law enforcement or the military. Only the [licence text](LICENSE) is binding.

Copies already received under the MIT licence remain MIT, and third-party software keeps its own licence.

## Third-party software

The **Windows** app includes [FFmpeg](https://ffmpeg.org) to export videos. You don't need to install anything.

- Build: 6.1.1 "essentials" by [gyan.dev](https://www.gyan.dev/ffmpeg/builds/), distributed through [ffmpeg-static](https://github.com/eugeneware/ffmpeg-static)
- Licence: [GNU General Public License, version 3](https://www.gnu.org/licenses/gpl-3.0.html). A copy is installed next to `ffmpeg.exe`
- Source code: [FFmpeg at commit e38092ef93](https://github.com/FFmpeg/FFmpeg/commit/e38092ef93). This build's libraries are listed in `ffmpeg.exe.README`, installed in the same place

Frames runs FFmpeg as a separate program. FFmpeg belongs to its authors, and Frames is not affiliated with them.

The **Mac** app uses [jxl-coder-swift](https://github.com/awxkee/jxl-coder-swift) to store pictures as JPEG XL.
