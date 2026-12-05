# Kit

A small clipboard history app for macOS. Press **⌥ Space**, choose a recent
clip, and paste it back into the app you were using. Kit lives in the menu
bar and keeps your history on this Mac.

## Features

- 📋 **Recent clipboard history** — keeps the last 10 distinct text clips,
  newest first, with the date and time they were copied.
- ⌨️ **Keyboard navigation** — open the panel, select a clip, and paste
  without reaching for the mouse.
- 📝 **Full text preserved** — compact previews in the panel, complete text
  when pasting, including multiline content and Unicode.
- 🔄 **No duplicates** — copying the same text again moves it to the top.
- 💾 **Persistent history** — clips survive restarts and app updates.
- 🌓 **Native appearance** — follows the system's light or dark theme.
- 🚀 **Launch at login** — managed from the menu bar.
- 🔒 **Local storage and privacy filters** — skips clips marked as concealed
  or transient and text matching common secret formats. Unmarked passwords
  cannot be detected reliably.

## Installation

### Requirements

- macOS 13 Ventura or later.
- Xcode Command Line Tools with Swift 5.9 or later. If the tools aren't
  installed, run `xcode-select --install`.

### Build from source

```sh
git clone https://github.com/inchestnov/kit.git
cd kit
make install
```

This builds Kit, installs it in `/Applications/Kit.app`, and launches it.
No third-party libraries are required. Kit appears in the menu bar, not in
the Dock.

### Permissions

To enable automatic pasting, turn on **Kit** in **System Settings → Privacy
& Security → Accessibility**. If Kit isn't listed, add
`/Applications/Kit.app`. macOS also prompts for permission the first time
you try to paste.

Kit requests launch at login on its first run. If macOS asks for approval,
enable **Kit** in **System Settings → General → Login Items** (called
**Login Items & Extensions** on newer macOS versions).

## Usage

1. Copy text in any app. Kit adds it to your recent history.
2. Press **⌥ Space**, or choose **Clipboard History** from Kit's menu.
3. Use `↑` / `↓` to select a clip.
4. Press `Enter`, or click a clip, to paste its full text into the app you
   were using. Selecting a clip does not reorder the history.
5. Press `Esc` to close the panel without pasting.

The panel opens on the display containing the pointer. Each row shows a
text preview and the time it was copied. Copying an existing clip again
moves it to the top without creating a duplicate.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `⌥ Space` | Open or close clipboard history |
| `↑` / `↓` | Move selection |
| `Enter` | Paste the selected clip |
| `Esc` | Close the panel |

If `⌥ Space` is already in use, free it in your keyboard settings or in the
other app. Kit does not currently offer a shortcut editor.

## Configuration

### Launch at login

Toggle **Launch at Login** in Kit's menu. If approval is pending, allow Kit
in **System Settings → General → Login Items**.

### History storage

History is stored in `~/Library/Application Support/Kit/history.json`.
The history limit is fixed at 10 clips. Privacy filters reduce accidental
capture of secrets, but they do not guarantee that all sensitive text is
excluded.

## Updating

From the repository directory, run:

```sh
git pull --ff-only
make install
```

Kit restarts and keeps your history. If automatic pasting stops working
after an update, remove the old Kit entry from **Accessibility** and add the
app again. To sign successive local builds with your own certificate, run
`KIT_SIGN_IDENTITY="certificate name" make install`.

## Uninstalling

1. Turn off **Launch at Login** and choose **Quit Kit** from the menu. If
   macOS is still waiting for approval, remove Kit from **Login Items**.
2. Move `/Applications/Kit.app` to the Trash and remove Kit from the list
   of apps with **Accessibility** access.
3. To delete your saved history as well, open
   `~/Library/Application Support/Kit` in Finder and move that folder to
   the Trash.

## Development

```sh
make build
make test
```

See the [macOS smoke test](docs/smoke-test.md) for manual checks of the
panel, pasting, persistence, and launch at login.
