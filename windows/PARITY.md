# Windows vs Mac: what differs

Compared against `mac/Sources`. Ordered by importance. `[x]` = fixed and checked in the running app, `[~]` = changed but not checked by hand, `[ ]` = open.

Original code is kept in `parity/original-src/`, screenshots in `parity/before/` and `parity/after/`.

## 1. Broken
- [x] Boards saved on the Mac open off-screen (view position is now read from the window centre, as on the Mac; checked with a test library, not a file made on a Mac)
- [~] Menu commands were unreachable: clicking the logo now opens the menu
- [~] Renaming a palette colour did nothing
- [x] Testing with `FRAMES_DATA_DIR` wrote settings and web sign-ins to the real profile
- [~] Presenting: sketch position, and Ctrl+Enter presents the storyboard
- [~] Recover adds one project back as a copy

## 2. Missing features
- [x] Storyboard: add tile, scene headings, right-click menu, Shot Details, Sketch sheet, presentation
- [~] Storyboard: blank frame, hover buttons, Replace, Alt-drop, keys, paste, Copy To / Move To, drag to reorder
- [x] Moodboard: right-click menu, drawing bar, selection handles
- [~] Moodboard: duplicate, Replace, Crop, Copy To / Move To, `[` `]`, Ctrl+1, Alt-drag pan, rotation snap, video tiles
- [x] Typography: top bar is there
- [~] Typography: each button in that bar
- [~] Palette: edit popover, drag order, add colour, colours from picture, Move to
- [x] Browse: site menu, Website/Channels switch, Pinterest and Are.na websites load
- [~] Browse: channel contents and your channel list (Are.na refused access without a token, so needs yours), add buttons, drag from a page, star a site
- [x] Pitch deck chooser and PDF export
- [x] Moodboard PNG, storyboard PDF and shot list files are written
- [~] Palette PNG, animatic video

## 3. Looks and behaviour
- [x] Floating bars, sidebar, section tabs, accent selection style (dark and light)
- [x] Settings window, project colour popover, search window
- [x] Dot grid, palette boxes, headers and "Add category"
- [~] Details & Tags, Colour Palette, Crop, Templates, Automatic Backups, Installed Fonts dialogs
- [~] Default accent follows Windows; theme also applies to websites and dialogs
- [~] Close x only on hover; empty-board hints; dragging the browse panel wider

## Later requests
- [x] Colour picker looks like the Mac Colours window (wheel and sliders; no palettes, picture or pencil tabs)
- [x] Websites show no scroll bar when idle; a thin one appears while scrolling (it cannot be dragged)
- [x] Rounded window corners on Windows 10 (slightly jagged, no window shadow; maximise and other screen scaling not checked)
- [x] "Add a website…" in the site menu (adding pictures from such a site not tried)
- [~] "Add a website…" on the Mac (remove with a right-click): not built or run yet; the GitHub build compiles it
- [x] Details & Tags blanked the whole app; fixed
- [x] Language setting: English, French, Spanish, German, Italian (French and German looked at; the others not)
- [~] Language setting on the Mac: written without a Swift compiler, never built or run
- [~] Section names, shot presets, CSV headings and the text inside exports stay in English

## Not possible on Windows
- AirDrop (Back Up makes the same file to send another way)
