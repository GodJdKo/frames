# Sync between devices

Frames keeps the library in step between a person's own devices, without any server: devices that are
near each other exchange changes directly. This file describes what both apps store and exchange, so the
Mac, Windows and future phone apps stay compatible.

Status: paired devices on the same network sync their library and its files (phases 1 to 3). Paired
devices in Bluetooth range also sync changes and thumbnails, on the Mac (phase 4) and on Windows (phase 5).

## Files in the data folder

| File | What it holds |
| --- | --- |
| `library.json` | Unchanged. Still written after every change, so backups, export and older versions keep working. |
| `Sync/library.automerge` | The synced library as an [Automerge](https://automerge.org) document. |
| `Sync/incoming/` | Files still arriving from another device. Each moves to `Assets/` once whole and checked. |
| `Sync/thumbnails/` | `<file name>.jpg`: small pictures, sent over Bluetooth, of files that haven't arrived yet. Removed when the file arrives. |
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
its id, with TXT entries `id`, `name` and `v=1`, on the host `<computer name>.local`. Of two paired devices that see each other, the one whose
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
digits, it is the session code, which binds the pairing proof to this connection (it is not shown).

**Sealed frames.** After the hellos, each frame is ChaCha20-Poly1305 ciphertext followed by its 16-byte
tag, with a nonce of 4 zero bytes and the frame's number in that direction (from 0, 8 bytes big-endian).
The first byte of what it opens to says what follows: `1` an Automerge sync message, `2` a JSON control
message, `3` a whole Automerge document, `4` a piece of a file, `5` a thumbnail (see Files).

**Pairing.** A device that isn't paired may only pair. The device that was asked shows six random digits
(never sent); the person types them on the device that asked, which sends
`{ "type": "paired", "proof" }`, `proof` being the HMAC-SHA256, keyed with the typed digits, of
`frames-sync-1 pair ` followed by the session code, in lower-case hex. If it matches, the asked device answers
`{ "type": "paired" }`; otherwise it answers `{ "type": "wrong-code" }` and hangs up, so each code gets one
try. When a device has confirmed and received the other's `paired`, it saves the other in `peers.json`. The device that asked to pair then sends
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

**Thumbnails.** Files only travel over the local network. Over Bluetooth, a device asks instead for a
thumbnail of each file it lacks, one at a time per device: `{ "type": "want-thumbnail", name }`. The answer
is a frame of kind `5`, laid out like a file piece with `offset` 0: a JPEG whose long side is 160 pixels, of
about 5 KB (at most 64 KB), or no bytes when that device can't make one (it lacks the file, or the file is a
sound or a font). A device that waits for a file shows the picture from its source online if it can, then
the thumbnail, then the box with the link.

## Bluetooth

Paired devices that share no network still sync changes over Bluetooth LE. The connection carries exactly
the same frames as TCP (hello, sealed frames), except whole files: `want` over Bluetooth gets `missing`.
When both devices are also on the same network, the network connection replaces the Bluetooth one (not while
a device is joining the other's library).

Each device is both a GATT server that advertises and a client that scans, for the service
`8753ACC5-1B7E-483C-836A-58DF5760DABA`. Its characteristics:

| UUID | Properties | Use |
| --- | --- | --- |
| `8B887727-DE1A-4766-9163-3CB301BE1D7D` | read | `{ "id", "name", "v": 1 }`: who this device is. |
| `AB58E943-C072-4010-94F3-2612ECBBC8A2` | write without response | Bytes from the client to the server. |
| `4A3051B6-3637-4A48-83F9-25918AB453CA` | notify | Bytes from the server to the client. |

A device that finds the service connects once to read who it is (again only when the other's Bluetooth
address changes) and disconnects. Of two paired devices in range, the one whose id sorts first connects:
the connection is open once it has subscribed to the notify characteristic, and both sides then send their
hello. Bytes are cut into pieces as large as the link allows (the ATT MTU minus 3) and sent in order;
together they form the same stream as on TCP. A client closes by disconnecting. A server can't, so it sends
four zero bytes, a frame of length 0, which no channel accepts: the client then disconnects.
Devices not heard from for 30 seconds leave the list of devices nearby.

On Windows, Electron can't be a GATT server, so a small helper does the Bluetooth part: `windows/ble`
(Rust, WinRT `GattServiceProvider` and `BluetoothLEAdvertisementWatcher`), built as `frames-ble.exe` with
`npm run build:ble` and shipped next to the app. The app runs it and talks to it with one JSON object a line
on stdin and stdout (see the top of `windows/ble/src/main.rs`); each link becomes a byte stream that carries
the channel exactly like a TCP socket. Without the helper (a build without Rust), Windows syncs over the
network only.
