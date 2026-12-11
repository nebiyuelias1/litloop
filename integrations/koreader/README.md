# LitLoop for KOReader

A KOReader plugin that links your e-reader (Kobo, or anything else running
[KOReader](https://koreader.rocks)) to your LitLoop account and syncs:

- **reading progress**: a snapshot when you open a book, when the device goes
  to sleep, and when you close the book (page, total pages, percent, plus the
  book's title, authors, series and language);
- **highlights and notes**: the book's full set, whenever you add, edit or
  delete one, and on close.

Everything is queued on the device first and sent when you close a book, when
Wi-Fi connects, or when you choose **Sync now**, so reading offline is fine.
Your reading stats are at `https://litloop.club/reading`.

## Install

1. Connect the Kobo to your computer over USB.
2. Copy the `litloop.koplugin` folder into `.adds/koreader/plugins/` on the
   device, so you end up with `.adds/koreader/plugins/litloop.koplugin/main.lua`.
   (Other devices: the `plugins` folder inside the KOReader directory.)
3. Eject the Kobo and restart KOReader.

## Link your device

1. In KOReader, open the top menu → **Tools** (🛠) → **LitLoop** → **Link device**.
   KOReader turns Wi-Fi on if it needs to.
2. The e-reader shows an address (`litloop.club/link`) and an 8-character code
   such as `ABCD-EFGH`.
3. On your phone, open that address, sign in, enter the code and tap
   **Approve**.
4. Within a few seconds the e-reader says **Linked to LitLoop**.

Codes expire after 10 minutes. Tap the code dialog to cancel.

The same menu has:

- **Sync now**: send everything queued.
- **Status**: whether the device is linked, what is waiting to sync, and when
  it last synced.
- **Unlink**: forget the token and discard anything not yet synced. To revoke
  the device on the server as well, go to **Settings → Linked devices** on
  LitLoop and tap **Unlink**. If you do only that, the device notices on its
  next sync and asks you to link it again.
- **Server address**: for development only (see below).

## What gets sent

- Progress snapshots are identified by a `client_id` made on the device, so a
  batch that's sent twice (say the response got lost) is stored once.
- Highlights are matched on KOReader's creation timestamp. Each upload is the
  book's complete current set, so edits and deletions sync too. A set that
  hasn't changed since the last upload isn't sent again.
- Books are identified by KOReader's `partial_md5_checksum` of the file. The
  same file on two devices counts as one book.
- The access token lives in `koreader/settings/litloop.lua`, and the queue in
  `koreader/settings/litloop_queue.lua`.

## Develop and test on a computer

KOReader runs on Linux and macOS, so you can try the plugin without a Kobo.

1. Run the LitLoop backend: `cd backend && bin/dev` (it listens on port 3000).
2. Get KOReader for desktop: the AppImage (Linux), the macOS app, or build the
   emulator from source (`./kodev build && ./kodev run`, see KOReader's
   `doc/Building.md`).
3. Put the plugin in KOReader's plugins folder. A symlink keeps it in step
   with your checkout:
   - emulator built from source: `koreader-emulator-*/koreader/plugins/`
   - AppImage on Linux: `~/.config/koreader/plugins/`
   - macOS app: `~/Library/Application Support/koreader/plugins/`

   ```sh
   ln -s "$PWD/integrations/koreader/litloop.koplugin" <plugins folder>/litloop.koplugin
   ```
4. Start KOReader, open a book, then **Tools → LitLoop → Server address** →
   `http://localhost:3000`.
5. **Link device**, and approve the code at `http://localhost:3000/link`.
6. Turn a few pages, highlight something, close the book, then check
   `http://localhost:3000/reading` and **Settings → Linked devices**.

To watch what the plugin is doing, start KOReader with debug logging
(`./kodev run -d`, or turn on *Developer options → Enable debug logging*).
Plugin lines start with `LitLoop:`. On a Kobo they end up in
`.adds/koreader/crash.log`.

To reach a dev server from a real Kobo, use your computer's LAN address
(e.g. `http://192.168.1.10:3000`). `bin/dev` already listens on all
interfaces.

## Compatibility

Written against KOReader's current source (December 2026): the
`ui.annotation.annotations` list and the `AnnotationsModified` event. Older
KOReader versions that keep highlights in `ui.bookmark.bookmarks` still work.
There, highlights sync when you close the book rather than on every change. If
neither API is present, highlights are skipped rather than sent empty, which
would delete them on the server.

## Safety

Every handler runs inside `pcall`, so a plugin error is logged and never
crashes the reader. Network calls use short timeouts (5 s to connect, 15 s
in total). They never run while you turn pages: suspending only writes to the
queue, and syncing is scheduled after a book closes or Wi-Fi connects, and
only if the device is already online.
