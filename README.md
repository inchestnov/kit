# Kit

A small clipboard history app for macOS. Press **⌥ Space**, choose a recent
clip, and paste it back into the app you were using. Kit lives in the menu
bar and keeps your history on this Mac.

## Features

- 📋 **Recent clipboard history** — keeps the last 10 distinct text clips,
  newest first, with the date and time they were copied.
- 📌 **Pinned clips** — keep favorites above Recent, outside its 10-clip limit.
- 🔎 **Search** — filter both sections by clip text.
- 🧩 **JSON preview** — format with two-space indentation and paste without
  changing the saved original, number spelling, key order, or string escapes.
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
3. Start typing to search immediately. Use `↑` / `↓` to select a clip; the search
   field stays focused, so typing continues to filter without another click.
4. Press `Enter`, or click a clip, to paste its original text into the app you
   were using. Selecting a clip does not reorder the history.
5. Press **⌥ Enter** or click the selected row’s chevron to open actions. Choose **Pin / Unpin** or
   **Format as JSON…** with `↑` / `↓` and `Enter`. The right arrow keeps its
   normal cursor behavior while editing search.
6. In the JSON preview, press `Enter` to paste the formatted text or `Esc`
   to return to the same clip (or use `←`). Invalid JSON shows an error without changing
   the clipboard. Formatted text is never added to history.
7. In the actions menu, `←` or `Esc` returns to the same row. In the list, `Esc`
   closes the panel without pasting.

The panel opens on the display containing the pointer. Each row shows a
text preview and the time it was copied. Copying an existing clip again
moves it to the top without creating a duplicate.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `⌥ Space` | Open or close clipboard history |
| Typing | Search clips, including after navigating with arrows |
| `↑` / `↓` | Move selection in the list or actions menu |
| `⌥ Enter` | Open actions for the selected clip |
| `Enter` | Paste original text / apply action / paste JSON preview |
| `←` in clipboard actions or preview | Return to the selected clip |
| `Esc` | Return from actions or preview; otherwise close the panel |

If `⌥ Space` is already in use, free it in your keyboard settings or in the
other app. Kit does not currently offer a shortcut editor.

## Configuration

### Launch at login

Toggle **Launch at Login** in Kit's menu. If approval is pending, allow Kit
in **System Settings → General → Login Items**.

### History storage

History is stored in `~/Library/Application Support/Kit/history.json`.
Recent holds at most 10 clips; pinned clips are stored separately and survive
restarts. Unpinning preserves the original copy time and keeps that clip in
Recent, evicting the oldest other recent clip if necessary. Older saved
histories load as unpinned clips. Privacy filters reduce accidental
capture of secrets, but they do not guarantee that all sensitive text is
excluded.

## Updating

From the repository directory, run:

```sh
git pull --ff-only
make install
```

Kit restarts and keeps your history. If automatic pasting stops working
after an update, remove the old Kit entry from **Accessibility** and add
`/Applications/Kit.app` again.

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

## Reminders

Press **⌥ ⌘ Space** or select **New Reminder** in the menu bar. Enter text (including HTTP(S) links), choose one of the twelve presets or a custom date and time, and press **⌘ Return**. Escape closes the form. Next week means next Monday at 09:00 in the local calendar.

Allow Kit notifications when prompted. Notifications offer Done, Snooze 15m and Open link when applicable. Clicking a linked notification opens its URL; multiple URLs offer a chooser. The Reminders menu lists saved reminders and actions.

Reminders are saved in `~/Library/Application Support/Kit/reminders.json`. Native macOS notifications handle delivery, with reconciliation every five minutes and after wake or launch. Notification permission and Focus settings affect delivery. A dismissed notification may be retried if macOS no longer reports it before reconciliation. No network service is required.
