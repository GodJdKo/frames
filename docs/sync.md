# Sync between devices

Frames keeps the library in step between a person's own devices, without any server: devices that are
near each other exchange changes directly. This file describes what both apps store and exchange, so the
Mac, Windows and future phone apps stay compatible.

Status: the document and its files exist (phase 1). Devices don't talk to each other yet.

## Files in the data folder

| File | What it holds |
| --- | --- |
| `library.json` | Unchanged. Still written after every change, so backups, export and older versions keep working. |
| `Sync/library.automerge` | The synced library as an [Automerge](https://automerge.org) document. |
| `device.json` | What only matters on this device: `{ selectedProjectID?, sections: { projectID: sectionID }, viewports: { sectionID: { offset, scale } } }`. Never synced. |

On launch, anything `library.json` holds that the document lacks is taken into the document as a local
edit. That is how an existing library becomes synced the first time, and how a change made by an older
version of the app is not lost.

## The tree

The document holds the library's JSON (see `file-format.md`) with three differences:

1. **Lists of things with an `id`** (`projects`, `sections`, `frames`, `items`, `templates`, `categories`,
   `colors`, `strokes`) are maps keyed by that id. Each element loses its `id` field and gains `~order`, a
   string that sorts it among the others. Elements are read back sorted by `~order`, then by id.
2. **View state is left out**: the library's `selectedProjectID`, each project's `selectedSectionID` and
   each project moodboard's `viewport`. Templates keep theirs.
3. **Typed words are collaborative text**: fields named `name`, `note`, `title`, `author`, `sample`,
   `scene`, and the words of a text item (`content.text._0`). Every other string is a plain value, and
   any other list (a rectangle, tags, points) is replaced whole when it changes.

Two devices that change the same plain value at the same time end up with the same one of the two, on
both. Something deleted on one device and changed on the other stays deleted.

## Order keys

Keys use the digits `0-9A-Za-z` in that order, compare as plain strings and never end in `0`. A key
between two others, or after the last, is made by `between(a, b)`; several at once by `spread(a, b, n)`;
when a list is reordered, the longest run of elements whose keys are still in order keeps them, and only
the others get new keys (`assign`). `windows/src/shared/sync/order.ts` and
`mac/Sources/FramesCore/Sync/OrderKey.swift` implement exactly the same steps.

## Changes

A change made on a device is the difference between the tree before and after it, as operations:
`put` a value at a path, `del` a path, or `text` (new words for text that already exists). Keys are
visited in sorted order. Applying an operation whose parent no longer exists (deleted on another device)
does nothing.

Undo replays a step backwards on the library as it is now, touching only the places where the library
still holds what that step left. A change that arrived from another device in between stays.

## Checking both apps agree

`windows/tests/sync.test.ts` writes `docs/sync-fixtures.json` (order keys, trees and operations for a
few edits of a real library) and the Mac tests (`SyncTests.swift`) check that Swift produces the same.
After changing the sync code, run `FRAMES_UPDATE_FIXTURES=1 npm test` in `windows/` and commit the file.
