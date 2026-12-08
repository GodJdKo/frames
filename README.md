# Frames

**English** · [Français](README.fr.md)

A calm, minimal workspace for the visual side of a project: **moodboards, storyboards, colour palettes and typography** in one place. For Mac and Windows.

## Download

| | | |
|---|---|---|
| **Mac** (macOS 14 or later) | [**⬇ Download for Mac**](https://github.com/fuckofflee/frames/releases/latest/download/Frames-Mac.zip) | Apple silicon and Intel |
| **Windows** (10 or 11) | [**⬇ Download for Windows**](https://github.com/fuckofflee/frames/releases/latest/download/Frames-Windows-Setup.exe) | 64-bit installer |

The apps are not signed with a paid developer certificate, so your computer asks once before opening them:

- **Mac:** unzip, move Frames to Applications and open it. When macOS blocks it, go to **System Settings › Privacy & Security** and choose **Open Anyway**.
- **Windows:** run the installer. If "Windows protected your PC" appears, choose **More info**, then **Run anyway**.

## What it looks like

### Browse without leaving your board
Look through Are.na, Pinterest or any website right inside Frames. Drag a picture onto your board, or press the **+** that appears on it. No downloads folder to sort through.

![The built-in browser open beside a moodboard, showing Japanese prints with an add button on one of them](docs/images/browse.png)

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

<sub>Screenshots are from the Windows app. The Mac app has the same layout.</sub>

<sub>Artworks in the screenshots are public domain (CC0), from the [Cleveland Museum of Art](https://www.clevelandart.org/open-access): [Wearing Blanket](https://clevelandart.org/art/1921.560); [Charles Sheeler, Church Street El](https://clevelandart.org/art/1977.43); [Tōshūsai Sharaku, actor Ichikawa Ebizō IV](https://clevelandart.org/art/1930.205); [Odilon Redon, Vase of Flowers](https://clevelandart.org/art/1958.46); [Theo van Rysselberghe, Poster for the Lembrée Gallery](https://clevelandart.org/art/1968.257); [Piet Mondrian, Composition with Red, Yellow, and Blue](https://clevelandart.org/art/1967.215); [Henri de Toulouse-Lautrec, May Milton](https://clevelandart.org/art/1952.10); [Fourth-Phase Chief Blanket Style Rug](https://clevelandart.org/art/1937.903); [Pim van Os, Geometric Abstraction](https://clevelandart.org/art/1993.143); [Louis Comfort Tiffany, Vase](https://clevelandart.org/art/1997.304); [Utagawa Hiroshige, Evening Snow at Kambara](https://clevelandart.org/art/1985.317); [Tunic Fragments with Bird-Headed Creature](https://clevelandart.org/art/2005.53); [Georgia O'Keeffe, Morning Glory with Black](https://clevelandart.org/art/1958.42); [Paul Gustav Fischer, poster for an exhibition of posters](https://clevelandart.org/art/2009.581); [Jaromír Funke, Composition](https://clevelandart.org/art/1986.38); [Raymond Jonson, Rock at Sea](https://clevelandart.org/art/2009.269). The prints in the browser are by Utagawa Hiroshige, shown on the Cleveland Museum of Art website.</sub>

## Getting started

1. Open Frames. Click **New Project** in the sidebar and give it a name.
2. A project starts with a moodboard. Press **+** to add a storyboard, colour palette or typography board.
3. Drag images or videos from your computer onto a board.
4. Press **Browse** to look through Are.na, Pinterest or any website beside your board, and drag what you like onto it.
5. Press the share button to export.

## What you can do

| | |
|---|---|
| **Browse for references** | Are.na and Pinterest are built in. **Add a website…** keeps any other site in the same menu |
| **Moodboard** | Align, group, tidy, crop, rotate, annotate and sketch |
| **Storyboard** | Drag to reorder, scene headings, blank frames to draw in, soundtrack, presentation |
| **Export** | Moodboard as PNG, storyboard as PDF or MP4, shot list as CSV, whole project as a pitch deck |
| **Organise** | Search across projects, tags and sources, templates, copy or move between boards |
| **Keep your work safe** | One automatic backup a day, and project files you can send to someone else |
| **Make it yours** | Light or dark, your accent colour, a background picture, and English, French, Spanish, German or Italian |

## Handy shortcuts

| | Mac | Windows |
|---|---|---|
| New project | ⌘N | Ctrl+N |
| New section | ⌘T | Ctrl+T |
| Search all projects | ⌘F | Ctrl+F |
| Show or hide the browser | ⇧⌘A | Ctrl+Shift+A |
| Show or hide the sidebar | ⌃⌘S | Ctrl+Alt+S |
| Present a storyboard | ⌘↩ | Ctrl+Enter |
| Export | ⌘E | Ctrl+E |
| Undo / redo | ⌘Z / ⇧⌘Z | Ctrl+Z / Ctrl+Shift+Z |
| Settings | ⌘, | Ctrl+, |

## Your files

Everything stays on your computer: `~/Library/Application Support/Frames` on Mac, `%APPDATA%\Frames` on Windows. Both apps use the same format ([details](docs/file-format.md)), so a `.framesproject` file made on one opens on the other.

## For developers

- `mac/`: SwiftUI app. `./scripts/install.sh` ([notes](mac/README.md))
- `windows/`: Electron app. `npm install`, then `npm run dev` ([notes](windows/README.md))
- A push builds both apps, unless it only changes documentation, screenshots or the licence. Pushing a tag such as `v1.0.1` publishes them on the [Releases page](https://github.com/fuckofflee/frames/releases).

## Licence

Frames is released under a [modified Anti-Capitalist Software License (v 1.4)](LICENSE): **nobody may sell it, including its author**. It is source-available, not open source in the official sense, because not everyone may use it.

In short, it is for individuals working for themselves, non-profits, educational institutions and organisations owned equally by their workers, and not for law enforcement or the military. The [licence text](LICENSE) is what counts.

Copies already received under the MIT licence stay under MIT, and third-party software keeps its own licence.

## Third-party software

The **Windows** app includes [FFmpeg](https://ffmpeg.org) to make video exports. You don't need to install anything. The Mac app does not include it.

- Build: 6.1.1 "essentials" by [gyan.dev](https://www.gyan.dev/ffmpeg/builds/), packaged by [ffmpeg-static](https://github.com/eugeneware/ffmpeg-static)
- Licence: [GNU General Public License, version 3](https://www.gnu.org/licenses/gpl-3.0.html). A copy is installed beside `ffmpeg.exe`
- Source code: [FFmpeg at commit e38092ef93](https://github.com/FFmpeg/FFmpeg/commit/e38092ef93). The build's libraries are listed in `ffmpeg.exe.README`, also installed beside it

Frames runs FFmpeg as a separate program. FFmpeg is the property of its authors, and Frames is not affiliated with them.
