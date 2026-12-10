# Sync between devices

Frames keeps the library in step between a person's own devices, without any server: devices that are
near each other exchange changes directly. This file describes what both apps store and exchange, so the
Mac, Windows and future phone apps stay compatible.

Status: paired devices on the same network sync their library and its files (phases 1 to 3). Bluetooth comes next.

## Files in the data folder

| File | What it holds |
| --- | --- |
| `library.json` | Unchanged. Still written after every change, so backups, export and older versions keep working. |
| `Sync/library.automerge` | The synced library as an [Automerge](https://automerge.org) document. |
| `Sync/incoming/` | Files still arriving from another device. Each moves to `Assets/` once whole and checked. |
| `Sync/peers.json` | The paired devices: `[{ id, name, key }]`, `key` being the base64 public key. |
| `Sync/device-key.bin` | This device's private key (Windows: encrypted with the system's user key). |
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

## Talking to another device

**Finding each other.** Each device announces a Bonjour service of type `_frames-sync._tcp`, named after
its id, with TXT entries `id`, `name` and `v=1`. Of two paired devices that see each other, the one whose
id sorts first opens the connection. While it sees the other device and isn't connected to it, it tries
again every 5 seconds: Bonjour doesn't always announce a device whose connection dropped and came back.

**Identity.** Each device has an Ed25519 key pair. Its id is the first 16 bytes of the SHA-256 of the raw
32-byte public key, in upper-case hex.

**Frames.** Everything on the wire is a frame: a 4-byte big-endian length, then that many bytes.

**Hello.** Each side first sends, in clear, the JSON
`{ protocol: "frames-sync-1", id, name, key, ephemeral, signature }`: `key` its public key, `ephemeral` a
fresh X25519 public key for this connection only, `signature` its Ed25519 signature of the bytes of
`frames-sync-1` followed by `ephemeral` (all base64). A hello whose id doesn't match its key, or whose
signature fails, ends the connection.

**Keys.** Both sides compute the X25519 secret of the two fresh keys. With `salt` = the two fresh public
keys, the one that sorts first (byte by byte) first, HKDF-SHA256 gives 64 bytes with info
`frames-sync-1 keys`: the side whose fresh key sorts first sends with bytes 0–31 and receives with 32–63.
HKDF with info `frames-sync-1 code` gives 4 bytes: as a big-endian number modulo 1,000,000, padded to six
digits, it is the pairing code.

**Sealed frames.** After the hellos, each frame is ChaCha20-Poly1305 ciphertext followed by its 16-byte
tag, with a nonce of 4 zero bytes and the frame's number in that direction (from 0, 8 bytes big-endian).
The first byte of what it opens to says what follows: `1` an Automerge sync message, `2` a JSON control
message, `3` a whole Automerge document.

**Pairing.** A device that isn't paired may only pair. Both screens show the code; once the person
confirms on a device, it sends `{ "type": "paired" }`. When a device has confirmed and received the other's
`paired`, it saves the other in `peers.json`. The device that asked to pair then sends
`{ "type": "send-document" }`, receives the other's whole document, adds its own projects, templates and
file details to it (its own version wins where both have the same project), and uses that document from
then on. This keeps one document history between devices that each had a library of their own.

**Syncing.** Paired devices exchange Automerge sync messages until neither has anything to send, and
again after every change on either side. A change that arrives is shown at once; changes typed here and
not yet saved are replayed on top of it.

## Files

Pictures, videos, sounds and fonts are not in the document: only their list is. The document's root has
`assets`, a map from file name to `{ sha256, bytes }` (hex SHA-256 of the file and its size). It is not
part of the library: each app carries it over untouched when it turns the library into a tree. Each device
adds the files it has and the list lacks, after saving and every 30 seconds.

A device asks a paired device for a file it lacks, one file per device at a time, those of the open
project first: the control message `{ "type": "want", name, offset }` asks for the piece starting at
`offset`. The answer is a frame of kind `4`: a 2-byte big-endian length, the JSON `{ name, offset, total }`,
then up to 512 KiB of the file; or `{ "type": "missing", name }` when that device doesn't have it either.
Pieces go to `Sync/incoming/<name>`, so a transfer cut short resumes where it stopped. Once whole, the file
is kept only if its size and hash match the list; otherwise it is thrown away and asked for elsewhere.

Until a file arrives, the item keeps its place and size (the document has its dimensions). It shows the
picture from its source when that source is a direct link to a picture online, and otherwise a box with a
link to the source.
